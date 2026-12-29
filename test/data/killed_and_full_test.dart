// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';

import 'store_helper.dart';
import 'store_process.dart' show recipesInOneWrite;

/// Dart of the Flutter that runs this test; not bin/dart, a script that may
/// update files of Flutter first.
final _dart =
    '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
const _program = 'test/data/store_process.dart';

void main() {
  late Directory folder;
  late File file;
  late Uint8List before;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-process');
    file = storeFile(folder);
    final db = await openStore(folder);
    await db.write(
      (c) => c.insert(SyncedTable.recipe, {
        'kind': 'saved',
        'name': 'Chili',
        'portions': 4.0,
      }),
    );
    await db.close();
    before = file.readAsBytesSync();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Future<List<Object?>> recipeNames({List<Migration>? newer}) async {
    final db = await openStore(folder, migrations: newer ?? migrations);
    final rows = await db.select('SELECT name FROM recipe ORDER BY change_no');
    final check = await db.select('SELECT * FROM pragma_integrity_check');
    await db.close();
    expect(check.single.values.single, 'ok');
    return [for (final row in rows) row['name']];
  }

  /// Starts the other process and kills it (SIGKILL) when it says "midway".
  Future<void> killMidway(String task) async {
    final [dart, ...arguments] = _command(task, folder.path);
    final process = await Process.start(dart, arguments);
    addTearDown(process.kill);
    final errors = process.stderr.transform(utf8.decoder).join();
    final said = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .firstWhere((line) => line.startsWith('midway'), orElse: () => '');
    if (said.isEmpty) fail('did not get midway: ${await errors}');
    // It names itself: `dart run` may have started it as a process of its own.
    final writer = int.parse(said.split(' ').last);
    expect(Process.killPid(writer, ProcessSignal.sigkill), isTrue);
    expect(await process.exitCode, isNot(0));
    expect(Directory('/proc/$writer').existsSync(), isFalse);
  }

  test('killed in the middle of a write, nothing of it is there', () async {
    await killMidway('write');
    // It was the middle: the file is changed, and SQLite's note of how to undo
    // that is beside it.
    expect(file.lengthSync(), greaterThan(before.length));
    expect(File('${file.path}-journal').lengthSync(), greaterThan(0));

    expect(await recipeNames(), ['Chili']);
  });

  test('killed right after a change, the open meal is there', () async {
    await killMidway('meal');
    final db = await openStore(folder);
    final meal = (await OpenMealStore(db).read())!;
    await db.close();
    expect(meal.portions, 21);
    expect([for (final it in meal.ingredients) it.grams], [160, 160]);
    // 2 x 160 g x 30 kcal per 100 g
    expect(meal.total[Nutrient.calories], Amount.known(96));
  });

  test('not killed, all of the same write is there', () async {
    final db = await openStore(folder);
    await db.write((change) async {
      for (var i = 0; i < recipesInOneWrite; i++) {
        await change.insert(SyncedTable.recipe, {
          'kind': 'saved',
          'portions': 4.0,
        });
      }
    });
    await db.close();
    expect(await recipeNames(), hasLength(1 + recipesInOneWrite));
  });

  test('killed in the middle of a migration, it runs again', () async {
    await killMidway('migrate');
    expect(await recipeNames(), ['Chili']);
    expect(await recipeNames(newer: [...migrations, madeUpVersion2]), [
      'Chili v2',
    ]);
  });

  group('on a disk that is really full', () {
    /// Runs [task] on a disk of [size] in memory that only that process sees,
    /// and copies back what is on it afterwards. Null if this computer does not
    /// allow such a disk without root.
    Future<String?> onSmallDisk(String task, String size) async {
      final disk = Directory('${folder.path}-disk')..createSync();
      addTearDown(() => disk.deleteSync(recursive: true));
      final result = await Process.run('unshare', [
        '-rm',
        'sh',
        '-c',
        r'''
set -e
disk=$1 folder=$2 size=$3
shift 3
mount -t tmpfs -o "size=$size" tmpfs "$disk" || exit 77
cp -r "$folder/." "$disk"
"$@"
rm -r "$folder"
cp -r "$disk" "$folder"
''',
        'sh',
        disk.path,
        folder.path,
        size,
        ..._command(task, disk.path),
      ]);
      final errors = '${result.stderr}';
      if (result.exitCode == 77 ||
          (result.exitCode != 0 && errors.startsWith('unshare:'))) {
        markTestSkipped('no small disk here: $errors');
        return null;
      }
      expect(result.exitCode, 0, reason: errors);
      return const LineSplitter().convert('${result.stdout}').last;
    }

    test('no migration runs without room for the copy', () async {
      final size = before.length ~/ 1024 + 20;
      final said = await onSmallDisk('migrate-full', '${size}k');
      if (said == null) return;
      expect(said, 'problem: diskFull');
      expect(file.readAsBytesSync(), before);
      expect(folder.listSync(), hasLength(2)); // no half copy
    });

    test('a migration that runs out of room is undone', () async {
      final said = await onSmallDisk('migrate-full-midway', '5m');
      if (said == null) return;
      expect(said, 'problem: diskFull');
      expect(file.readAsBytesSync(), before);
      expect(folder.listSync(), hasLength(2));
    });

    test('a write that runs out of room leaves nothing', () async {
      final said = await onSmallDisk('write-full', '5m');
      if (said == null) return;
      expect(said, 'problem: diskFull');
      expect(await recipeNames(), ['Chili']);
    });
  });
}

List<String> _command(String task, String folder) => [
  _dart,
  'run',
  _program,
  task,
  folder,
];
