// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import 'clock.dart';
import 'database_file.dart';
import 'device_id.dart';
import 'exclusively.dart';
import 'migrations.dart' as app;
import 'store_exception.dart';
import 'stored_values.dart';
import 'tables.dart';

/// The store of everything the user makes (docs/DATA_FORMAT.md). The basic
/// foods are not in it.
class AppDatabase {
  AppDatabase._(this._db, this.deviceId, this._now);

  final Database _db;

  /// This phone's id, written into every row it changes.
  final String deviceId;

  final DateTime Function() _now;

  /// Throws a [StoreException]; nothing the user made is then lost, but the
  /// file may have been created or updated already.
  static Future<AppDatabase> open({
    required DatabaseFactory factory,
    required String path,
    required DeviceIdFile idFile,
    List<app.Migration> migrations = app.migrations,
    CopyFile copyFile = copyToDisk,
    DateTime Function() now = DateTime.now,
    WhenLost whenLost = WhenLost.report,
  }) async {
    final startedAt = now();
    final db = await openDatabaseFile(
      factory: factory,
      path: path,
      now: startedAt,
      migrations: migrations,
      copyFile: copyFile,
      hadData: await idFile.exists(),
      whenLost: whenLost,
    );
    try {
      // One transaction, so that two openers agree on one id.
      final store = await exclusively(db, (txn) async {
        final id = await idFile.read();
        if (id != null && await _isInUse(txn, id)) {
          return AppDatabase._(db, id, now);
        }

        // A new phone, or data that arrived without the id. An id the database
        // does not know, or has retired, is not used either: its change
        // numbers would start again, and other devices would take the new
        // changes for old ones.
        final opened = AppDatabase._(db, newId(), now);
        await txn.update('own_device', {'is_retired': 1});
        await txn.insert('own_device', {
          'device_id': opened.deviceId,
          'last_change_no': 0,
          'is_retired': 0,
        });
        await opened
            ._change(txn)
            ._insert(SyncedTable.device, opened.deviceId, {});
        await idFile.write(opened.deviceId);
        return opened;
      });
      await _eraseOld(db, startedAt);
      return store;
    } catch (error) {
      await db.close();
      throw asStoreException(error);
    }
  }

  /// Erases what has been in the bin for [keptFor], if the clock is believed.
  /// The app starts whether this works or not; the next start tries again.
  static Future<void> _eraseOld(Database db, DateTime now) async {
    try {
      if (!await isClockBelieved(db, now)) return;
      final at = now.millisecondsSinceEpoch;
      await exclusively(db, (txn) async {
        // Not dated yet, or deleted while the clock was far ahead: the time
        // counts from now on. The user has changed nothing, so nothing else is
        // written. A date that is ahead by less stays: it may be the clock that
        // is behind now, and what was deleted would go too early.
        for (final table in [..._erasable, SyncedTable.recipeIngredient]) {
          await txn.update(
            table.sqlName,
            {'deleted_at': at},
            where: 'deleted_at > ?',
            whereArgs: [at + believedStep.inMilliseconds],
          );
        }
        await _erase(
          txn,
          before: at - keptFor.inMilliseconds,
          breaks: await readBreaks(txn),
        );
      });
      await _emptyLog(db);
    } catch (_) {
      // Everything is as it was.
    }
  }

  /// Some phones keep a log beside the file (`-wal`), and what was erased stays
  /// in it until it is emptied. If that fails, everything is erased all the
  /// same, and the next start tries again.
  static Future<void> _emptyLog(Database db) async {
    try {
      final mode = await db.rawQuery('PRAGMA journal_mode');
      if (mode.single.values.single != 'wal') return;
      await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
    } catch (_) {
      // See above.
    }
  }

  static Future<bool> _isInUse(Transaction txn, String id) async =>
      (await txn.query(
        'own_device',
        where: 'device_id = ? AND is_retired = 0',
        whereArgs: [id],
      )).isNotEmpty;

  Change _change(Transaction txn) =>
      Change._(txn, deviceId, _now().millisecondsSinceEpoch);

