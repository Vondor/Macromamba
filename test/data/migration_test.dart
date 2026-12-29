// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'open_helper.dart';
import 'store_helper.dart';

void main() {
  late Directory folder;
  late File file;
  late File copy;
  late Uint8List version1;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-migration');
    file = storeFile(folder);
    copy = File('${file.path}.v1.copy');
    final db = await openStore(folder);
    await db.write((change) async {
      final recipe = await change.insert(SyncedTable.recipe, {
        'kind': 'saved',
        'name': 'Chili',
        'portions': 4.0,
      });
      await change.insert(
        SyncedTable.recipeIngredient,
        sampleRows(recipe)[SyncedTable.recipeIngredient]!,
      );
    });
    await db.close();
    version1 = file.readAsBytesSync();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  final toVersion2 = [...migrations, madeUpVersion2];

  void expectUntouched() {
    expect(file.readAsBytesSync(), version1);
    expect(
      folder.listSync().map(
        (e) => e.uri.pathSegments.lastWhere((s) => s != ''),
      ),
      unorderedEquals(['macromamba.db', 'no_backup']),
    );
  }

  /// What is in the file, without the app's own code.
  Future<Database> plainOpen(File file) => databaseFactoryFfi.openDatabase(
    file.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );

  test('copies the file, then migrates', () async {
    final db = await openStore(folder, migrations: toVersion2);
    final recipe = (await db.select('SELECT * FROM recipe')).single;
    expect(recipe['name'], 'Chili v2');
    expect(recipe['made_up'], 'v2');
    expect(await db.select('SELECT * FROM recipe_ingredient'), hasLength(1));
    expect(
      (await db.select('SELECT * FROM pragma_user_version'))
          .single
          .values
          .single,
      2,
    );
    await db.close();
    expect(copy.readAsBytesSync(), version1);

    // Opened again, nothing is migrated twice.
    final again = await openStore(folder, migrations: toVersion2);
    final name = await again.select('SELECT name FROM recipe');
    expect(name.single['name'], 'Chili v2');
    await again.close();
  });

  test('the copy exists and is complete before the migration starts', () async {
    Uint8List? seen;
    final db = await openStore(
      folder,
      migrations: [...migrations, (txn) async => seen = copy.readAsBytesSync()],
    );
    await db.close();
    expect(seen, version1);
  });

  test('a migration that fails is undone', () async {
    await expectLater(
      openStore(
        folder,
        migrations: [
          ...toVersion2,
          (txn) => txn.execute('INSERT INTO no_such_table VALUES (1)'),
        ],
      ),
      throwsProblem(StoreProblem.migrationFailed),
    );
    expectUntouched();
    final db = await openStore(folder);
    expect(
      (await db.select('SELECT name FROM recipe')).single['name'],
      'Chili',
    );
    await db.close();
  });

  test('the copy is put back even where SQLite undid nothing', () async {
    await expectLater(
      openStore(
        folder,
        migrations: [
          ...migrations,
          (txn) async {
            // A migration that breaks out of its transaction.
            await madeUpVersion2(txn);
            await txn.execute('COMMIT');
            final broken = await plainOpen(file);
            final rows = await broken.query('recipe');
            await broken.close();
            expect(rows.single['name'], 'Chili v2');
            throw StateError('made up');
          },
        ],
      ),
      throwsProblem(StoreProblem.migrationFailed),
    );
    expectUntouched();
  });

  test('a migration that loses the recipe of an ingredient fails', () async {
    await expectLater(
      openStore(
        folder,
        migrations: [...migrations, (txn) => txn.execute('DELETE FROM recipe')],
      ),
      throwsProblem(StoreProblem.migrationFailed),
    );
    expectUntouched();
  });

  group('without a good copy no migration runs', () {
    final copies = <String, (CopyFile, StoreProblem)>{
      'the disk is full': (
        (from, to) async {
          to.writeAsBytesSync([1, 2, 3]);
          throw const FileSystemException('', '', OSError('', 28));
        },
        StoreProblem.diskFull,
      ),
      'the copy is cut off': (
        (from, to) async {
          final all = from.readAsBytesSync();
          to.writeAsBytesSync(all.sublist(0, all.length ~/ 2));
        },
        StoreProblem.copyFailed,
      ),
      'one byte of the copy is wrong': (
        (from, to) async {
          final all = from.readAsBytesSync();
          all[all.length - 1] ^= 1;
          to.writeAsBytesSync(all);
        },
        StoreProblem.copyFailed,
      ),
      // The two that a comparison of the bytes does not find.
      'the file got damaged since it was checked': (
        (from, to) async {
          final all = from.readAsBytesSync();
          all.fillRange(all.length ~/ 3, all.length ~/ 3 * 2, 0x55);
          from.writeAsBytesSync(all);
          to.writeAsBytesSync(all);
        },
        StoreProblem.damaged,
      ),
      'the copy has another version': (
        (from, to) async {
          final all = from.readAsBytesSync()..[63] = 7;
          from.writeAsBytesSync(all);
          to.writeAsBytesSync(all);
        },
        StoreProblem.copyFailed,
      ),
    };
    for (final MapEntry(key: name, value: (copyFile, problem))
        in copies.entries) {
      test(name, () async {
        var ran = false;
        await expectLater(
          openStore(
            folder,
            migrations: [...migrations, (txn) async => ran = true],
            copyFile: copyFile,
          ),
          throwsProblem(problem),
        );
        expect(ran, isFalse);
        expect(folder.listSync(), hasLength(2)); // no half copy
        file.writeAsBytesSync(version1); // where the test itself changed it
        expectUntouched();
      });
    }
  });

  test('a database from a newer app is refused and stays unchanged', () async {
    final newer = await openStore(folder, migrations: toVersion2);
    await newer.close();
    copy.deleteSync();
    final bytes = file.readAsBytesSync();
    final modified = file.lastModifiedSync();

    await expectLater(
      openStore(folder, factory: onlyReading()),
      throwsProblem(StoreProblem.newerApp),
    );
    expect(file.readAsBytesSync(), bytes);
    expect(file.lastModifiedSync(), modified);
    expect(folder.listSync(), hasLength(2));
  });

  test('a damaged file is refused and stays as it is', () async {
    final middle = [...version1]
      ..fillRange(version1.length ~/ 3, version1.length ~/ 3 * 2, 0x55);
    for (final bytes in [
      [1, 2, 3],
      List.filled(5000, 7),
      version1.sublist(0, version1.length ~/ 2),
      middle,
    ]) {
      file.writeAsBytesSync(bytes);
      await expectLater(
        openStore(folder, factory: onlyReading()),
        throwsProblem(StoreProblem.damaged),
      );
      expect(file.readAsBytesSync(), bytes);
    }
  });

  test('the copy goes after 28 days, like the bin', () async {
    final db = await openStore(folder, migrations: toVersion2);
    await db.close();
    final made = copy.lastModifiedSync();
    for (final (age, kept) in [
      (const Duration(days: 27, hours: 23), true),
      (const Duration(days: 28, minutes: 1), false),
    ]) {
      final later = await openStore(
        folder,
        migrations: toVersion2,
        now: made.add(age),
      );
      await later.close();
      expect(copy.existsSync(), kept, reason: '$age');
    }
  });
}
