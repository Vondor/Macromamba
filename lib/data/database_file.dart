// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:sqflite/sqlite_api.dart';

import 'clock.dart';
import 'device_id.dart';
import 'exclusively.dart';
import 'migrations.dart';
import 'store_exception.dart';

/// Copies [from] to [to] and returns when the copy is on the disk.
typedef CopyFile = Future<void> Function(File from, File to);

/// What to do if the file is gone or empty although this phone had data.
enum WhenLost {
  /// Throw [StoreProblem.lost], so that a screen can ask.
  report,

  /// Put back the copy made before the last migration, and keep that copy.
  /// Still [StoreProblem.lost] if there is no good one.
  putCopyBack,

  /// Start without data. A copy stays, as long as any copy does.
  startEmpty,
}

/// Opens the database at [path], creates it, or brings it to the newest
/// version. [hadData] tells whether this phone had a database before. Throws a
/// [StoreException]; the data are then as they were.
Future<Database> openDatabaseFile({
  required DatabaseFactory factory,
  required String path,
  required DateTime now,
  required bool hadData,
  WhenLost whenLost = WhenLost.report,
  List<Migration> migrations = migrations,
  CopyFile copyFile = copyToDisk,
}) => _DatabaseFile(
  factory,
  path,
  migrations,
  copyFile,
).open(now, hadData: hadData, whenLost: whenLost);

/// One opening of the file. Others may run beside it.
class _DatabaseFile {
  _DatabaseFile(this._factory, this._path, this._migrations, this._copyFile);

  final DatabaseFactory _factory;
  final String _path;
  final List<Migration> _migrations;
  final CopyFile _copyFile;

  /// The copy that this opening made before its migration, and its version.
  (File, int)? _copy;

  /// Temporary files in use, of all openings.
  static final _temporary = <String>{};

  int get _newest => _migrations.length;

  Future<Database> open(
    DateTime now, {
    required bool hadData,
    required WhenLost whenLost,
  }) async {
    Database? db;
    try {
      await File(_path).parent.create(recursive: true);
      if (await _checkBeforeOpening() == 0 &&
          (hadData || (await _copies()).isNotEmpty)) {
        switch (whenLost) {
          case WhenLost.report:
            throw const StoreException(StoreProblem.lost);
          case WhenLost.putCopyBack:
            await _replaceLost();
          case WhenLost.startEmpty:
        }
      }
      db = await _openForWriting(_path);
      await _migrate(db);
      await _tidyUp(clockIsBelieved: await isClockBelieved(db, now), now: now);
      await db.execute('PRAGMA synchronous = FULL');
      await db.execute('PRAGMA foreign_keys = ON');
      return db;
    } catch (error) {
      if (db != null) await _closeQuietly(db);
      if (_copy case (final copy, final version)) await _undo(copy, version);
      throw asStoreException(error);
    }
  }

  Future<Database> _openForWriting(String path) => _factory.openDatabase(
    path,
    options: OpenDatabaseOptions(singleInstance: false),
  );

  /// The version of the file, 0 if there is nothing in it. Refuses a file from
  /// a newer app, or a damaged one, before anything can write to it. Android
  /// deletes a damaged database that is opened for writing; sqflite prevents
  /// that only for one opened for reading.
  Future<int> _checkBeforeOpening() async {
    final file = File(_path);
    if (!await file.exists() || await file.length() == 0) return 0;
    var version = 0;
    if (!await _hasUnfinishedWrite()) {
      // Before SQLite looks at it: an old one may not understand the tables.
      version = await _versionInHeader(file);
    }
    if (version <= _newest) {
      try {
        version = await whenFree(() => _checkContent(_path));
      } catch (error) {
        if (asStoreException(error).problem == StoreProblem.damaged ||
            isBusy(error)) {
          rethrow;
        }
        version = await _checkWithUndo();
      }
    }
    if (version > _newest) throw const StoreException(StoreProblem.newerApp);
    return version;
  }

