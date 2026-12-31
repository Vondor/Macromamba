// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/sending.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/store_helper.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'gym_harness.dart';

/// All that the switch must not change. [recipes] are all values of a portion and
/// of the pot of each recipe, to the last digit.
typedef _Kept = ({
  Uint8List database,
  String rows,
  List<String> recipes,
  Uint8List dataFile,
  Uint8List sent,
});

final _today = DateTime(2026, 12, 31, 13);

/// The bytes of the file, without the settings. Taking them out and closing the
/// gap leaves the same file for the same content, whatever was in them, apart
/// from the counters of changes in its header (https://sqlite.org/fileformat.html,
/// 1.3.7, 1.3.9 and 1.3.12).
Future<Uint8List> _withoutSettings(File file) async {
  // All of it is in this one file, nothing in a log beside it.
  expect(File('${file.path}-wal').existsSync(), isFalse);
  final copy = await file.copy('${file.path}-copy');
  final db = await databaseFactoryFfi.openDatabase(copy.path);
  await db.execute('PRAGMA journal_mode = DELETE');
  await db.execute('DELETE FROM setting');
  await db.execute('VACUUM');
  await db.close();
  final bytes = await copy.readAsBytes();
  await copy.delete();
  for (final first in [24, 40, 92]) {
    bytes.fillRange(first, first + 4, 0);
  }
  return bytes;
}

Future<_Kept> _keep(
  CookingTester app,
) async => (await app.tester.runAsync(() async {
  final db = app.store.real;
  final recipes = RecipeStore(db);
  final ids = [for (final it in await recipes.readAll()) it.id];
  expect(ids, hasLength(20));
  final all = await DataFileStore(db).readAll(today: _today);
  return (
    database: await _withoutSettings(storeFile(app.folder)),
    rows: await storedRows(db),
    recipes: [
      for (final id in ids)
        if ((await recipes.read(id)).meal case final meal)
          '$id ${[
            for (final it in [meal.portion, meal.total]) {for (final n in it.nutrients) n.code: '${it[n]}'},
          ]}',
    ],
    dataFile: encodeDataFile(all),
    sent: (await Sending(
      db,
      now: () => _today,
    ).prepare(PickedRecipes({...ids.take(3)}))).bytes,
  );
}))!;

void main() {
  setUpAll(loadFont);

  testWidgets('the switch changes nothing of 20 recipes, a day and a pot, to '
      'the last byte', (tester) async {
    final texts = lookupAppTexts(const Locale('en'));
    final app = await startGym(tester, isOn: false);
    final before = await _keep(app);
    expect(before.rows, contains('## day_entry'));
    expect(before.rows, contains('## pot'));

    void expectSame(_Kept now) {
      expect(now.rows, before.rows);
      expect(now.recipes, before.recipes);
      expect(now.dataFile, before.dataFile);
      expect(now.sent, before.sent);
      expect(now.database, before.database);
    }

    for (final isOn in [true, false]) {
      await app.tapTab(texts.tabMore);
      await app.tapText(texts.settingsTitle);
      await app.tapText(texts.gymTitle);
      await app.systemBack();
      await app.tapTab(texts.tabCook);
      await gymTour(app, texts, (_) async {});
      expect(
        await tester.runAsync(
          () => app.store.real.readSetting(SettingKey.view),
        ),
        isOn ? 'gym' : 'simple',
      );
      expectSame(await _keep(app));
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets(
    'metric or US units change nothing of them either, back and forth '
    '10 times',
    (tester) async {
      final texts = lookupAppTexts(const Locale('en'));
      final app = await startGym(tester, isOn: null);
      final before = await _keep(app);

      // The pages are slow, so all of them are opened only in the first two.
      for (var i = 0; i < 10; i++) {
        final isUs = i.isEven;
        await app.tapTab(texts.tabMore);
        await app.tapText(texts.settingsTitle);
        await app.tapText(texts.unitsTitle);
        await app.tapText(isUs ? texts.unitsUs : texts.unitsMetric);
        await app.systemBack();
        await app.systemBack();
        await app.tapTab(texts.tabCook);
        if (i < 2) await gymTour(app, texts, (_) async {});
        expect(
          await tester.runAsync(
            () => app.store.real.readSetting(SettingKey.units),
          ),
          isUs ? 'us' : 'metric',
        );
        final now = await _keep(app);
        expect(now.rows, before.rows);
        expect(now.recipes, before.recipes);
        expect(now.dataFile, before.dataFile);
        expect(now.sent, before.sent);
        expect(now.database, before.database);
      }
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets('the proof above would see one changed number', (tester) async {
    final app = await startGym(tester, isOn: false);
    final before = await _keep(app);
    await tester.runAsync(() async {
      final db = app.store.real;
      final [row, ...] = await db.select(
        'SELECT id FROM recipe_ingredient WHERE grams = 1200',
      );
      await db.write(
        (change) => change.update(
          SyncedTable.recipeIngredient,
          row['id']! as String,
          {'grams': 1200.001},
        ),
      );
    });
    final now = await _keep(app);
    expect(now.rows, isNot(before.rows));
    expect(now.database, isNot(before.database));
    expect(now.dataFile, isNot(before.dataFile));
  });
}
