// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Every page of cooking for several days, in each state that looks different.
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
          final app = CookingTester(tester);
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          Finder field(int index) => find.byType(StepperField).at(index);
          Future<void> pick(String food, num grams) async {
            await app.type(food);
            await app.tap(find.byType(AppRow).first);
            await app.type('$grams');
            await app.tap(find.byType(AppButton).last);
          }

          Future<void> askDays(int days, int meals) async {
            await app.tapText(texts.cookingForDays);
            await app.type('$days', into: field(0));
            await app.type('$meals', into: field(1));
          }

          final (rice, oil, jam) = switch (language) {
            'de' => ('Reis, trocken', 'Öl', 'Rätselmarmelade'),
            'pl' => ('Ryż, suchy', 'Olej', 'Dżem zagadka'),
            _ => ('Rice, dry', 'Oil', 'Mystery jam'),
          };

          await app.start(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: (language) => exampleFoods(
              language,
              more: {'Chicken': example.chicken, 'Broccoli': example.broccoli},
            ),
          );
          await app.tapLabel(texts.searchLabel);
          await pick('Chicken', 2000);
          for (final (food, grams) in [
            (rice, 1200),
            ('Broccoli', 1500),
            (oil, 60),
          ]) {
            await app.tapText(texts.addFood);
            await pick(food, grams);
          }
          await app.setPortions(4);
          await app.enter();
          await check('01-meal');

          await askDays(7, 3);
          await app.enter();
          await check('02-days');
          await app.type('500', into: field(0));
          await app.enter();
          await check('02-days-not-taken');
          await app.tapText(texts.compareMeals);
          await check('03-compare');
          await app.tapText(texts.otherDaysOrPortions);
          await app.type('14');
          await app.tap(find.byType(AppButton).last);
          expect(find.text(texts.portionsListed(14)), findsOneWidget);
          await check('04-portions-listed');
          await app.type('10');
          await check('04-other-portions');
          await app.tap(find.byType(AppButton).last);
          await check('05-compare-more');
          await app.tapText(texts.otherDaysOrPortions);
          await app.tapText(texts.daysName);
          await app.type('1000');
          await check('06-other-days-wrong');
          await app.systemBack();
          await app.tapText(texts.mealsEachDay(3));
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.takePortions(21));
          await check('07-compare-not-saved');
          app.store.problem = null;
          await app.tapText(texts.takePortions(21));
          expect(find.text(texts.perDayPortions(3)), findsOneWidget);
          await check('08-meal-week');

          await app.tapText(texts.portions(21));
          await app.type('1', into: field(0));
          await app.type('999', into: field(1));
          await app.type('5', into: field(0));
          app.store.problem = StoreProblem.other;
          await app.type('1', into: field(0));
          await app.tapText(texts.takePortions(999));
          await app.tapText(texts.goOn);
          await check('09-more-or-divide-not-saved');
          await app.systemBack();
          await app.type('5', into: field(0));
          await check('09-days-limit-wrong-not-saved');
          app.store.problem = null;
          await app.systemBack();

          // From another device or a later version.
          await tester.runAsync(
            () => app.store.write((change) async {
              final rows = await change.select(
                "SELECT id FROM recipe WHERE kind = 'draft'",
              );
              await change.update(
                SyncedTable.recipe,
                rows.single['id']! as String,
                {'portions': 22},
              );
            }),
          );
          await app.tapText(texts.addFood);
          await pick(jam, 100);
          expect(find.textContaining(texts.noWholeDays), findsOneWidget);
          await check('10-meal-uneven-at-least');
          await app.tapText(texts.portions(22));
          expect(
            find.text(
              texts.unevenPot(
                texts.portions(22),
                texts.mealsEachDay(3),
                texts.takePortions(21),
              ),
            ),
            findsOneWidget,
          );
          await check('11-days-at-least');
          await app.tapText(texts.compareMeals);
          await check('12-compare-at-least');
          await app.tapText(texts.takePortions(21));

          await app.tapText(texts.save);
          await app.type('Prep');
          await app.tapText(texts.save);
          expect(find.text(texts.perDayPortions(3)), findsOneWidget);
          await check('13-recipe');
          await app.tapText(texts.change);
          await app.tapText(texts.portions(21));
          await app.tapText(texts.notForDays);
          await app.systemBack();
          await check('14-changes-ended');
          await app.tapText(texts.goOnCooking);
          await askDays(1, 1);
          await app.tapText(texts.takePortions(1));
          await app.tapText(texts.onlyDivide);
          await app.tapText(texts.goOn);
          await app.systemBack();
          await check('15-changes-one-day');
        });
      }
    }
  }
}