  /// After a kill in the middle of a write SQLite has to undo that write
  /// before the file can be read, and for that opens it for writing. So this
  /// is tried on a copy first, and the file is only opened if that is sound.
  Future<int> _checkWithUndo() async {
    final trial = _newTemporary();
    try {
      for (final end in ['', '-journal', '-wal']) {
        final part = File('$_path$end');
        if (await part.exists()) await _copyFile(part, File('$trial$end'));
      }
      final db = await _openForWriting(trial);
      try {
        await _version(db);
      } finally {
        await _closeQuietly(db);
      }
      if (await File(trial).length() > 0 &&
          await _versionInHeader(File(trial)) > _newest) {
        throw const StoreException(StoreProblem.newerApp);
      }
      final version = await _checkContent(trial);
      // An empty one instead of the damaged one, made by Android.
      if (version == 0 && !await _wasEmptyBeforeWrite()) {
        throw const StoreException(StoreProblem.damaged);
      }
      return version;
    } finally {
      await _deleteTemporary(trial);
    }
  }

  Future<bool> _hasUnfinishedWrite() async {
    final journal = File('$_path-journal');
    if (!await journal.exists()) return false;
    final start = await _firstBytes(journal, _journalStart.length);
    return _sameBytes(start, _journalStart);
  }

  /// Whether the unfinished write is the first one in this file.
  Future<bool> _wasEmptyBeforeWrite() async {
    if (!await _hasUnfinishedWrite()) return false;
    final header = await _firstBytes(
      File('$_path-journal'),
      _pagesBeforeOffset + 4,
    );
    return header.length == _pagesBeforeOffset + 4 &&
        ByteData.sublistView(header).getUint32(_pagesBeforeOffset) == 0;
  }

  /// Checks the database at [path] without writing and returns its version.
  Future<int> _checkContent(String path) => _reading(path, (db) async {
    final result = await db.rawQuery('PRAGMA integrity_check');
    if (result.length != 1 || result.single.values.single != 'ok') {
      throw const StoreException(StoreProblem.damaged);
    }
    final version = await _version(db);
    // Android adds its own table when it creates a file.
    if (version < 0 ||
        version == 0 &&
            (await db.rawQuery(
              "SELECT 1 FROM sqlite_master WHERE name <> 'android_metadata'",
            )).isNotEmpty) {
      throw const StoreException(StoreProblem.damaged);
    }
    return version;
  });

  Future<T> _reading<T>(String path, Future<T> Function(Database) read) async {
    final db = await _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    try {
      return await read(db);
    } finally {
      await _closeQuietly(db);
    }
  }

  /// The copy, all steps and the version number in one transaction: a kill
  /// leaves the old version or the new one, and nobody else can migrate or
  /// write between the copy and the end.
  Future<void> _migrate(Database db) async {
    if (await whenFree(() => _version(db)) == _newest) return;
    try {
      // Into the file itself, which alone is copied.
      await whenFree(() => db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)'));
      // A table can only be rebuilt without them; checked again at the end.
      await db.execute('PRAGMA foreign_keys = OFF');
      await exclusively(db, (txn) async {
        final from = await _version(txn);
        if (from == _newest) return; // Another opening has done it.
        if (from > _newest) throw const StoreException(StoreProblem.newerApp);
        if (from > 0) _copy = (await _makeCopy(from), from);

        await txn.execute('SAVEPOINT migration');
        for (final migration in _migrations.skip(from)) {
          await migration(txn);
        }
        final broken = await txn.rawQuery('PRAGMA foreign_key_check');
        if (broken.isNotEmpty) {
          throw const StoreException(StoreProblem.migrationFailed);
        }
        // Fails if a migration has ended the transaction, so the new version
        // number is never written on its own.
        await txn.execute('RELEASE migration');
        await txn.execute('PRAGMA user_version = $_newest');
      });
    } catch (error) {
      throw asStoreException(
        error,
        isBusy(error) ? StoreProblem.other : StoreProblem.migrationFailed,
      );
    }
  }

  Future<File> _makeCopy(int version) async {
    final unfinished = File(_newTemporary());
    try {
      final besides = File('$_path-wal');
      if (await besides.exists() && await besides.length() > 0) {
        throw const StoreException(StoreProblem.copyFailed);
      }
      await _copyFile(File(_path), unfinished);
      if (!await _sameContent(File(_path), unfinished) ||
          await _checkContent(unfinished.path) != version) {
        throw const StoreException(StoreProblem.copyFailed);
      }
      return await unfinished.rename('$_path.v$version.copy');
    } catch (error) {
      throw asStoreException(error, StoreProblem.copyFailed);
    } finally {
      await _deleteTemporary(unfinished.path);
    }
  }

