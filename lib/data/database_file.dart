// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqlite_api.dart';

import 'migrations.dart';
import 'store_exception.dart';

/// Copies [from] to [to] and returns when the copy is on the disk.
typedef CopyFile = Future<void> Function(File from, File to);

/// How long the copy made before a migration is kept: as long as the bin, so
/// that nothing erased lives on in a copy.
const copyKeptFor = Duration(days: 28);

/// Opens the database at [path], creates it, or brings it to the newest
/// version. Throws a [StoreException]; the data are then as they were.
Future<Database> openDatabaseFile({
  required DatabaseFactory factory,
  required String path,
  required DateTime now,
  List<Migration> migrations = migrations,
  CopyFile copyFile = copyToDisk,
}) => _DatabaseFile(factory, path, migrations, copyFile).open(now);

class _DatabaseFile {
  _DatabaseFile(this._factory, this._path, this._migrations, this._copyFile);

  final DatabaseFactory _factory;
  final String _path;
  final List<Migration> _migrations;
  final CopyFile _copyFile;

  int get _newest => _migrations.length;

  Future<Database> open(DateTime now) async {
    Database? db;
    try {
      await File(_path).parent.create(recursive: true);
      await _checkBeforeOpening();
      db = await _openForWriting();
      final version = await db.getVersion();
      if (version > _newest) throw const StoreException(StoreProblem.newerApp);
      if (version == _newest) {
        await _deleteCopies(olderThan: now.subtract(copyKeptFor));
      } else if (version == 0) {
        await _migrate(db, version);
      } else {
        // Closed while it is copied, so that the file is all there is.
        await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
        await db.close();
        final copy = await _makeCopy(version);
        db = await _openForWriting();
        try {
          await _migrate(db, version);
        } catch (_) {
          await _closeQuietly(db);
          await _putBack(copy);
          rethrow;
        }
        await _deleteCopies(except: copy);
      }
      await db.execute('PRAGMA synchronous = FULL');
      await db.execute('PRAGMA foreign_keys = ON');
      return db;
    } catch (error) {
      if (db != null) await _closeQuietly(db);
      throw asStoreException(error);
    }
  }

  Future<Database> _openForWriting() => _factory.openDatabase(
    _path,
    options: OpenDatabaseOptions(singleInstance: false),
  );

  /// Refuses a file from a newer app, or a damaged one, before anything can
  /// write to it. Android deletes a damaged database that is opened for
  /// writing; sqflite prevents that only for one opened for reading.
  Future<void> _checkBeforeOpening() async {
    final file = File(_path);
    if (!await file.exists() || await file.length() == 0) return;
    // After a kill in the middle of a write SQLite first has to undo that
    // write, which it does when it opens the file for writing.
    if (await _hasUnfinishedWrite()) return;
    if (await _versionInHeader(file) > _newest) {
      throw const StoreException(StoreProblem.newerApp);
    }
    try {
      await _checkContent(_path);
    } catch (error) {
      if (asStoreException(error).problem == StoreProblem.damaged) rethrow;
      // Not readable without writing: opening it for writing will tell.
    }
  }

  Future<bool> _hasUnfinishedWrite() async {
    final journal = File('$_path-journal');
    if (!await journal.exists()) return false;
    final start = await _firstBytes(journal, _journalStart.length);
    return _sameBytes(start, _journalStart);
  }