  /// Everything [action] does happens, or nothing. Inside [action] use only
  /// the [Change]: a call on this object would wait for ever.
  Future<T> write<T>(Future<T> Function(Change change) action) async {
    try {
      var hasErased = false;
      final result = await exclusively(_db, (txn) async {
        final change = _change(txn);
        final result = await action(change);
        if (change._transactionLost case final error?) throw error;
        hasErased = change._hasErased;
        return result;
      });
      if (hasErased) await _emptyLog(_db);
      return result;
    } on DatabaseException catch (error) {
      throw asStoreException(error);
    }
  }

  /// Reads only, and takes nothing but a SELECT. Rows with `deleted_at` are in
  /// the bin.
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    final query = _onlySelect(sql);
    try {
      return await whenFree(() => _db.rawQuery(query, arguments));
    } on DatabaseException catch (error) {
      throw asStoreException(error);
    }
  }

  Future<String?> readSetting(SettingKey key) async {
    final rows = await select('SELECT value FROM setting WHERE name = ?', [
      key.name,
    ]);
    return rows.firstOrNull?['value'] as String?;
  }

  Future<void> writeSetting(SettingKey key, String value) => write(
    (change) => change._txn.insert('setting', {
      'name': key.name,
      'value': value,
      'set_at': change._at,
    }, conflictAlgorithm: ConflictAlgorithm.replace),
  );

  Future<void> close() => _db.close();
}

/// What the user can delete so far. A step that lets them delete something else
/// adds it here.
const _erasable = [
  SyncedTable.folder,
  SyncedTable.recipe,
  SyncedTable.food,
  SyncedTable.pot,
  // Only taken back by "Undo", together with the entry of the day.
  SyncedTable.potChange,
  SyncedTable.dayEntry,
  SyncedTable.unitWeight,
];

/// Erases what lies in the bin for good, or only what went there [before] a
/// moment and, before that, the longest of the [breaks] since. A recipe goes
/// with all its ingredients, a pot with what was taken out of it, but for the
/// portions of what still stands on a day, and a food with the user's own
/// weights of its pieces and spoons. Of
/// everything else an entry in `erased` is left, with the columns of the
/// deletion as they were: a device that has brought it back in the meantime knew
/// of the deletion, and keeps it (docs/DATA_FORMAT.md).
///
/// Nothing else needs what is erased here. A recipe whose folder is gone is in
/// none, so it is not written for that. An ingredient has its own copy of the
/// name and values of its food, also in a recipe that lies in the bin, a pot has
/// one of its recipe, and what was eaten one of its pot. Only that the values
/// of a corrected package come from Open Food Facts stands nowhere but in the
/// correction. So its ingredients become ones of the package, with their own
/// name and values as they are. That is no change of the recipe: every device
/// that erases the food does the same.
Future<void> _erase(
  DatabaseExecutor db, {
  int? before,
  List<Break> breaks = const [],
}) async {
  final isOut = [
    'deleted_at IS NOT NULL',
    if (before != null) ...[
      'deleted_at < ?',
      for (final _ in breaks) 'NOT (deleted_at < ? AND deleted_at >= ?)',
    ],
  ].join(' AND ');
  final arguments = [
    if (before != null) ...[
      before,
      for (final it in breaks) ...[it.at, before - it.length],
    ],
  ];
  // Another phone can still have the pot, and learns only from the portion when
  // it was taken: before or after somebody counted.
  const isNotOnDay =
      'id NOT IN (SELECT pot_change_id FROM day_entry '
      'WHERE pot_change_id IS NOT NULL AND deleted_at IS NULL)';
  // Those that were taken out of a recipe, then those of whole recipes.
  await db.rawDelete('DELETE FROM recipe_ingredient WHERE $isOut', arguments);
  await db.rawDelete(
    'DELETE FROM recipe_ingredient '
    'WHERE recipe_id IN (SELECT id FROM recipe WHERE $isOut)',
    arguments,
  );
  await db.rawDelete(
    'DELETE FROM pot_change '
    'WHERE pot_id IN (SELECT id FROM pot WHERE $isOut) AND $isNotOnDay',
    arguments,
  );
  // Those of pots that were erased earlier, once they are not on a day either.
  await db.rawDelete(
    'DELETE FROM pot_change '
    "WHERE pot_id IN (SELECT id FROM erased WHERE table_name = 'pot') "
    'AND pot_id NOT IN (SELECT id FROM pot) AND $isNotOnDay',
  );
  // Nobody can reach the weights of a food that is gone. They count as deleted
  // together with it.
  await db.rawUpdate(
    'UPDATE unit_weight SET deleted_at = (SELECT deleted_at FROM food '
    'WHERE id = food_key) '
    "WHERE deleted_at IS NULL AND food_source = 'own' "
    'AND food_key IN (SELECT id FROM food WHERE $isOut)',
    arguments,
  );
  // The same for a weight that was given later, by an ingredient whose food was
  // erased already.
  await db.rawUpdate(
    'UPDATE unit_weight SET deleted_at = (SELECT deleted_at FROM erased '
    'WHERE id = food_key) '
    "WHERE deleted_at IS NULL AND food_source = 'own' "
    "AND food_key IN (SELECT id FROM erased WHERE table_name = 'food') "
    'AND food_key NOT IN (SELECT id FROM food)',
  );
  await db.rawUpdate(
    'UPDATE recipe_ingredient SET food_key = '
    '(SELECT copied_from_key FROM food WHERE id = food_key), '
    "food_source = 'product' "
    "WHERE food_source = 'own' AND food_key IN (SELECT id FROM food "
    "WHERE $isOut AND copied_from_source = 'product' AND copied_from_key IN "
    '(SELECT id FROM product WHERE product.deleted_at IS NULL))',
    arguments,
  );
  final columns = syncColumns.join(', ');
  for (final table in _erasable) {
    final name = table.sqlName;
    await db.rawInsert(
      'INSERT OR REPLACE INTO erased ($columns, table_name) '
      "SELECT $columns, '$name' FROM $name WHERE $isOut",
      arguments,
    );
    await db.rawDelete('DELETE FROM $name WHERE $isOut', arguments);
  }
}

