// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import 'database_file.dart';
import 'device_id.dart';
import 'migrations.dart' as app;
import 'store_exception.dart';
import 'tables.dart';

/// The store of everything the user makes (docs/DATA_FORMAT.md). The basic
/// foods are not in it.
class AppDatabase {
  AppDatabase._(this._db, this.deviceId, this._now);

  final Database _db;

  /// This phone's id, written into every row it changes.
  final String deviceId;

  final DateTime Function() _now;

  /// Throws a [StoreException]; the data are then as they were.
  static Future<AppDatabase> open({
    required DatabaseFactory factory,
    required String path,
    required DeviceIdFile idFile,
    List<app.Migration> migrations = app.migrations,
    CopyFile copyFile = copyToDisk,
    DateTime Function() now = DateTime.now,
  }) async {
    final db = await openDatabaseFile(
      factory: factory,
      path: path,
      now: now(),
      migrations: migrations,
      copyFile: copyFile,
    );
    try {
      final id = await idFile.read();
      if (id != null && await _isKnown(db, id)) {
        return AppDatabase._(db, id, now);
      }

      // A new phone, or data that arrived without the id. An id the database
      // does not know is not used either: its change numbers would start
      // again, and other devices would take the new changes for old ones.
      final opened = AppDatabase._(db, newId(), now);
      await idFile.write(opened.deviceId);
      await opened.write((change) async {
        await change._txn.insert('own_device', {
          'device_id': opened.deviceId,
          'last_change_no': 0,
        });
        await change._insert(SyncedTable.device, opened.deviceId, {});
      });
      return opened;
    } catch (error) {
      await db.close();
      throw asStoreException(error);
    }
  }

  static Future<bool> _isKnown(Database db, String id) async => (await db.query(
    'own_device',
    where: 'device_id = ?',
    whereArgs: [id],
  )).isNotEmpty;

  /// Everything [action] does happens, or nothing. Inside [action] use only
  /// the [Change]: a call on this object would wait for ever.
  Future<T> write<T>(Future<T> Function(Change change) action) async {
    try {
      return await _db.transaction(
        (txn) => action(Change._(txn, deviceId, _now().millisecondsSinceEpoch)),
        exclusive: true,
      );
    } on DatabaseException catch (error) {
      throw asStoreException(error);
    }
  }

  /// Reads only. Rows with `deleted_at` are in the bin.
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) => _db.rawQuery(sql, arguments);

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

/// The one way to change rows that can be synced: it writes [syncColumns].
/// All rows of one [AppDatabase.write] get the same change number.
class Change {
  Change._(this._txn, this._deviceId, this._at);

  final Transaction _txn;
  final String _deviceId;
  final int _at;
  int? _changeNo;

  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) => _txn.rawQuery(sql, arguments);

  /// Returns the new row's id.
  Future<String> insert(SyncedTable table, Map<String, Object?> values) async {
    final id = newId();
    await _insert(table, id, values);
    return id;
  }

  Future<void> update(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) async {
    _check(values);
    // Both, if a part moves to another whole.
    await _touchWhole(table, id);
    await _update(table, id, values);
    if (values.containsKey(table.parentColumn)) await _touchWhole(table, id);
  }

  /// Puts the row into the bin. The parts of a deleted row are not marked:
  /// they come back with it.
  Future<void> delete(SyncedTable table, String id) async {
    await _touchWhole(table, id);
    await _update(table, id, {'deleted_at': _at});
  }

  /// Brings the row back from the bin.
  Future<void> restore(SyncedTable table, String id) async {
    await _touchWhole(table, id);
    await _update(table, id, {'deleted_at': null});
  }

  Future<void> _insert(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) async {
    _check(values);
    await _txn.insert(table.sqlName, {...values, 'id': id, ...await _stamp()});
    await _touchWhole(table, id);
  }

  Future<void> _update(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) async {
    final count = await _txn.update(
      table.sqlName,
      {...values, ...await _stamp()},
      where: 'id = ?',
      whereArgs: [id],
    );
    if (count != 1) throw StateError('no such row in ${table.sqlName}');
  }

  /// Marks the row that this one is a part of as changed.
  Future<void> _touchWhole(SyncedTable table, String id) async {
    final whole = table.partOf;
    if (whole == null) return;
    final rows = await _txn.query(
      table.sqlName,
      columns: [table.parentColumn!],
      where: 'id = ?',
      whereArgs: [id],
    );
    if (rows.isEmpty) throw StateError('no such row in ${table.sqlName}');
    await _update(whole, rows.single.values.single! as String, {});
  }

  Future<Map<String, Object?>> _stamp() async => {
    'changed_by': _deviceId,
    'change_no': _changeNo ??= await _nextChangeNo(),
    'changed_at': _at,
  };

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

  static void _check(Map<String, Object?> values) {
    for (final MapEntry(:key, :value) in values.entries) {
      if (syncColumns.contains(key)) {
        throw ArgumentError.value(key, 'values', 'written by the store itself');
      }
      // SQLite would turn "not a number" into "no value" without a word.
      if (value is double && !value.isFinite) {
        throw ArgumentError.value(value, key, 'not a finite number');
      }
    }
  }
}
