// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import '../domain/sync/content.dart';
import '../domain/sync/shared_data.dart';
import 'clock.dart';
import 'database_file.dart';
import 'device_id.dart';
import 'exclusively.dart';
import 'migrations.dart' as app;
import 'shared_rows.dart' as shared;
import 'store_exception.dart';
import 'stored_values.dart';
import 'tables.dart';
import 'version_keeper.dart';
import 'versions.dart';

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
            .insert(SyncedTable.device, {}, id: opened.deviceId);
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
        await _redateVersions(
          txn,
          limit: at + believedStep.inMilliseconds,
          to: at,
        );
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
        await change._versions.finish();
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

  Future<void> writeSetting(SettingKey key, String value) =>
      write((change) => change.writeSetting(key, value));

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
  int? emptiedAt,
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
  var count = 0;
  // Those that were taken out of a recipe, then those of whole recipes.
  await db.rawDelete('DELETE FROM recipe_ingredient WHERE $isOut', arguments);
  await db.rawDelete(
    'DELETE FROM recipe_ingredient '
    'WHERE recipe_id IN (SELECT id FROM recipe WHERE $isOut)',
    arguments,
  );
  count += await db.rawDelete(
    'DELETE FROM pot_change '
    'WHERE pot_id IN (SELECT id FROM pot WHERE $isOut) AND $isNotOnDay',
    arguments,
  );
  // Those of pots that were erased earlier, once they are not on a day either.
  count += await db.rawDelete(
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
  for (final row in await db.rawQuery(
    "SELECT id, copied_from_key FROM food WHERE $isOut "
    "AND copied_from_source = 'product' AND copied_from_key IN "
    '(SELECT id FROM product WHERE product.deleted_at IS NULL)',
    arguments,
  )) {
    await replaceFoodInVersions(
      db,
      from: ('own', row['id']! as String),
      to: ('product', row['copied_from_key']! as String),
    );
  }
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
    count += await db.rawDelete('DELETE FROM $name WHERE $isOut', arguments);
    if (count == 0) continue;
    // What is left says who did what and when. Something that was not deleted
    // itself went with its pot or food, and is not marked as erased: both can
    // come back from another device.
    await db.rawUpdate('''
UPDATE version SET is_in_row = 0, content = NULL,
    is_erased = (deleted_at IS NOT NULL OR passed_at IS NOT NULL)
  WHERE table_name = '$name' AND id IN (
    SELECT id FROM version WHERE table_name = '$name' AND is_in_row = 1
      AND id NOT IN (SELECT id FROM $name))''');
  }
  await _eraseOlder(
    db,
    (at) =>
        before == null ||
        at < before &&
            !breaks.any((it) => at < it.at && at >= before - it.length),
    emptiedAt: emptiedAt,
  );
}

/// The same for the versions in whose place another one is used. One that lies
/// there without a date, as it came to light just now, goes only if somebody
/// empties the bin, at [emptiedAt].
Future<void> _eraseOlder(
  DatabaseExecutor db,
  bool Function(int at) isOver, {
  int? emptiedAt,
}) async {
  for (final row in await db.rawQuery(
    "SELECT DISTINCT table_name, id FROM version WHERE part = 'content' "
    'AND content IS NOT NULL AND is_erased = 0',
  )) {
    final table = SyncedTable.values.firstWhere(
      (it) => it.sqlName == row['table_name'],
    );
    final id = row['id']! as String;
    final kind = table.kind!;
    final content = (await readContents(db.rawQuery, kind, ids: [id]))[id];
    final thing = withRow(
      (await readVersions(db.rawQuery, kind, ids: [id]))[id]!,
      content,
    );
    final older = {for (final it in thing.older) it.id};
    final used = thing.used?.id;
    final now = thing.changed(
      contents: {
        for (final MapEntry(key: by, value: it) in thing.contents.entries)
          by: switch (thing.olderSince(it) ?? emptiedAt) {
            final since? when older.contains(by) && isOver(since) =>
              (used == null ? it : it.beaten(used, since)).erased().withContent(
                null,
              ),
            _ => it,
          },
      },
    );
    final batch = db.batch();
    writeVersions(batch, kind, id, before: thing, now: now, row: content);
    await batch.commit(noResult: true);
  }
}