/// SQLite runs one statement at a time, and one that starts with SELECT cannot
/// write. One that starts with WITH can.
String _onlySelect(String sql) =>
    RegExp(r'^\s*SELECT\b', caseSensitive: false).hasMatch(sql)
    ? sql
    : throw ArgumentError('not a SELECT', 'sql');

/// A row that comes from elsewhere together with its [id]. All with the same
/// [writer] were written by the same phone, in their order.
typedef CopiedRow = ({
  SyncedTable table,
  String id,
  Map<String, Object?> values,
  int writer,
});

/// The one way to change rows that can be synced: it writes [syncColumns].
/// All rows of one [AppDatabase.write] get the same change number.
class Change {
  Change._(this._txn, this._deviceId, this._at);

  final Transaction _txn;
  final String _deviceId;
  final int _at;
  Future<int>? _changeNo;

  /// Ends when the last call has, whether it worked or not.
  Future<void> _last = Future.value();

  /// Set if SQLite has given up the whole transaction. What followed would be
  /// written on its own.
  Object? _transactionLost;
  var _hasErased = false;

  /// Everything one call does happens, or nothing, also if whoever called
  /// catches the error and goes on. One call at a time, because savepoints
  /// cannot overlap.
  Future<T> _asOne<T>(Future<T> Function() action) {
    final result = _last.then((_) async {
      if (_transactionLost case final error?) throw error;
      // Before the savepoint: going back to it must not give the number back,
      // for other rows have it too.
      await (_changeNo ??= _nextChangeNo());
      await _txn.execute('SAVEPOINT change');
      try {
        final done = await action();
        await _txn.execute('RELEASE change');
        return done;
      } catch (error) {
        try {
          // Android 7 and 8 take a statement that starts with ROLLBACK for the
          // end of the whole transaction, hence the semicolon.
          await _txn.execute(';ROLLBACK TO change');
          await _txn.execute('RELEASE change');
        } catch (_) {
          _transactionLost = error;
        }
        rethrow;
      }
    });
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) => _txn.rawQuery(_onlySelect(sql), arguments);

  /// Returns the new row's id. If the table makes its ids of what the row is
  /// about, a row in the bin with the same id comes back with only the new
  /// [values], and one in use is an error: change it with [update].
  Future<String> insert(SyncedTable table, Map<String, Object?> values) =>
      _asOne(() => _insertNew(table, values));

