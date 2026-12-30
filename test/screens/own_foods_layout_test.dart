// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Every page about own foods, in each state that looks different.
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

          /// The field in use and nothing cut off, with the keyboard open.
          Future<void> checkWithKeyboard(String label) async {
            final field = find.descendant(
              of: find.byWidgetPredicate(
                (it) => it is AppField && it.label == label,
              ),
              matching: find.byType(EditableText),
            );
            await tester.ensureVisible(field);
            tester.view.viewInsets = const FakeViewPadding(bottom: 280);
            await tester.showKeyboard(field);
            await tester.pumpAndSettle();
            expect(tester.getRect(field).bottom, lessThanOrEqualTo(640 - 280));
            expect(tester.getRect(field).top, greaterThanOrEqualTo(0));
            expect(tester.takeException(), isNull);
            tester.view.viewInsets = FakeViewPadding.zero;
            await tester.pumpAndSettle();
          }

          Future<void> fill(String label, String text) => app.type(
            text,
            into: find.descendant(
              of: find.byWidgetPredicate(
                (it) => it is AppField && it.label == label,
              ),
              matching: find.byType(TextField),
            ),
          );
          final protein = texts.gramsField(texts.protein);
          final salt = texts.gramsField(texts.salt);
          final (rice, onion) = switch (language) {
            'de' => ('Reis, trocken', 'Zwiebel'),
            'pl' => ('Ryż, suchy', 'Cebula'),
            _ => ('Rice, dry', 'Onion'),
          };

          await app.start(size: smallScreen, text: text, language: language);
          await app.tapLabel(texts.searchLabel);
          await check('01-search-before');
          await app.type(rice);
          await check('02-search-found');
          await app.type('proteinnudeln');
          await check('03-nothing-found');
          await app.tap(find.byType(AppRow).first);
          await check('04-form');
          await checkWithKeyboard(texts.caloriesField);
          await checkWithKeyboard(protein);
          await fill(texts.caloriesField, '1427');
          await fill(texts.gramsField(texts.carbs), '40 x');
          await check('05-form-unreadable');
          await fill(texts.gramsField(texts.carbs), '40');
          await fill(texts.gramsField(texts.fat), '3,5');
          await fill(protein, '32');
          await app.tapText(texts.moreFields);
          await check('06-form-kilojoules');
          await checkWithKeyboard(salt);
          await fill(texts.caloriesField, '95');
          await fill(texts.gramsField(texts.carbs), '5,15');
          await fill(texts.gramsField(texts.fat), '0');
          await fill(protein, '0');
          await fill(salt, '<0,5 g');
          await check('06b-form-kcal-or-kj');
          await checkWithKeyboard(texts.caloriesField);
          await fill(texts.caloriesField, '1427');
          await fill(texts.gramsField(texts.carbs), '40');
          await fill(texts.gramsField(texts.fat), '3,5');
          await fill(protein, '32');
          await fill(salt, '');
          await app.systemBack();
          await check('07-leave');
          await app.tapText(texts.goOnTyping);
          await fill(texts.gramsField(texts.sugar), '45');
          await fill(texts.gramsField(texts.saturatedFat), '5');
          await fill(texts.gramsField(texts.fibre), '40');
          await app.tapText(texts.save);
          await check('08-doubts');
          await app.tapText(texts.checkAgain);
          await fill(texts.caloriesField, '341');
          await fill(texts.gramsField(texts.sugar), '3');
          await fill(texts.gramsField(texts.saturatedFat), '');
          await fill(texts.gramsField(texts.fibre), '');
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.save);
          await check('09-form-not-saved');
          app.store.problem = null;
          await app.tapText(texts.save);
          await check('10-amount');
          await app.type('200');
          await app.tapLabel(texts.whereFrom);
          await check('11-info-typed-in');
          await app.systemBack();
          await app.tap(find.byType(AppButton).last);

          await app.tapText(texts.addFood);
          await app.type(onion);
          await app.tap(find.byType(AppRow).first);
          await app.type('100');
          await app.tapLabel(texts.whereFrom);
          await check('12-info-of-the-app');
          await app.tapText(texts.copyAndChange);
          await check('13-form-of-a-copy');
          await fill(texts.caloriesField, '40');
          await app.tapText(texts.save);
          await app.tapLabel(texts.whereFrom);
          await check('14-info-copied');
          await app.systemBack();
          await app.tap(find.byType(AppButton).last);
          await app.tapText(texts.save);
          await app.type('Lunch');
          await app.enter();
          await app.systemBack();
          await app.tapText(texts.tabCook);
          await app.tapLabel(texts.searchLabel);
          await check('15-often-used');
          await app.type('proteinn');
          await check('16-search-own');
          await app.tap(find.byType(AppRow).first);
          await app.type('80');
          await app.tap(find.byType(AppButton).last);
          await app.systemBack();

          await app.tapText(texts.tabMore);
          await check('17-more');
          await app.tapText(texts.myFoods);
          await check('18-my-foods');
          await app.type('zzz');
          await check('19-my-foods-nothing');
          await app.type('');
          await app.tapText('Proteinnudeln');
          await check('20-form-of-a-change');
          await fill(texts.foodName, texts.nameOfCopy(onion));
          await check('21-form-name-taken');
          await fill(texts.foodName, 'Proteinnudeln, rot');
          await app.tapText(texts.save);
          await check('22-used');
          await app.tapText(texts.changeEverywhere);
          await app.tapText('Proteinnudeln, rot');
          await app.tapText(texts.delete);
          await check('23-delete');
          await app.tapText(texts.delete);
          await check('24-my-foods-deleted');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.undo);
          await check('25-undo-failed');
          app.store.problem = null;
          // The way back is gone with the page.
          await app.systemBack();
          await app.tapText(texts.myFoods);
          await app.tapText(texts.nameOfCopy(onion));
          await app.tapText(texts.delete);
          await app.tapText(texts.delete);
          await app.systemBack();
          await app.tapText(texts.myFoods);
          await check('26-my-foods-empty');
          await app.tap(find.byType(AppButton).last);
          await check('27-form-without-name');
          await app.systemBack();
          await app.systemBack();

          await app.tapText(texts.tabCook);
          await app.tapText(texts.goOnWithMeal);
          await app.tapText('Proteinnudeln, rot');
          await app.tapLabel(texts.whereFrom);
          await check('28-info-deleted');
          await app.systemBack();
          await app.systemBack();

          await app.tapText(texts.addFood);
          await app.type('proteinnudelauflauf 250 g');
          await app.tap(find.byType(AppRow).first);
          await check('29-form-with-all-fields');
          await app.tapText(texts.save);
          await check('30-amount-no-calories');
          await app.type('200');
          await app.tap(find.byType(AppButton).last);
          await app.tapText('Proteinnudelauflauf');
          await check('31-ingredient-no-calories');
          await app.systemBack();
          await app.tapText(texts.addFood);
          await app.type(onion);
          await app.tap(find.byType(AppRow).first);
          await app.type('100');
          await app.tap(find.byType(AppButton).last);
          await app.tapText(onion);
          await app.tapLabel(texts.whereFrom);
          await app.tapText(texts.copyAndChange);
          app.store
            ..problemAfter = 1
            ..problem = StoreProblem.diskFull;
          await app.tapText(texts.save);
          await check('32-copy-not-in-the-pot');
        });
      }
    }
  }
}
