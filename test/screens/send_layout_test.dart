// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'folder_harness.dart';
import 'send_harness.dart';

const _long =
    'Donauwelleneintöpfe und Kartoffelpuffer für das ganze '
    'Wochenende mit allen Verwandten aus Wuppertal';

/// Every page for sending, in each state that looks different.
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
          final list = find.byType(Scrollable).first;
          Future<void> toTop() async {
            await tester.drag(list, const Offset(0, 9000));
            await tester.pumpAndSettle();
          }

          Future<void> tapRow(String title) async {
            await toTop();
            await tester.scrollUntilVisible(
              find.text(title),
              300,
              scrollable: list,
            );
            await app.tapText(title);
          }

          final toWindow = find.text(texts.pickMessenger);
          Future<void> openSend(String row) async {
            await app.tapText(row);
            await app.waitFor(toWindow);
          }

          await app.start(size: smallScreen, text: text, language: language);
          await app.fillFolders({
            null: {'Cheesecake': 380, 'Donauwelle': 290, 'Pancakes': 420},
          });
          await app.fillScanned();
          await app.fillMany([_long], 'One');
          await app.fillMany([for (var i = 0; i < 15; i++) 'Dish $i'], _long);
          await app.restart(size: smallScreen, text: text, language: language);

          await app.tapText(texts.tabRecipes);
          await app.tapLabel(texts.moreForRecipes);
          await check('01-behind-the-dots');
          await app.tapText(texts.sendRecipes);
          await check('02-pick');
          await app.tap(find.byType(AppButton).last);
          await check('03-none-ticked');
          for (final it in ['Cheesecake', 'Donauwelle', 'Pancakes']) {
            await tapRow(it);
          }
          await check('04-picked');
          await app.systemBack();
          await check('05-leave');
          await app.tapText(texts.goOnPicking);
          await openSend(texts.goOnWith(3));
          await check('06-several');
          await app.systemBack();
          await app.systemBack();
          await app.tapText(texts.dontSend);
          await app.systemBack();

          await tapRow('Trifle');
          await app.tapLabel(texts.moreForRecipe);
          await check('07-recipe-menu');
          await openSend(texts.sendRecipe);
          await check('08-packages');
          for (final code in ['noWindow', 'full', 'failed']) {
            files.errors['sendFile'] = PlatformException(code: code);
            await app.tapText(texts.pickMessenger);
            await app.waitFor(
              find.text(switch (code) {
                'noWindow' => texts.noAppToSend,
                'full' => texts.notSentFull,
                _ => texts.notSent,
              }),
            );
            await check('09-$code');
          }
          await tester.runAsync(() async {
            final recipes = RecipeStore(app.store.real);
            final all = await recipes.readAll();
            await recipes.delete(
              all.singleWhere((it) => it.name == 'Trifle').id,
            );
          });
          await app.tapText(texts.pickMessenger);
          await app.waitFor(find.text(texts.nothingToSend));
          await check('10-nothing-left');
          await app.tapText(texts.ok);
          await app.systemBack();
          await app.systemBack();

          await tapRow('One');
          await toTop();
          await app.tapLabel(texts.moreForFolder);
          await check('11-folder-menu');
          await openSend(texts.sendFolder);
          await check('12-folder-of-one');
          for (var i = 0; i < 3; i++) {
            await app.systemBack();
          }

          await tapRow(_long);
          await toTop();
          await app.tapLabel(texts.moreForFolder);
          await openSend(texts.sendFolder);
          await check('13-many');
          await app.tapText(texts.showAllRecipes);
          await app.tapText(texts.showAllFoods(15));
          await check('14-all-of-many');
        });
      }
    }
  }
}
