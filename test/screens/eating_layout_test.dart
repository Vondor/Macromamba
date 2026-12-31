// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'pots_harness.dart';

/// Every page from "What did you eat?" to an entry of the day.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('logging fits 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          const dish = 'Hähnchenbrustfiletgeschnetzeltes mit Reis';
          final app = await startWithPrep(tester, name: dish);
          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: kitchenFoods,
          );

          // Without anything eaten before.
          await app.tapTab(texts.tabDay);
          await app.tapText(texts.ateSomething);
          await check('what did you eat, first');
          await app.tapText(texts.oneOfMyRecipes);
          await check('which recipe');
          await app.tapText(dish);
          await check('how many portions');
          await app.tapText(texts.when);
          await check('when');
          await app.systemBack();
          await app.tapText(texts.weighedInstead);
          await check('weight of the whole missing');
          final fields = find.byType(TextField);
          await app.type('1900', into: fields.last);
          await app.type('500', into: fields.first);
          await check('impossible weight');
          await app.type('8000', into: fields.first);
          await app.type('9000', into: fields.last);
          await check('more than the whole');
          await app.type('500', into: fields.last);
          await check('weighed plate');
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.addToMyDay);
          await check('not saved');
          app.store.problem = null;
          await app.tapText(texts.addToMyDay);

          await app.tapText(texts.ateSomething);
          await app.tapText(texts.singleFood);
          await check('which food');
          await app.type('xyz');
          await check('no food found');
          final onion = switch (language) {
            'de' => 'Zwiebel',
            'pl' => 'Cebula',
            _ => 'Onion',
          };
          await app.choose(onion);
          await check('how much of a food');
          await app.tapText(texts.chooseGrams);
          await app.type('160');
          await app.tapText(texts.addToMyDay);

          for (final calories in ['400', '700', '1500']) {
            await app.tapText(texts.ateSomething);
            await app.tapText(texts.eatenOut);
            await check('just a number');
            await app.type(calories, into: find.byType(TextField).last);
            await app.tapText(texts.addToMyDay);
          }

          await app.tapTab(texts.tabRecipes);
          await app.tapText(dish);
          await app.tapText(texts.cookedIt);
          await app.tapText(texts.countWhatsLeft);
          await app.systemBack();
          await app.tapTab(texts.tabDay);
          await app.tapText(texts.ateSomething);
          await check('what did you eat, all of it');
          await app.tapText(texts.ateOne);
          await app.tap(find.textContaining(texts.portions(1)).first);
          await check('an entry in portions');
          await app.type('99');
          await app.tapText(texts.save);
          await check('more than is left');
          await app.systemBack();
          await app.type('1');
          await app.tapText(texts.removeFromDay);
          await check('back in the pot');
          await app.tapText(texts.notBackInPot);
          await app.tap(find.text(onion).last);
          await check('an entry of a food');
          await app.tapText(texts.removeFromDay);
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.takeBack);
          expect(find.text(texts.takeBack), findsOneWidget);
          await check('not taken back');
          app.store.problem = null;

          // With enough for "Show more".
          for (final calories in ['800', '900']) {
            await app.tapText(texts.ateSomething);
            await app.tapText(texts.eatenOut);
            await app.type(calories, into: find.byType(TextField).last);
            await app.tapText(texts.addToMyDay);
          }
          await app.tapText(texts.ateSomething);
          await app.tapText(texts.showAllEaten);
          await check('everything eaten before');
          await app.type('xyz');
          await check('nothing eaten found');

          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            prepare: (store) => store.unreadable = 'day_entry',
          );
          await app.tapTab(texts.tabDay);
          await app.tapText(texts.ateSomething);
          await check('nothing can be read');
        });
      }
    }
  }
}
