// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'scale_harness.dart';

/// Every page of cooking more or less of a recipe, in each state that looks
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
          final texts = lookupAppTexts(Locale(language));
          final app = await openBowl(
            tester,
            name: 'Donauwelleneintopf für das ganze Wochenende',
            division: (portions: 2, mealsPerDay: 2),
            finishedGrams: 700,
            size: smallScreen,
            text: text,
            language: language,
          );
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          final oil = switch (language) {
            'de' => 'Öl',
            'pl' => 'Olej',
            _ => 'Oil',
          };
          await check('01-recipe');
          await app.setPortions(42);
          await check('02-whole-times');
          await app.tapText(oil);
          await check('03-ingredient');
          await app.type('8');
          await check('04-less');
          await app.type('0');
          await check('05-nothing');
          await app.type('1.234');
          await check('06-ambiguous');
          await app.type('8');
          await app.tapText(
            texts.takeAmount(
              '8 ${switch (language) {
                'de' => 'Esslöffel',
                'pl' => 'łyżek',
                _ => 'tablespoons',
              }}',
            ),
          );
          await check('07-own-amount');
          await app.tapText(oil);
          await check('08-back-to');
          await app.systemBack();
          await app.setPortions(999);
          await check('09-other-number');
          await app.tapText('Broccoli');
          await check('10-grams');
          await app.type('');
          await check('11-empty');
          await app.systemBack();
          await app.type('1000');
          await check('12-too-many');
          await app.type('1');
          await check('13-less-than-the-recipe');
          await app.systemBack();
          await check('13-leave');
          await app.tapText(texts.goOnCooking);
          await app.setPortions(3);
          await app.tapText(oil);
          await app.type('100');
          expect(find.text(texts.takeGrams('100 g')), findsOneWidget);
          await check('13-meant-grams');
          await app.type('1.5');
          await app.systemBack();

          await app.setPortions(42);
          await app.tapText(texts.save);
          await check('14-save');
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.insteadOfOldOne);
          await check('15-not-saved');
          app.store.problem = null;
          await app.tapText(texts.asNewRecipe);
          await check('16-name');
          await app.systemBack();
          await app.systemBack();

          await app.setPortions(2);
          await app.tapText(texts.change);
          for (final (page, days, meals) in [
            ('17-more', 21, 2),
            ('18-less', 1, 1),
            ('19-more-uneven', 3, 1),
          ]) {
            await app.tapText(texts.portions(2));
            await app.type('$meals', into: find.byType(StepperField).at(1));
            await app.type('$days', into: find.byType(StepperField).first);
            await check('$page-days');
            await app.tapText(texts.takePortions(days * meals));
            await check(page);
            await app.systemBack();
            await app.systemBack();
          }
        });
      }
    }
  }
}
