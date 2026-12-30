// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Every page that asks for an amount in units or shows one, in each state that
/// looks different (step M3.2).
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

          final (oil, onion, tea) = switch (language) {
            'de' => ('Öl', 'Zwiebel', 'Rätseltee'),
            'pl' => ('Olej', 'Cebula', 'Herbata zagadka'),
            _ => ('Oil', 'Onion', 'Mystery tea'),
          };
          String one(KitchenUnit unit) => texts.counted(KitchenCount.one, unit);
          Finder button() => find.byType(AppButton).last;
          Future<void> openAmount(String food) async {
            await app.type(food);
            await app.tap(find.byType(AppRow).first);
          }

          await app.start(
            openFoods: kitchenFoods,
            size: smallScreen,
            text: text,
            language: language,
          );
          await app.tapLabel(texts.searchLabel);
          await openAmount('Butter');
          await check('01-slice');
          await app.type('');
          await check('02-slices-empty');
          await app.tapText(one(KitchenUnit.tablespoon));
          await app.type('1½');
          await check('03-tablespoons');
          await app.type('1.500');
          await check('04-unclear');
          await app.type('99999');
          await check('05-very-many');
          await app.type('1½');
          await app.tapText(
            texts.oneWeighs(
              one(KitchenUnit.tablespoon),
              texts.enteredGrams(14),
            ),
          );
          await check('06-weight-of-one');
          await app.type('x', into: find.byType(TextField).last);
          await check('07-weight-unclear');
          await app.type('12,3', into: find.byType(TextField).last);
          app.store.problem = StoreProblem.diskFull;
          await app.tap(button());
          await check('08-not-saved');
          app.store.problem = null;
          await app.tap(button());

          await app.tapText(texts.addFood);
          await openAmount(onion);
          await app.tapText(one(KitchenUnit.piece));
          await app.type('2');
          await check('09-pieces');
          await app.type('160');
          expect(find.text(texts.takeGrams(texts.enteredGrams(160))), findsOne);
          await check('30-meant-grams');
          await app.type('2');
          await app.tapLabel(texts.whereFrom);
          await check('10-info-estimates');
          await app.systemBack();
          await app.tap(button());

          await app.tapText(texts.addFood);
          await openAmount(oil);
          await app.tapLabel(texts.whereFrom);
          await check('11-info-source');
          await app.tapText(one(KitchenUnit.teaspoon));
          await check('12-weights');
          await app.tapText(texts.moreUnits);
          await check('13-weights-all');
          await app.type('x', into: find.byType(TextField).first);
          await check('14-weights-unclear');
          await app.systemBack();
          await check('24-not-saved-yet');
          await app.tapText(texts.goOnTyping);
          Finder weight(KitchenUnit unit) => find.descendant(
            of: find.byWidgetPredicate(
              (it) =>
                  it is AppField && it.label == texts.weightOfUnit(one(unit)),
            ),
            matching: find.byType(TextField),
          );
          await app.type('', into: find.byType(TextField).first);
          await app.type('4', into: weight(KitchenUnit.teaspoon));
          await app.type('12', into: weight(KitchenUnit.tablespoon));
          await app.tapText(texts.save);
          await app.tapText(one(KitchenUnit.tablespoon));
          // Two ways back to ours beside each other.
          expect(
            find.text(texts.backToWeight(texts.enteredGrams(13.5))),
            findsOneWidget,
          );
          expect(
            find.text(texts.backToWeight(texts.enteredGrams(4.5))),
            findsOneWidget,
          );
          await check('25-weights-own');
          await app.systemBack();
          await app.systemBack();
          await app.tapText(
            texts.oneWeighs(
              one(KitchenUnit.tablespoon),
              texts.enteredGrams(12),
            ),
          );
          await check('26-weight-own');
          await app.tapText(texts.backToWeight(texts.enteredGrams(13.5)));
          await check('27-weight-ours-again');
          await app.tap(button());

          await app.tapText(texts.addFood);
          await openAmount(tea);
          await check('15-grams-only');
          await app.systemBack();
          await app.systemBack();
          await check('16-meal');
          await app.tapText('Butter');
          await check('17-ingredient');
          await app.tapText(texts.chooseGrams);
          await check('18-ingredient-grams');
          await app.systemBack();
          await app.tapText(oil);
          await check('19-ingredient-spoon');
          await app.systemBack();

          await app.systemBack();
          await app.tapText(texts.tabMore);
          await check('20-more');
          await app.tapText(texts.myFoods);
          await app.tapLabel(texts.addOwnFood);
          for (final (label, typed) in [
            (texts.foodName, 'Bohneneintopf'),
            (texts.caloriesField, '120'),
          ]) {
            await app.type(
              typed,
              into: find.descendant(
                of: find.byWidgetPredicate(
                  (it) => it is AppField && it.label == label,
                ),
                matching: find.byType(TextField),
              ),
            );
          }
          await app.tapText(texts.save);
          await app.tapText('Bohneneintopf');
          await check('21-own-food');
          await app.tapText(texts.unitWeights);
          await check('22-own-food-weights');

          // The own weights can't be read.
          await app.restart(
            openFoods: kitchenFoods,
            size: smallScreen,
            text: text,
            language: language,
            prepare: (store) => store.unreadable = 'unit_weight',
          );
          await app.tapLabel(texts.searchLabel);
          await openAmount(onion);
          expect(find.text(texts.ownWeightsUnread), findsOneWidget);
          await check('23-weights-unread');
          await app.tapLabel(texts.whereFrom);
          await check('28-info-unread');
          await app.systemBack();
          await app.systemBack();
          await app.type('');
          await openAmount(tea);
          await app.tapText(texts.usePieces);
          expect(find.text(texts.ownWeightsGone), findsOneWidget);
          await check('29-own-weights-unread');

          // What one of it is.
          await app.restart(
            openFoods: notedFoods,
            size: smallScreen,
            text: text,
            language: language,
          );
          await app.tapLabel(texts.searchLabel);
          final (rice, piece) = (
            {'de': 'Reis', 'pl': 'Ryż'}[language] ?? 'Rice',
            one(KitchenUnit.piece),
          );
          await openAmount(rice);
          await check('31-small-piece');
          await app.tapText(one(KitchenUnit.pack));
          await check('32-large-one');
          await app.systemBack();
          await openAmount(onion);
          await app.tapText(texts.oneWeighs(piece, texts.enteredGrams(1000)));
          await check('33-weight-without-peel');
          await app.tapLabel(texts.whereFrom);
          await check('34-info-size');
          await app.tapText(piece);
          await check('35-weights-size');
        });
      }
    }
  }
}