  /// SQLite has already undone the failed migration. If it could not, the copy
  /// is put back; it is moved, so that this works on a full disk. Nothing
  /// happens if another opening is at work or has finished the migration.
  Future<void> _undo(File copy, int version) async {
    try {
      try {
        if (await _reading(_path, _version) != version) return;
      } catch (error) {
        if (isBusy(error)) return;
      }
      if (await _sameContent(File(_path), copy)) {
        await copy.delete();
        return;
      }
      await copy.rename(_path);
      // A journal still there describes this same state: killed before it is
      // gone, SQLite would write the content the file already has.
      await _deleteBesides(_path);
    } on FileSystemException {
      // SQLite's own undo stands, with its journal if it needs one.
    }
  }

  /// The copies made before migrations, the newest version first.
  Future<List<(File, int)>> _copies() async {
    final name = RegExp('^${RegExp.escape(_path)}\\.v([0-9]+)\\.copy\$');
    final copies = [
      await for (final entry in File(_path).parent.list())
        if (name.firstMatch(entry.path) case final match? when entry is File)
          (entry, int.parse(match[1]!)),
    ];
    return copies..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// Puts a copy of the newest good copy where the lost file was.
  Future<void> _replaceLost() async {
    for (final (copy, version) in await _copies()) {
      try {
        if (version > _newest || await _checkContent(copy.path) != version) {
          continue;
        }
      } catch (_) {
        continue; // Damaged as well. It stays.
      }
      final file = File(_newTemporary());
      try {
        await _copyFile(copy, file);
        if (!await _sameContent(copy, file)) {
          throw const StoreException(StoreProblem.copyFailed);
        }
        // What was written since the copy is gone, and with it the change
        // numbers given out: this phone needs a new id.
        final db = await _openForWriting(file.path);
        try {
          await db.update('own_device', {'is_retired': 1});
        } finally {
          await _closeQuietly(db);
        }
        // They belong to the lost file.
        await _deleteBesides(_path);
        await file.rename(_path);
        return;
      } finally {
        await _deleteTemporary(file.path);
      }
    }
    throw const StoreException(StoreProblem.lost);
  }

  /// Deletes copies that are too old, and what a killed opening left.
  Future<void> _tidyUp({
    required bool clockIsBelieved,
    required DateTime now,
  }) async {
    try {
      await for (final entry in File(_path).parent.list()) {
        if (entry is! File || !entry.path.startsWith('$_path.')) continue;
        if (entry.path.contains('.tmp', _path.length) &&
            !_temporary.any(entry.path.startsWith)) {
          await entry.delete();
        }
      }
      final made = _copy?.$1.path;
      for (final (copy, _) in await _copies()) {
        if (copy.path == made) continue;
        if (made != null) {
          await copy.delete(); // The one just made replaces it.
        } else if (clockIsBelieved) {
          final age = now.difference(await copy.lastModified());
          if (age > keptFor) {
            await copy.delete();
          } else if (age.isNegative) {
            await copy.setLastModified(now); // Made while the clock was wrong.
          }
        }
      }
    } on FileSystemException {
      // Tried again at the next start.
    }
  }

  String _newTemporary() {
    final path = '$_path.${newId()}.tmp';
    _temporary.add(path);
    return path;
  }

  Future<void> _deleteTemporary(String path) async {
    await _deleteQuietly(File(path));
    await _deleteBesides(path);
    _temporary.remove(path);
  }
}

Future<int> _version(DatabaseExecutor db) async =>
    (await db.rawQuery('PRAGMA user_version')).single.values.single! as int;

/// Deletes the files that SQLite puts beside the database at [path].
Future<void> _deleteBesides(String path) async {
  for (final end in ['-journal', '-wal', '-shm']) {
    await _deleteQuietly(File('$path$end'));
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
const _pagesBeforeOffset = 16;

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