/// The dates after [limit] were set while the clock was ahead
/// ([SharedData.redated]).
Future<void> _redateVersions(
  DatabaseExecutor db, {
  required int limit,
  required int to,
}) async {
  for (final column in ['deleted_at', 'passed_at']) {
    await db.rawUpdate('UPDATE version SET $column = ? WHERE $column > ?', [
      to,
      limit,
    ]);
  }
  for (final row in await db.rawQuery(
    'SELECT DISTINCT table_name, id FROM version WHERE beaten_by IS NOT NULL',
  )) {
    final table = SyncedTable.values.firstWhere(
      (it) => it.sqlName == row['table_name'],
    );
    final id = row['id']! as String;
    final thing = (await readVersions(
      db.rawQuery,
      table.kind!,
      ids: [id],
    ))[id]!;
    final batch = db.batch();
    writeVersions(
      batch,
      table.kind!,
      id,
      before: thing,
      now: thing.mapped((it) => it.redated(limit: limit, to: to)),
      row: contentOfRow,
    );
    await batch.commit(noResult: true);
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

  late final _versions = VersionKeeper(_txn, _deviceId, _at);

  /// Everything one call does happens, or nothing, also if whoever called
  /// catches the error and goes on. One call at a time, because savepoints
  /// cannot overlap.
  Future<T> _asOne<T>(Future<T> Function() action) {
    final result = _last.then((_) async {
      if (_transactionLost case final error?) throw error;
      // Before the savepoint: going back to it must not give the number back,
      // for other rows have it too.
      final changeNo = await (_changeNo ??= _nextChangeNo());
      await _versions.begin(changeNo);
      final toBefore = _versions.remember();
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
          toBefore();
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
  ///
  /// With [id], one from [newId], something else can name the row before it is
  /// there. With [savedAt] the row comes out of a file that was saved then, and
  /// is nothing that the user has written here.
  Future<String> insert(
    SyncedTable table,
    Map<String, Object?> values, {
    String? id,
    int? savedAt,
  }) => _asOne(() => _insertNew(table, values, id, savedAt));

  Future<String> _insertNew(
    SyncedTable table,
    Map<String, Object?> values,
    String? givenId,
    int? savedAt,
  ) async {
    if (table.keyColumns.isEmpty && table != SyncedTable.bodyData) {
      final id = givenId ?? newId();
      await _insert(table, id, values, savedAt: savedAt);
      return id;
    }
    // What the user says about the body is one thing, whoever writes it first.
    final id = table == SyncedTable.bodyData
        ? bodyId
        : table.naturalId(storedValues(values));
    await _versions.load(table.kind!, id);
    await _txn.delete(
      table.sqlName,
      where: 'id = ? AND deleted_at IS NOT NULL',
      whereArgs: [id],
    );
    await _txn.delete('erased', where: 'id = ?', whereArgs: [id]);
    await _insert(table, id, values, savedAt: savedAt);
    return id;
  }

  /// Adds a row under the [id] that it has elsewhere, together with its
  /// [parts], rows of [partTable]. For many at once: they count as one change
  /// of this phone. A row with that id, also in the bin, is an error.
  /// With [savedAt] it comes out of a file that was saved then, also that it is
  /// in its folder.
  Future<void> insertWhole(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    SyncedTable? partTable,
    Iterable<Map<String, Object?>> parts = const [],
    int? savedAt,
  }) => _asOne(() async {
    if (table.keyColumns.isNotEmpty || table.partOf != null || !isId(id)) {
      throw ArgumentError('not for this table or id');
    }
    final batch = _txn.batch()
      ..insert(table.sqlName, {
        ...storedValues(values),
        if (values['folder_id'] != null) 'folder_set_at': savedAt ?? _at,
        'id': id,
        ...await _stamp(table),
      });
    final writeId = (by: _deviceId, no: await _changeNo!);
    insertVersion(batch, table.kind!, id, writeId, at: _at, savedAt: savedAt);
    if (values['folder_id'] case final String folderId) {
      insertVersion(
        batch,
        table.kind!,
        id,
        writeId,
        at: _at,
        savedAt: savedAt,
        folderId: folderId,
      );
    }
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
  ///
  /// They come out of a file that was saved at [savedAt], so nobody has written
  /// them here.
  Future<void> insertCopies(
    List<CopiedRow> rows, {
    required int savedAt,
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
    // What was taken out of a pot by the same writer before, for a count.
    final taken = <(String, Object?), Set<String>>{};
    for (final it in {...devices.values}) {
      for (final row in await _txn.rawQuery(
        'SELECT id, pot_id FROM pot_change '
        'WHERE changed_by = ? AND deleted_at IS NULL',
        [it],
      )) {
        (taken[(it, row['pot_id'])] ??= {}).add(row['id']! as String);
      }
    }
    for (final (i, it) in rows.indexed) {
      final writeId = (by: by[it.writer]!, no: last[by[it.writer]]! + i + 1);
      Set<String>? knew;
      if (it.table == SyncedTable.potChange) {
        final its = taken[(writeId.by, it.values['pot_id'])] ??= {};
        if (it.values['kind'] == 'corrected') knew = {...its};
        its.add(it.id);
      }
      insertVersion(
        batch,
        it.table.kind!,
        it.id,
        writeId,
        at: _at,
        savedAt: savedAt,
        knew: knew,
      );
      batch.insert(it.table.sqlName, {
        ...storedValues(it.values),
        'id': it.id,
        'changed_by': writeId.by,
        'change_no': writeId.no,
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

  /// With [savedAt] only a file says so, which was saved then.
  Future<void> update(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    int? savedAt,
  }) => _asOne(() async {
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
    await _update(table, id, values, savedAt: savedAt);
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

  /// Every ingredient made of the food [from] is one of the own food [foodId] from
  /// now on, also in the versions of a recipe that lie beside its row. The
  /// ingredients that are in use need [copyFoodInto] as well.
  Future<void> useOwnFood(
    ({String source, String key}) from,
    String foodId,
  ) => _asOne(() async {
    await replaceFoodInVersions(
      _txn,
      from: (from.source, from.key),
      to: ('own', foodId),
    );
    if (from.source != 'product') return;
    // Another device can have said that a recipe has an earlier correction,
    // which is erased. This phone shows the package in its place, and says so
    // in the row, but not in the version.
    for (final id in await erasedCorrections(_txn, from.key)) {
      await replaceFoodInVersions(_txn, from: ('own', id), to: ('own', foodId));
    }
  });

  /// An id for an own food that takes the place of a package. If a correction of
  /// one is erased and the package is corrected again, two devices can hold the
  /// same version of a recipe with two own foods, and then the later id counts.
  /// So this one comes after those of all own foods that are erased.
  Future<String> idForCorrection() async {
    final last =
        (await _txn.rawQuery(
              "SELECT MAX(id) AS id FROM version WHERE table_name = 'food' "
              'AND id NOT IN (SELECT id FROM food)',
            )).single['id']
            as String?;
    return last == null ? newId() : idAfter(last);
  }

  /// Notes for which entry of a day the portion [id] was taken, if nobody knew
  /// it. Nothing has changed by that, so nothing else is written.
  Future<void> linkPortion(String id, String entryId) => _asOne(
    () => _txn.update(
      SyncedTable.potChange.sqlName,
      {'entry_id': entryId},
      where: "id = ? AND entry_id IS NULL AND kind = 'eaten'",
      whereArgs: [id],
    ),
  );

  /// To be called first by whoever keeps the changes of the recipe [id] that were
  /// begun with the version [from]: if another device has changed the recipe
  /// since, both versions stay.
  Future<void> beginFrom(String id, ({String by, int no}) from) =>
      _asOne(() => _versions.beginFrom(id, from));

  /// Everything that own devices share, for the rules in `lib/domain/sync/`.
  Future<SharedData> readShared() => shared.readShared(_txn.rawQuery);

  /// Makes the store what came of [readShared] and the data of the other
  /// devices. That is no change of this phone. Not together with other changes in
  /// one write.
  Future<void> writeShared(
    SharedData data, {
    void Function(double done)? onProgress,
  }) {
    if (_changeNo != null) throw StateError('has other changes');
    return shared.writeShared(_txn, _deviceId, data, onProgress: onProgress);
  }

  /// The date for what goes to the bin in this write because another device says
  /// so.
  Future<int> binDate() => dateForBin(_txn, _at);

  /// The same as [AppDatabase.writeSetting], together with the other changes.
  Future<void> writeSetting(SettingKey key, String value) => _txn.insert(
    'setting',
    {'name': key.name, 'value': value, 'set_at': _at},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  /// Something new from another device was read just now.
  Future<void> heardFrom(SyncArea area, String deviceId) => _txn.rawInsert(
    '''
INSERT OR REPLACE INTO sync_state
    (device_id, area, change_no, last_success_at, last_error)
  VALUES (?1, ?2, IFNULL((SELECT change_no FROM sync_state
    WHERE device_id = ?1 AND area = ?2), 0), ?3, NULL)''',
    [deviceId, area.name, _at],
  );

  /// Puts the recipe [id] into the folder [folderId], or into none. That changes
  /// the recipe, but is no edit of it (docs/DATA_FORMAT.md, "Folders"). Whoever
  /// moves it knows where it was, so this move gets a later moment than the last
  /// one, also if the clock went back since.
  Future<void> moveRecipe(String id, String? folderId) => _asOne(() async {
    await _versions.load(SyncKind.recipe, id);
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
    await _versions.moved(id, folderId);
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
    await _erase(_txn, emptiedAt: _at);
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
    Map<String, Object?> values, {
    int? savedAt,
  }) async {
    await _txn.insert(table.sqlName, {
      ...storedValues(values),
      'id': id,
      ...await _stamp(table),
    });
    if (table.kind case final kind?) {
      await _versions.edited(kind, id, savedAt: savedAt);
    }
    await _touchWhole(table, id);
  }

  Future<void> _update(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    (int?,)? deletedAt,
    bool isEdit = true,
    int? savedAt,
  }) async {
    final kind = table.kind;
    final isContent = isEdit && deletedAt == null;
    if (kind != null && (isContent || deletedAt != null)) {
      await _versions.load(kind, id, isEdit: isContent);
      if (values.containsKey('kind')) _versions.forgetKind(id);
    }
    final count = await _txn.update(
      table.sqlName,
      {
        ...storedValues(values),
        if (deletedAt case (final moment,)) 'deleted_at': moment,
        ...await _stamp(table, isEdit: isContent),
      },
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count != 1) throw StateError('no such row in ${table.sqlName}');
    if (kind == null) return;
    switch (deletedAt) {
      case (null,):
        await _versions.restored(kind, id);
      case (_,):
        await _versions.deleted(kind, id);
      case null when isContent:
        await _versions.edited(kind, id, savedAt: savedAt);
      case null:
    }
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