  Future<String> _insertNew(
    SyncedTable table,
    Map<String, Object?> values,
  ) async {
    if (table.keyColumns.isEmpty) {
      final id = newId();
      await _insert(table, id, values);
      return id;
    }
    final id = table.naturalId(storedValues(values));
    await _txn.delete(
      table.sqlName,
      where: 'id = ? AND deleted_at IS NOT NULL',
      whereArgs: [id],
    );
    await _txn.delete('erased', where: 'id = ?', whereArgs: [id]);
    await _insert(table, id, values);
    return id;
  }

  /// Adds a row under the [id] that it has elsewhere, together with its
  /// [parts], rows of [partTable]. For many at once: they count as one change
  /// of this phone. A row with that id, also in the bin, is an error.
  /// With a folder it counts as moved there now.
  Future<void> insertWhole(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    SyncedTable? partTable,
    Iterable<Map<String, Object?>> parts = const [],
  }) => _asOne(() async {
    if (table.keyColumns.isNotEmpty || table.partOf != null || !isId(id)) {
      throw ArgumentError('not for this table or id');
    }
    final batch = _txn.batch()
      ..insert(table.sqlName, {
        ...storedValues(values),
        if (values['folder_id'] != null) 'folder_set_at': _at,
        'id': id,
        ...await _stamp(table),
      });
    if (partTable != null) {
      final stamp = await _stamp(partTable);
      for (final part in parts) {
        batch.insert(partTable.sqlName, {
          ...storedValues(part),
          partTable.parentColumn!: id,
          'id': newId(),
          ...stamp,
        });
      }
    }
    await batch.commit(noResult: true);
  });

  /// Adds thousands of rows under the ids that they have elsewhere. An id that
  /// is there already, also in the bin, is an error.
  ///
  /// Which of two rows was written first matters in some tables: a count of a
  /// pot takes in what the same phone wrote before it (docs/DATA_FORMAT.md, "What
  /// is left in a pot"). So each writer becomes a device of its own that never
  /// writes again, and its rows get numbers in their order. With one of the
  /// [devices], made that way before, a writer goes on where it was.
  Future<void> insertCopies(
    List<CopiedRow> rows, {
    Map<int, String> devices = const {},
  }) => _asOne(() async {
    if (rows.any(
      (it) =>
          it.table.keyColumns.isNotEmpty ||
          it.table.partOf != null ||
          !isId(it.id),
    )) {
      throw ArgumentError('not for this table or id');
    }
    final last = {
      for (final row in await _txn.query('own_device', where: 'is_retired = 1'))
        row['device_id']! as String: row['last_change_no']! as int,
    };
    final by = <int, String>{};
    var batch = _txn.batch();
    for (final it in {for (final it in rows) it.writer}) {
      final known = devices[it];
      if (known != null && !last.containsKey(known)) {
        throw ArgumentError('writes here itself', known);
      }
      by[it] = known ?? newId();
    }
    for (final it in {...by.values}) {
      final first = last[it] ?? 0;
      final all = {'last_change_no': first + rows.length};
      if (last.containsKey(it)) {
        batch.update(
          'own_device',
          all,
          where: 'device_id = ?',
          whereArgs: [it],
        );
      } else {
        batch.insert('own_device', {'device_id': it, ...all, 'is_retired': 1});
      }
      last[it] = first;
    }
    for (final (i, it) in rows.indexed) {
      batch.insert(it.table.sqlName, {
        ...storedValues(it.values),
        'id': it.id,
        'changed_by': by[it.writer],
        'change_no': last[by[it.writer]]! + i + 1,
        'changed_at': _at,
      });
      // The pages stay alive between two of them.
      if (i % _atOnce == _atOnce - 1) {
        await batch.commit(noResult: true);
        batch = _txn.batch();
      }
    }
    await batch.commit(noResult: true);
  });

  static const _atOnce = 100;

  Future<void> update(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) => _asOne(() async {
    for (final column in table.keyColumns) {
      if (values.containsKey(column)) {
        throw ArgumentError(
          'makes the id; delete the row, add another',
          column,
        );
      }
    }
    // Both, if a part moves to another whole.
    await _touchWhole(table, id);
    await _update(table, id, values);
    if (values.containsKey(table.parentColumn)) await _touchWhole(table, id);
  });

  /// Copies the new name and values of a changed food into an ingredient. That
  /// changes the recipe, but is no edit of it (docs/DATA_FORMAT.md, "Changed
  /// and edited"). With [food] the ingredient is one of that food from now on.
  Future<void> copyFoodInto(
    String ingredientId, {
    required String foodName,
    required String nutrients,
    ({String source, String key})? food,
  }) => _asOne(() async {
    await _update(SyncedTable.recipeIngredient, ingredientId, {
      if (food != null) ...{'food_source': food.source, 'food_key': food.key},
      'food_name': foodName,
      'nutrients': nutrients,
    });
    await _touchWhole(
      SyncedTable.recipeIngredient,
      ingredientId,
      isEdit: false,
    );
  });

  /// Puts the recipe [id] into the folder [folderId], or into none. That changes
  /// the recipe, but is no edit of it (docs/DATA_FORMAT.md, "Folders"). Whoever
  /// moves it knows where it was, so this move gets a later moment than the last
  /// one, also if the clock went back since.
  Future<void> moveRecipe(String id, String? folderId) => _asOne(() async {
    final last =
        (await _txn.query(
              SyncedTable.recipe.sqlName,
              columns: ['folder_set_at'],
              where: 'id = ?',
              whereArgs: [id],
            )).firstOrNull?['folder_set_at']
            as int?;
    await _update(SyncedTable.recipe, id, {
      'folder_id': folderId,
      'folder_set_at': last == null || last < _at ? _at : last + 1,
    }, isEdit: false);
  });

  /// Puts the row into the bin. The parts of a deleted row are not marked:
  /// they come back with it.
  Future<void> delete(SyncedTable table, String id) => _asOne(() async {
    await _touchWhole(table, id);
    await _update(table, id, {}, deletedAt: (await dateForBin(_txn, _at),));
  });

  /// Erases everything that lies in the bin, whenever it went there. Only for
  /// somebody who was asked.
  Future<void> emptyBin() => _asOne(() async {
    await _erase(_txn);
    _hasErased = true;
  });

  /// Brings the row back from the bin.
  Future<void> restore(SyncedTable table, String id) => _asOne(() async {
    await _touchWhole(table, id);
    await _update(table, id, {}, deletedAt: (null,));
  });

  Future<void> _insert(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) async {
    await _txn.insert(table.sqlName, {
      ...storedValues(values),
      'id': id,
      ...await _stamp(table),
    });
    await _touchWhole(table, id);
  }

  Future<void> _update(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    (int?,)? deletedAt,
    bool isEdit = true,
  }) async {
    final count = await _txn.update(
      table.sqlName,
      {
        ...storedValues(values),
        if (deletedAt case (final moment,)) 'deleted_at': moment,
        ...await _stamp(table, isEdit: isEdit),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count != 1) throw StateError('no such row in ${table.sqlName}');
  }

  /// Marks the row that this one is a part of as changed.
  Future<void> _touchWhole(
    SyncedTable table,
    String id, {
    bool isEdit = true,
  }) async {
    final whole = table.partOf;
    if (whole == null) return;
    final rows = await _txn.query(
      table.sqlName,
      columns: [table.parentColumn!],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw StateError('no such row in ${table.sqlName}');
    await _update(
      whole,
      rows.single.values.single! as String,
      {},
      isEdit: isEdit,
    );
  }

  Future<Map<String, Object?>> _stamp(
    SyncedTable table, {
    bool isEdit = true,
  }) async {
    final changeNo = await (_changeNo ??= _nextChangeNo());
    return {
      'changed_by': _deviceId,
      'change_no': changeNo,
      'changed_at': _at,
      if (table == SyncedTable.recipe && isEdit) ...{
        'edited_by': _deviceId,
        'edited_no': changeNo,
        'edited_at': _at,
      },
    };
  }

  Future<int> _nextChangeNo() async {
    await _txn.rawUpdate(
      'UPDATE own_device SET last_change_no = last_change_no + 1 '
      'WHERE device_id = ?',
      [_deviceId],
    );
    final rows = await _txn.query(
      'own_device',
      columns: ['last_change_no'],
      where: 'device_id = ?',
      whereArgs: [_deviceId],
    );
    return rows.single.values.single! as int;
  }
}
