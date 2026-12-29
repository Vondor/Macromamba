// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Every page of cooking a meal, in each state that looks different.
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

          Future<void> check(String page) async {
            expectNothingCutOff(tester);
            // As a very high screen, so that all of it counts, not only what is
            // scrolled into view.
            setScreen(tester, size: const Size(320, 6000), text: text);
            await tester.pumpAndSettle();
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
            for (final MapEntry(key: pair, value: where) in colorPairs(
              tester,
            ).entries) {
              expect(
                contrast(pair.front, pair.back),
                greaterThanOrEqualTo(pair.isLargeText || pair.isIcon ? 3 : 4.5),
                reason: '$page, $where: $pair',
              );
            }
            setScreen(tester, size: smallScreen, text: text);
            await tester.pumpAndSettle();
          }

          Finder button() => find.byType(AppButton).last;
          Future<void> openAmount(String food) async {
            await app.type(food);
            await app.tap(find.byType(AppRow).first);
          }

          final names = {
            'de': ('Hackfleisch', 'Rätselmarmelade', 'Zwiebel'),
            'en': ('Minced beef', 'Mystery jam', 'Onion'),
            'pl': ('Mięso mielone', 'Dżem zagadka', 'Cebula'),
          }[language]!;
          final (beef, jam, onion) = names;

          await app.start(size: smallScreen, text: text, language: language);
          expect(
            Theme.of(tester.element(find.text(texts.cookTitle))).brightness,
            brightness,
          );
          await check('01-main');

          await app.tapLabel(texts.searchLabel);
          await openAmount(beef);
          await check('02-amount-empty');
          await app.type('1.500');
          await check('03-amount-unclear');
          app.store.problem = StoreProblem.diskFull;
          await app.type('500,12');
          await app.tap(button());
          await check('04-amount-not-saved');
          app.store.problem = null;
          await app.tap(button());

          await app.tapText(texts.addFood);
          await openAmount(onion);
          await app.type('160');
          await check('05-amount');
          await app.tapLabel(texts.whereFrom);
          await check('05a-food-info');
          await app.systemBack();
          await app.tap(button());
          await app.setPortions(4);
          await app.enter();
          await check('06-meal');

          await app.tapText(texts.seeAllValues);
          await check('06a-nutrients');
          await app.tapText(texts.weighFinished);
          await check('06b-finished-empty');
          await app.type('1.900');
          await check('06c-finished-unclear');
          app.store.problem = StoreProblem.other;
          await app.type('1900');
          await app.tap(button());
          await check('06d-finished-heavier-not-saved');
          app.store.problem = null;
          await app.type('500,12');
          await app.tap(button());
          await check('06e-meal-weighed');
          await app.tapText(texts.finishedWeight);
          await check('06f-finished-lighter');
          await app.type('5');
          await check('06g-finished-impossible');
          await app.tap(button());
          expect(find.text(texts.weightImpossible), findsOneWidget);
          await check('06h-meal-impossible');
          await app.tapText(texts.finishedWeight);
          await app.systemBack();

          await app.tapText(texts.addFood);
          await check('07-add');
          await openAmount(jam);
          await app.type('123456');
          await app.tap(button());
          app.store.problem = StoreProblem.other;
          await app.setPortions(999);
          await app.type('1000', into: find.byType(TextField));
          await check('08-meal-at-least-not-saved');
          app.store.problem = null;
          await app.tapText(texts.weighAgain);
          await app.type('123456');
          await check('08a-finished-at-least');
          await app.tapLabel(texts.back);
          await app.tapText(texts.finishedWeight);
          await app.tapText(texts.removeWeight);

          await app.tapText(onion);
          await check('09-ingredient');
          await app.tapText(texts.takeItOut);
          await check('10-meal-taken-out');
          await app.systemBack();
          await check('11-main-go-on');

          await app.tapLabel(texts.searchLabel);
          await openAmount(onion);
          await app.type('5');
          await app.tap(button());
          await check('12-meal-after-another');
          await app.tapText(onion);
          await app.tapText(texts.takeItOut);
          await check('13-meal-empty');
          await app.systemBack();
          await check('14-main-meal-before');
          await app.tap(find.byType(AppButton));
          await check('15-meal-before');
          await app.systemBack();
          await app.tapLabel(texts.searchLabel);
          expect(find.text(texts.newMeal), findsOneWidget);
          await check('16-new-meal');
        });
      }
    }
  }
}