  /// Checks the database at [path] without writing and returns its version.
  Future<int> _checkContent(String path) async {
    final db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      final result = await db.rawQuery('PRAGMA integrity_check');
      if (result.length != 1 || result.single.values.single != 'ok') {
        throw const StoreException(StoreProblem.damaged);
      }
      return await db.getVersion();
    } finally {
      await _closeQuietly(db);
    }
  }

  /// All steps in one transaction together with the version number, so a kill
  /// leaves the old version or the new one.
  Future<void> _migrate(Database db, int from) async {
    // A table can only be rebuilt without them; checked again at the end.
    await db.execute('PRAGMA foreign_keys = OFF');
    try {
      await db.transaction((txn) async {
        for (final migration in _migrations.skip(from)) {
          await migration(txn);
        }
        final broken = await txn.rawQuery('PRAGMA foreign_key_check');
        if (broken.isNotEmpty) {
          throw const StoreException(StoreProblem.migrationFailed);
        }
        await txn.execute('PRAGMA user_version = $_newest');
      }, exclusive: true);
    } catch (error) {
      throw asStoreException(error, StoreProblem.migrationFailed);
    }
  }

  Future<File> _makeCopy(int version) async {
    final file = File(_path);
    final unfinished = File('$_path.v$version.copy.tmp');
    try {
      final besides = File('$_path-wal');
      if (await besides.exists() && await besides.length() > 0) {
        throw const StoreException(StoreProblem.copyFailed);
      }
      await _copyFile(file, unfinished);
      if (!await _sameContent(file, unfinished) ||
          await _checkContent(unfinished.path) != version) {
        throw const StoreException(StoreProblem.copyFailed);
      }
      return await unfinished.rename('$_path.v$version.copy');
    } catch (error) {
      await _deleteQuietly(unfinished);
      throw asStoreException(error, StoreProblem.copyFailed);
    }
  }

  /// SQLite has already undone the failed migration; this holds even if it
  /// could not. The copy is moved, not copied, so it works on a full disk. A
  /// journal still there describes this same state: killed before it is gone,
  /// SQLite would write the content the file already has.
  Future<void> _putBack(File copy) async {
    try {
      await copy.rename(_path);
    } on FileSystemException {
      return; // SQLite's own undo stands, with its journal if it needs one.
    }
    await _deleteQuietly(File('$_path-journal'));
  }

  Future<void> _deleteCopies({File? except, DateTime? olderThan}) async {
    try {
      await for (final entry in File(_path).parent.list()) {
        if (entry is! File || entry.path == except?.path) continue;
        if (!entry.path.startsWith('$_path.v')) continue;
        if (olderThan == null ||
            (await entry.lastModified()).isBefore(olderThan)) {
          await entry.delete();
        }
      }
    } on FileSystemException {
      // Tried again at the next start.
    }
  }
}

/// The [CopyFile] of the app.
Future<void> copyToDisk(File from, File to) async {
  final target = await to.open(mode: FileMode.write);
  try {
    await for (final part in from.openRead()) {
      await target.writeFrom(part);
    }
    await target.flush();
  } finally {
    await target.close();
  }
}

// https://www.sqlite.org/fileformat2.html, sections 1.3 and 3.
const _journalStart = [0xd9, 0xd5, 0x05, 0xf9, 0x20, 0xa1, 0x63, 0xd7];
const _versionOffset = 60;

Future<int> _versionInHeader(File file) async {
  final header = await _firstBytes(file, _versionOffset + 4);
  if (header.length < _versionOffset + 4 ||
      !String.fromCharCodes(header).startsWith('SQLite format 3\x00')) {
    throw const StoreException(StoreProblem.damaged);
  }
  return ByteData.sublistView(header).getInt32(_versionOffset);
}

Future<Uint8List> _firstBytes(File file, int count) async {
  final reader = await file.open();
  try {
    return await reader.read(count);
  } finally {
    await reader.close();
  }
}

Future<bool> _sameContent(File a, File b) async {
  if (await a.length() != await b.length()) return false;
  final readerA = await a.open();
  final readerB = await b.open();
  try {
    while (true) {
      final partA = await readerA.read(1 << 16);
      if (!_sameBytes(partA, await readerB.read(1 << 16))) return false;
      if (partA.isEmpty) return true;
    }
  } finally {
    await readerA.close();
    await readerB.close();
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

Future<void> _closeQuietly(Database db) async {
  try {
    await db.close();
  } catch (_) {
    // The error that led here counts.
  }
}

Future<void> _deleteQuietly(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // The error that led here counts.
  }
}
