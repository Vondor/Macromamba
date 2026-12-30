// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/clock.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'open_helper.dart';
import 'store_helper.dart';

const _soup = {'kind': 'saved', 'name': 'Soup', 'portions': 4.0};

/// Tells what the version number is before and after the first transaction.
class _WatchedDatabase implements Database {
  _WatchedDatabase(this._db, this._file, this._versions);

  final Database _db;
  final File _file;
  final List<int> _versions;

  Future<void> _note() async {
    final header = _file.readAsBytesSync();
    _versions.add(ByteData.sublistView(header).getInt32(60));
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    await _note();
    final result = await _db.transaction(action, exclusive: exclusive);
    await _note();
    return result;
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) => _db.rawQuery(sql, arguments);

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) =>
      _db.execute(sql, arguments);

  @override
  Future<void> close() => _db.close();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory folder;
  late File file;
  late File copy;
  final toVersion2 = [...migrations, madeUpVersion2];

  setUp(() {
    folder = Directory.systemTemp.createTempSync('mm-opening');
    file = storeFile(folder);
    copy = File('${file.path}.v1.copy');
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<void> addRecipe(AppDatabase db, String name) =>
      db.write((c) => c.insert(SyncedTable.recipe, {..._soup, 'name': name}));

  Future<List<Object?>> recipes(AppDatabase db) async => [
    for (final row in await db.select('SELECT name FROM recipe ORDER BY rowid'))
      row['name'],
  ];

  /// A store of version 1 with one recipe, closed. Returns its device id.
  Future<String> fill() async {
    final db = await openStore(folder);
    await addRecipe(db, 'Soup');
    await db.close();
    return db.deviceId;
  }

  Future<List<Object?>> reopened({List<Migration>? newer}) async {
    final db = await openStore(folder, migrations: newer ?? toVersion2);
    final names = await recipes(db);
    await db.close();
    return names;
  }

  Future<Database> plain({bool readOnly = false}) =>
      databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(singleInstance: false, readOnly: readOnly),
      );

  group('two openings at once', () {
    test('of a new file both work and are the same phone', () async {
      for (var round = 0; round < 5; round++) {
        final opened = await Future.wait([
          openStore(folder),
          openStore(folder),
          openStore(folder),
        ]);
        expect(opened.map((db) => db.deviceId).toSet(), hasLength(1));
        for (final (i, db) in opened.indexed) {
          await addRecipe(db, '$i');
        }
        expect(await recipes(opened.first), ['0', '1', '2']);
        for (final db in opened) {
          await db.close();
        }
        for (final entry in folder.listSync()) {
          entry.deleteSync(recursive: true);
        }
      }
    });

    test('of an old file migrate it once', () async {
      await fill();
      final opened = await Future.wait([
        openStore(folder, migrations: toVersion2),
        openStore(folder, migrations: toVersion2),
      ]);
      for (final (i, db) in opened.indexed) {
        await addRecipe(db, 'after $i');
        await db.close();
      }
      expect(await reopened(), ['Soup v2', 'after 0', 'after 1']);
    });

    test('the slower one finds the migration done', () async {
      await fill();
      final waiting = Completer<void>();
      final goOn = Completer<void>();
      var ranTwice = false;
      final slow = openStore(
        folder,
        migrations: [...migrations, (txn) async => ranTwice = true],
        factory: WatchedFactory(
          (path, forWriting) async {},
          wrap: (db) => _Paused(db, waiting, goOn),
        ),
      );
      await waiting.future;
      final fast = await openStore(folder, migrations: toVersion2);
      await addRecipe(fast, 'Dinner');
      goOn.complete();
      final other = await slow;
      expect(ranTwice, isFalse);
      await addRecipe(fast, 'Breakfast');
      await fast.close();
      await other.close();
      expect(await reopened(), ['Soup v2', 'Dinner', 'Breakfast']);
      expect(copy.existsSync(), isTrue);
    });

    test('one that fails leaves the migration of the other alone', () async {
      await fill();
      var failed = false;
      final failing = openStore(
        folder,
        migrations: [
          ...migrations,
          (txn) async {
            failed = true;
            throw StateError('made up');
          },
        ],
        // After its own undo and before it looks at the file again.
        factory: WatchedFactory((path, forWriting) async {
          if (!failed || forWriting) return;
          failed = false;
          final other = await openStore(folder, migrations: toVersion2);
          await addRecipe(other, 'Dinner');
          await other.close();
        }),
      );
      await expectLater(failing, throwsProblem(StoreProblem.migrationFailed));
      expect(await reopened(), ['Soup v2', 'Dinner']);
      expect(copy.existsSync(), isTrue);
    });

    test('nor does it touch the copy of one still at work', () async {
      await fill();
      var failed = false;
      final atWork = Completer<void>();
      final goOn = Completer<void>();
      late Future<AppDatabase> other;
      final failing = openStore(
        folder,
        migrations: [
          ...migrations,
          (txn) async {
            failed = true;
            throw StateError('made up');
          },
        ],
        factory: WatchedFactory((path, forWriting) async {
          if (!failed || forWriting) return;
          failed = false;
          other = openStore(
            folder,
            migrations: [
              ...migrations,
              (txn) async {
                await madeUpVersion2(txn);
                atWork.complete();
                await goOn.future;
              },
            ],
          );
          await atWork.future;
        }),
      );
      await expectLater(failing, throwsProblem(StoreProblem.migrationFailed));
      expect(copy.existsSync(), isTrue);
      goOn.complete();
      await (await other).close();
      expect(await reopened(), ['Soup v2']);
    });
  });

  test(
    'the version number changes in the transaction of the migration',
    () async {
      await fill();
      final versions = <int>[];
      final db = await openDatabaseFile(
        factory: WatchedFactory(
          (path, forWriting) async {},
          wrap: (db) => _WatchedDatabase(db, file, versions),
        ),
        path: file.path,
        now: DateTime.now(),
        hadData: true,
        migrations: toVersion2,
      );
      await db.close();
      expect(versions.take(2), [1, 2]);
    },
  );

  test('a migration that ends its transaction leaves no new version', () async {
    await fill();
    final before = file.readAsBytesSync();
    await expectLater(
      openStore(
        folder,
        migrations: [...toVersion2, (txn) => txn.execute('COMMIT')],
      ),
      throwsProblem(StoreProblem.migrationFailed),
    );
    expect(file.readAsBytesSync(), before);
  });

  group('a write-ahead log beside the file', () {
    /// Leaves "Stew" only in the log, as a kill does.
    Future<void> leaveLog() async {
      await fill();
      final db = await plain();
      await db.rawQuery('PRAGMA journal_mode = WAL');
      await db.rawQuery('PRAGMA wal_autocheckpoint = 0');
      await db.execute("UPDATE recipe SET name = 'Stew'");
      final log = File('${file.path}-wal');
      final bytes = (file.readAsBytesSync(), log.readAsBytesSync());
      await db.close();
      file.writeAsBytesSync(bytes.$1);
      log.writeAsBytesSync(bytes.$2);
      expect(String.fromCharCodes(bytes.$1), isNot(contains('Stew')));
    }

    test('goes into the copy and through the migration', () async {
      await leaveLog();
      expect(await reopened(), ['Stew v2']);
      expect(String.fromCharCodes(copy.readAsBytesSync()), contains('Stew'));
    });

    test('that cannot be emptied stops the migration', () async {
      await leaveLog();
      final reader = await plain();
      await reader.execute('BEGIN');
      await reader.rawQuery('SELECT * FROM recipe');
      final writer = await plain();
      await writer.rawQuery('PRAGMA wal_autocheckpoint = 0');
      await writer.execute("UPDATE recipe SET name = 'Curry'");

      await expectLater(
        openStore(folder, migrations: toVersion2),
        throwsProblem(StoreProblem.copyFailed),
      );
      expect(copy.existsSync(), isFalse);
      await reader.close();
      await writer.close();
      expect(await reopened(), ['Curry v2']);
    });
  });

  group('an unfinished write', () {
    /// Leaves the file half changed with SQLite's note of how to undo that.
    Future<void> leaveJournal() async {
      final journal = File('${file.path}-journal');
      final db = await plain();
      await db.execute('PRAGMA cache_size = 5');
      await db.execute('BEGIN');
      await db.execute("UPDATE recipe SET name = 'half'");
      await db.execute('CREATE TABLE big (x)');
      for (var i = 0; i < 50; i++) {
        await db.execute('INSERT INTO big VALUES (randomblob(9000))');
      }
      final bytes = (file.readAsBytesSync(), journal.readAsBytesSync());
      await db.execute('ROLLBACK');
      await db.close();
      file.writeAsBytesSync(bytes.$1);
      journal.writeAsBytesSync(bytes.$2);
    }

    test('is undone, and nothing is left beside the file', () async {
      await fill();
      final before = file.lengthSync();
      await leaveJournal();
      expect(file.lengthSync(), greaterThan(before));
      expect(await reopened(newer: migrations), ['Soup']);
      expect(folder.listSync(), hasLength(2));
    });

    test('in a new file is no lost file', () async {
      await leaveJournalOfNewFile(file);
      expect(await reopened(newer: migrations), isEmpty);
    });

    for (final (name, replaces) in [
      ('is refused and not opened for writing', false),
      ('is noticed where Android makes an empty file of it', true),
    ]) {
      test('in a damaged file $name', () async {
        await fill();
        await leaveJournal();
        // Pages the note does not hold: undoing the write repairs nothing.
        final journal = File('${file.path}-journal');
        final undone = File('${folder.path}/undone.db');
        file.copySync(undone.path);
        journal.copySync('${undone.path}-journal');
        final db = await databaseFactoryFfi.openDatabase(undone.path);
        final pages = await db.rawQuery(
          "SELECT rootpage FROM sqlite_master WHERE type = 'table'",
        );
        await db.close();
        undone.deleteSync();
        final all = file.readAsBytesSync();
        for (final row in pages.skip(3)) {
          final start = ((row['rootpage']! as int) - 1) * 4096;
          all.fillRange(start, start + 4096, 0x55);
        }
        file.writeAsBytesSync(all);
        final note = journal.readAsBytesSync();

        await expectLater(
          openStore(
            folder,
            factory: WatchedFactory((path, forWriting) async {
              if (!forWriting) return;
              expect(path, isNot(file.path));
              if (!replaces) return;
              File(path).writeAsBytesSync([]);
              File('$path-journal').deleteSync();
              final db = await databaseFactoryFfi.openDatabase(
                path,
                options: OpenDatabaseOptions(singleInstance: false),
              );
              await db.execute('CREATE TABLE android_metadata (locale TEXT)');
              await db.close();
            }),
          ),
          throwsProblem(StoreProblem.damaged),
        );
        expect(file.readAsBytesSync(), all);
        expect(journal.readAsBytesSync(), note);
        expect(folder.listSync(), hasLength(3)); // with the folder of the id
      });
    }
  });

  group('a lost file', () {
    final losses = <String, Future<void> Function()>{
      'gone': () async => file.deleteSync(),
      'empty': () async => file.writeAsBytesSync([]),
      'new from Android': () async {
        file.deleteSync();
        final db = await plain();
        await db.execute('CREATE TABLE android_metadata (locale TEXT)');
        await db.close();
      },
    };
    for (final MapEntry(key: name, value: lose) in losses.entries) {
      test('($name) is reported, and the copy can be put back', () async {
        final id = await fill();
        await reopened();
        final copied = copy.readAsBytesSync();
        await lose();
        for (var i = 0; i < 2; i++) {
          await expectLater(
            openStore(folder, migrations: toVersion2),
            throwsProblem(StoreProblem.lost),
          );
          expect(copy.readAsBytesSync(), copied);
        }

        final db = await openStore(
          folder,
          migrations: toVersion2,
          whenLost: WhenLost.putCopyBack,
        );
        expect(await recipes(db), ['Soup v2']);
        // The numbers given out since the copy are not known any more.
        expect(db.deviceId, isNot(id));
        await db.close();
        expect(copy.existsSync(), isTrue);
        expect(await reopened(), ['Soup v2']);
      });
    }

    test('is reported if only the id or only the copy is there', () async {
      await fill();
      file.deleteSync();
      await expectLater(openStore(folder), throwsProblem(StoreProblem.lost));
      await expectLater(
        openStore(folder, whenLost: WhenLost.putCopyBack),
        throwsProblem(StoreProblem.lost),
      );

      Directory('${folder.path}/no_backup').deleteSync(recursive: true);
      await fill();
      await reopened();
      file.deleteSync();
      Directory('${folder.path}/no_backup').deleteSync(recursive: true);
      await expectLater(
        openStore(folder, migrations: toVersion2),
        throwsProblem(StoreProblem.lost),
      );
    });

    test('can be given up; the copy stays 28 days from then on', () async {
      await fill();
      await reopened();
      final copied = copy.readAsBytesSync();
      file.deleteSync();
      // Reported for a while: the copy is older than 28 days by now.
      final start = copy.lastModifiedSync().add(const Duration(days: 100));
      Future<List<Object?>> on(
        int day, {
        List<Migration>? newer,
        WhenLost whenLost = WhenLost.report,
      }) async {
        final db = await openStore(
          folder,
          migrations: newer ?? migrations,
          now: start.add(Duration(days: day, minutes: 1)),
          whenLost: whenLost,
        );
        final names = await recipes(db);
        await addRecipe(db, 'Day $day');
        await db.close();
        return names;
      }

      expect(await on(0, whenLost: WhenLost.startEmpty), isEmpty);
      // The migration of the new file makes a copy of the same version.
      expect(await on(1, newer: toVersion2), ['Day 0 v2']);
      expect(copy.existsSync(), isTrue);
      await on(27, newer: toVersion2);
      expect(setAside(file, 'copy').single.readAsBytesSync(), copied);
      await on(29, newer: toVersion2);
      expect(setAside(file, 'copy'), isEmpty);
    });

    test('a copy set aside is put back if there is no other', () async {
      await fill();
      await reopened();
      file.deleteSync();
      final empty = await openStore(folder, whenLost: WhenLost.startEmpty);
      await empty.close();
      file.deleteSync();
      final db = await openStore(folder, whenLost: WhenLost.putCopyBack);
      expect(await recipes(db), ['Soup']);
      await db.close();
    });

    test('a note of an old write does not get into the copy', () async {
      await fill();
      await reopened();
      file.deleteSync();
      final other = await plain();
      await other.execute('CREATE TABLE x (y)');
      await other.close();
      await leaveJournalOfNewFile(file);
      file.deleteSync();
      final db = await openStore(
        folder,
        migrations: toVersion2,
        whenLost: WhenLost.putCopyBack,
      );
      expect(await recipes(db), ['Soup v2']);
      await db.close();
    });

    test('a damaged copy is not put back', () async {
      await fill();
      await reopened();
      file.deleteSync();
      copy.writeAsBytesSync([1, 2, 3]);
      await expectLater(
        openStore(
          folder,
          migrations: toVersion2,
          whenLost: WhenLost.putCopyBack,
        ),
        throwsProblem(StoreProblem.lost),
      );
      expect(file.existsSync(), isFalse);
      expect(copy.existsSync(), isTrue);
    });

    test('data with no version number are never taken for lost', () async {
      await fill();
      final db = await plain();
      await db.execute('PRAGMA user_version = 0');
      await db.close();
      final before = file.readAsBytesSync();
      for (final way in [WhenLost.report, WhenLost.putCopyBack]) {
        await expectLater(
          openStore(folder, whenLost: way),
          throwsProblem(StoreProblem.damaged),
        );
      }
      expect(file.readAsBytesSync(), before);
    });
  });

  group('a damaged file', () {
    late List<int> bytes;

    Future<void> damage() async {
      final all = file.readAsBytesSync();
      all.fillRange(4096, all.length, 0x55);
      file.writeAsBytesSync(bytes = all);
      // What lies beside it belongs to it.
      File('${file.path}-wal').writeAsStringSync('beside');
    }

    void expectSetAside() {
      expect(setAside(file, 'damaged').single.readAsBytesSync(), bytes);
      expect(setAside(file, 'damaged-wal').single.readAsStringSync(), 'beside');
    }

    test('is set aside for 28 days when the copy is put back', () async {
      final id = await fill();
      await reopened();
      await damage();
      await expectLater(
        openStore(folder, migrations: toVersion2),
        throwsProblem(StoreProblem.damaged),
      );
      expect(file.readAsBytesSync(), bytes);
      expect(setAside(file, 'damaged'), isEmpty);

      final start = DateTime.now();
      final db = await openStore(
        folder,
        migrations: toVersion2,
        whenLost: WhenLost.putCopyBack,
      );
      expect(await recipes(db), ['Soup v2']);
      expect(db.deviceId, isNot(id));
      await db.close();
      expectSetAside();
      for (final (days, kept) in [(27, true), (29, false)]) {
        final later = await openStore(
          folder,
          migrations: toVersion2,
          now: start.add(Duration(days: days)),
        );
        await later.close();
        expect(setAside(file, 'damaged').isNotEmpty, kept);
        expect(setAside(file, 'damaged-wal').isNotEmpty, kept);
      }
    });

    test('is set aside when the user starts without data', () async {
      await fill();
      await damage();
      final db = await openStore(folder, whenLost: WhenLost.startEmpty);
      expect(await recipes(db), isEmpty);
      await db.close();
      expectSetAside();
      expect(await reopened(newer: migrations), isEmpty);
    });

    test('stays where it is if there is no good copy', () async {
      await fill();
      await damage();
      copy.writeAsBytesSync([1, 2, 3]);
      await expectLater(
        openStore(folder, whenLost: WhenLost.putCopyBack),
        throwsProblem(StoreProblem.damaged),
      );
      expect(file.readAsBytesSync(), bytes);
      expect(File('${file.path}-wal').existsSync(), isTrue);
    });

    test('is replaced once, also by several openings at once', () async {
      for (final way in [WhenLost.putCopyBack, WhenLost.startEmpty]) {
        await fill();
        await reopened();
        await damage();
        final opened = await Future.wait([
          for (var i = 0; i < 3; i++)
            openStore(folder, migrations: toVersion2, whenLost: way),
        ]);
        for (final (i, db) in opened.indexed) {
          await addRecipe(db, '$i');
        }
        expect(await recipes(opened.last), containsAllInOrder(['0', '1', '2']));
        for (final db in opened) {
          await db.close();
        }
        expect(setAside(file, 'damaged'), hasLength(1));
        for (final entry in folder.listSync()) {
          entry.deleteSync(recursive: true);
        }
      }
    });
  });

  group('the clock', () {
    late DateTime start;
    setUp(() async {
      await fill();
      await reopened();
      start = copy.lastModifiedSync();
    });

    Future<bool> isKept(Duration later) async {
      final db = await openStore(
        folder,
        migrations: toVersion2,
        now: start.add(later),
      );
      await db.close();
      return copy.existsSync();
    }

    test('a year ahead and back again erases nothing', () async {
      expect(await isKept(const Duration(days: 365)), isTrue);
      expect(await isKept(const Duration(days: 365, hours: 5)), isTrue);
      expect(await isKept(const Duration(hours: 6)), isTrue);
      expect(await isKept(const Duration(days: 27)), isTrue);
      expect(await isKept(const Duration(days: 28, minutes: 1)), isFalse);
    });

    test('after a long break it is believed once it has gone on', () async {
      expect(await isKept(const Duration(days: 200)), isTrue);
      expect(await isKept(const Duration(days: 206)), isTrue);
      expect(await isKept(const Duration(days: 207)), isFalse);
    });

    test('a copy dated in the future counts from now on', () async {
      copy.setLastModifiedSync(start.add(const Duration(days: 365)));
      expect(await isKept(const Duration(days: 1)), isTrue);
      expect(await isKept(const Duration(days: 28)), isTrue);
      expect(await isKept(const Duration(days: 29, minutes: 1)), isFalse);
    });

    test('behind once does not shorten the 28 days', () async {
      final empty = DateTime.utc(1970).difference(start);
      expect(await isKept(const Duration(days: 5)), isTrue);
      expect(await isKept(empty), isTrue);
      expect(copy.lastModifiedSync(), start);
      expect(await isKept(const Duration(days: 8)), isTrue);
      expect(await isKept(const Duration(days: 27)), isTrue);
      expect(await isKept(const Duration(days: 28, minutes: 1)), isFalse);
    });

    test('behind during the migration does not shorten them either', () async {
      final empty = DateTime.utc(1970);
      final db = await openStore(
        folder,
        migrations: [...toVersion2, (txn) async {}],
        now: empty,
        copyFile: (from, to) async {
          await copyToDisk(from, to);
          to.setLastModifiedSync(empty);
        },
      );
      await db.close();
      final made = File('${file.path}.v2.copy');
      for (final (days, kept) in [(1, true), (28, true), (30, false)]) {
        final later = await openStore(
          folder,
          migrations: [...toVersion2, (txn) async {}],
          now: start.add(Duration(days: days)),
        );
        await later.close();
        expect(made.existsSync(), kept, reason: '$days');
      }
    });

    test('is asked the same way forwards and backwards', () async {
      final db = await plain();
      Future<bool> on(double day) => isClockBelieved(
        db,
        start.add(Duration(minutes: (day * 24 * 60).round())),
      );
      expect(await on(0), isTrue);
      expect(await on(-28), isTrue);
      expect(await on(0), isTrue);
      expect(await on(-30), isFalse);
      expect(await on(1), isTrue); // back at the last seen time
      // Another wrong step does not confirm the one before.
      expect(await on(-20000), isFalse);
      expect(await on(365), isFalse);
      expect(await on(371), isFalse);
      expect(await on(1), isTrue);
      // Wrong for so long that it was believed. The right time is doubted
      // first, then believed, also by somebody who rarely opens the app.
      expect(await on(1000), isFalse);
      expect(await on(1007), isTrue);
      expect(await on(9), isFalse);
      expect(await on(15.9), isFalse);
      expect(await on(16), isTrue);
      expect(await on(80), isFalse);
      expect(await on(140), isTrue);
      await db.close();
    });
  });

  test('data that went to another phone and back get a new id', () async {
    final idA = Directory('${folder.path}/a');
    final first = await openStore(folder, idFolder: idA);
    await addRecipe(first, 'Soup');
    await first.close();
    final old = file.readAsBytesSync();
    final more = await openStore(folder, idFolder: idA);
    await addRecipe(more, 'Stew');
    await more.close();

    file.writeAsBytesSync(old);
    final b = await openStore(folder, idFolder: Directory('${folder.path}/b'));
    await b.close();
    final back = await openStore(folder, idFolder: idA);
    expect(back.deviceId, isNot(anyOf(first.deviceId, b.deviceId)));
    expect(await DeviceIdFile(idA).read(), back.deviceId);
    final used = await back.select(
      'SELECT device_id FROM own_device WHERE is_retired = 0',
    );
    expect(used.single['device_id'], back.deviceId);
    await back.close();
  });

  test('only what a killed opening left is cleared away', () async {
    await fill();
    File halfMade(Duration age) => File('${file.path}.${newId()}.tmp-journal')
      ..writeAsStringSync('half')
      ..setLastModifiedSync(DateTime.now().subtract(age));
    final left = halfMade(const Duration(minutes: 70));
    final inUse = halfMade(const Duration(minutes: 50));
    await reopened(newer: migrations);
    expect(left.existsSync(), isFalse);
    expect(inUse.existsSync(), isTrue);
  });

  test('opening waits if the lock is met by opening itself, as on Android, and '
      'the log says what was wrong', () async {
    await (await openStore(folder)).close();
    final holder = await plain();
    final blocked = await plain();
    await blocked.execute('PRAGMA busy_timeout = 0');
    var tries = 0;
    final db = await openStore(
      folder,
      factory: WatchedFactory((path, forWriting) async {
        if (!forWriting) return;
        await holder.execute(++tries == 1 ? 'BEGIN EXCLUSIVE' : 'ROLLBACK');
        try {
          await blocked.rawQuery("SELECT 'my secret' FROM recipe");
        } on DatabaseException catch (error) {
          expect(isBusy(error), isTrue);
          expect(
            '${asStoreException(error)}',
            'StoreException: other, SQLite 5',
          );
          rethrow;
        }
      }),
    );
    expect(tries, 2);
    await db.close();
    await blocked.close();
    await holder.close();
  });

  test('no connection waits inside of SQLite, where on Android it would keep '
      'the other one from finishing', () async {
    await fill();
    final first = <String>[];
    final db = await openStore(
      folder,
      migrations: toVersion2,
      factory: WatchedFactory(
        (path, forWriting) async {},
        wrap: (db) => _FirstQuery(db, first),
      ),
    );
    await db.close();
    // The check, the store and the copy before the migration.
    expect(first, List.filled(3, 'PRAGMA busy_timeout = 0'));
  });

  group('reading', () {
    test('waits while another opening writes', () async {
      final db = await openStore(folder);
      await addRecipe(db, 'Soup');
      final other = await plain();
      await other.execute('BEGIN EXCLUSIVE');
      var isDone = false;
      final reading = recipes(db).whenComplete(() => isDone = true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(isDone, isFalse);
      await other.execute('COMMIT');
      expect(await reading, ['Soup']);
      await other.close();
      await db.close();
    });

    test('fails with an exception of the store', () async {
      final db = await openStore(folder);
      await expectLater(
        db.select('SELECT x FROM no_such_table'),
        throwsProblem(StoreProblem.other),
      );
      await db.close();
    });
  });
}

/// The note SQLite makes before the first write into an empty [file].
Future<void> leaveJournalOfNewFile(File file) async {
  final other = File('${file.path}.other');
  final db = await databaseFactoryFfi.openDatabase(other.path);
  await db.execute('PRAGMA cache_size = 5');
  await db.execute('BEGIN');
  await db.execute('CREATE TABLE big (x)');
  for (var i = 0; i < 50; i++) {
    await db.execute('INSERT INTO big VALUES (randomblob(9000))');
  }
  other.copySync(file.path);
  File('${other.path}-journal').copySync('${file.path}-journal');
  await db.execute('ROLLBACK');
  await db.close();
  other.deleteSync();
}

/// Notes the first statement of each connection in [_first].
class _FirstQuery extends _WatchedDatabase {
  _FirstQuery(Database db, this._first) : super(db, File(''), []);

  final List<String> _first;
  var _isFirst = true;

  void _noteFirst(String sql) {
    if (_isFirst) _first.add(sql);
    _isFirst = false;
  }

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) {
    _noteFirst('BEGIN');
    return _db.transaction(action, exclusive: exclusive);
  }

  @override
  Future<List<Map<String, Object?>>> rawQuery(
    String sql, [
    List<Object?>? arguments,
  ]) {
    _noteFirst(sql);
    return super.rawQuery(sql, arguments);
  }

  @override
  Future<void> execute(String sql, [List<Object?>? arguments]) {
    _noteFirst(sql);
    return super.execute(sql, arguments);
  }
}

/// Waits before its first transaction.
class _Paused extends _WatchedDatabase {
  _Paused(Database db, this._waiting, this._goOn) : super(db, File(''), []);

  final Completer<void> _waiting;
  final Completer<void> _goOn;

  @override
  Future<T> transaction<T>(
    Future<T> Function(Transaction txn) action, {
    bool? exclusive,
  }) async {
    if (!_waiting.isCompleted) {
      _waiting.complete();
      await _goOn.future;
    }
    return _db.transaction(action, exclusive: exclusive);
  }
}
