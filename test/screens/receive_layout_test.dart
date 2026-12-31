// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'folder_harness.dart';
import 'receive_harness.dart';
import 'send_harness.dart';

const _long =
    'Donauwelleneintöpfe und Kartoffelpuffer für das ganze '
    'Wochenende mit allen Verwandten aus Wuppertal';

/// Every page about a file from somebody else, in each state that looks
/// different.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('all pages fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final files = PhoneFiles(tester);
          final app = CookingTester(tester);
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          // The rows are built when they come near.
          Future<void> tapRow(String title) async {
            final list = find.byType(Scrollable).first;
            await tester.drag(list, const Offset(0, 9000));
            await tester.pumpAndSettle();
            await tester.scrollUntilVisible(
              find.text(title),
              200,
              scrollable: list,
            );
            await app.tapText(title);
          }

          await app.start(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: kitchenFoods,
          );
          final chili = await app.chiliFile(hasForeign: true);
          await app.openFile(files, chili, texts.someoneSent);
          await check('01-one');
          await tapRow(texts.seeAllValues);
          await check('02-all-values');
          await app.systemBack();
          app.store.problem = StoreProblem.diskFull;
          await tapRow(texts.keepRecipe);
          await check('03-not-saved');
          app.store.problem = null;
          await tapRow(texts.keepRecipe);
          await app.waitFor(find.byType(RecipePage));
          await app.openFile(files, chili, texts.sameHere);
          await check('04-the-same');
          await tapRow(texts.ok);
          final odd = changed(chili, (it) {
            final recipe = (it['recipes'] as List).single as Map;
            recipe['id'] = 'd' * 32;
            recipe['name'] = '$_long $_long';
            recipe['finished_weight_g'] = 1450;
            recipe['meals_per_day'] = 2;
            final first = (recipe['ingredients'] as List).first as Map;
            (first['nutrients'] as Map)['ENERCC'] = 70000;
          });
          await app.openFile(files, odd, texts.someoneSent);
          await check('05-odd-and-long');
          // In the middle of something: the recipe page lies below.
          await tapRow(texts.keepRecipe);
          await app.waitFor(find.text(texts.goOnBelow));
          await check('06-done-in-between');
          await tapRow(texts.ok);
          await app.systemBack();

          await app.fillFolders({
            _long: {'Chicken with rice': 524},
          });
          await tester.runAsync(
            () =>
                OwnFoodStore(app.store.real)
                    .add('Protein powder', ofCalories(400)),
          );
          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: kitchenFoods,
          );
          final folder = await sentBy(
            tester,
            (it) => it.fillPictured(),
            folder: 'Meal prep',
          );
          final keep = texts.keepRecipes(2);
          await app.openFile(files, folder, texts.someoneSent);
          await check('07-folder');
          await tapRow('Overnight oats');
          await check('08-inside');
          await app.systemBack();
          await tapRow(texts.goesInto('Meal prep'));
          await check('09-into');
          await tapRow(texts.newFolder);
          await check('10-new-folder');
          await app.systemBack();
          await tapRow(_long);
          await app.waitFor(find.text(texts.goesInto(_long)));
          await check('11-into-a-long-one');
          await app.fillFolders({
            null: {'Overnight oats': 111},
          });
          await tapRow(keep);
          await app.waitFor(find.text(texts.changedHere));
          await check('12-changed');
          await tapRow(keep);
          await app.waitFor(find.text(texts.recipesKept(2)));
          await check('13-done');
          await tapRow(texts.ok);

          final many = await sentBy(tester, (it) async {
            await it.fillMany([for (var i = 0; i < 15; i++) 'Dish $i'], _long);
          }, folder: _long);
          await app.openFile(files, many, texts.someoneSent);
          await check('14-many');
          await tapRow(texts.showAllRecipes);
          await tapRow(texts.showAllFoods(15));
          await check('15-all-of-many');
          await app.systemBack();

          final whole = await sentBy(tester, (it) async {
            await it.fillPictured();
            await it.fillMany([_long], 'One');
          }, isWhole: true);
          await app.openFile(files, whole, texts.addText);
          await check('16-whole');
          await tapRow(texts.addIt);
          await app.waitFor(find.text(texts.showRecipes));
          await check('17-done-whole');
          await tapRow(texts.ok);

          Uint8List file(Object it) => utf8.encode(jsonEncode(it));
          for (final (page, bytes, title) in [
            (
              '18-newer',
              file({'format': 'macromamba-data', 'version': 99}),
              texts.newerFileTitle,
            ),
            ('19-bad', file('cake'), texts.badFileTitle),
          ]) {
            await app.openFile(files, bytes, title);
            await check(page);
            await app.tap(find.byType(AppButton).last);
          }
          await files.openWith(tester, null);
          await app.waitFor(find.text(texts.fileNotOpened));
          await check('20-not-opened');
        });
      }
    }
  }
}
