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

/// Every page of the recipes, in each state that looks different.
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
          Finder button() => find.byType(AppButton).last;
          Future<void> pick(String food, String grams) async {
            await app.type(food);
            await app.tap(find.byType(AppRow).first);
            await app.type(grams);
            await app.tap(button());
          }

          final (beef, jam, onion) = switch (language) {
            'de' => ('Hackfleisch', 'Rätselmarmelade', 'Zwiebel'),
            'pl' => ('Mięso mielone', 'Dżem zagadka', 'Cebula'),
            _ => ('Minced beef', 'Mystery jam', 'Onion'),
          };

          await app.start(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabRecipes);
          expect(
            Theme.of(tester.element(find.text(texts.noRecipes))).brightness,
            brightness,
          );
          await check('01-none-yet');
          app.store.readProblem = StoreProblem.other;

          await app.tapText(texts.newRecipe);
          app.store.readProblem = null;
          await pick(beef, '500');
          await app.tapText(texts.addFood);
          await pick(onion, '160,5');
          await app.setPortions(4);
          await app.tapText(texts.finishedWeight);
          await app.type('600,5');
          await app.tap(button());
          await check('02-meal');

          await app.tapText(texts.save);
          await check('03-save-without-name');
          app.store.problem = StoreProblem.diskFull;
          await app.type('Donauwelleneintopf für das ganze Wochenende');
          await app.tapText(texts.save);
          await check('04-not-saved');
          app.store.problem = null;
          await app.tapText(texts.save);
          await check('05-recipe');

          await app.tapLabel(texts.moreForRecipe);
          await check('06-menu');
          await app.tapText(texts.rename);
          await check('07-rename');
          await app.systemBack();
          await app.tapText(texts.makeCopy);
          await check('08-copy');
          await app.systemBack();
          await check('09-list');
          await app.type('xyz');
          await check('10-nothing-found');
          await app.type('donau');

          await app.tap(find.byType(AppRow).first);
          await app.tapText(texts.change);
          await app.tapText(texts.addFood);
          await pick(jam, '10');
          await app.tap(find.text(beef));
          await app.type('400');
          await app.tap(button());
          await app.tap(find.text(onion));
          await app.tapText(texts.takeItOut);
          await app.setPortions(5);
          await check('11-changing');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.save);
          await check('12-changes-not-saved');
          await app.tapLabel(texts.back);
          expect(find.text(texts.keepChanges), findsOneWidget);
          await check('13-keep');
          await app.tapText(texts.keepThem);
          await check('14-not-kept');
          app.store.problem = null;
          await app.tapText(texts.goOnCooking);
          for (final food in [beef, jam]) {
            await app.tap(find.text(food));
            await app.tapText(texts.takeItOut);
          }
          await app.tapLabel(texts.back);
          expect(find.text(texts.recipeNeedsFood), findsOneWidget);
          await check('15-emptied');

          await app.restart(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabRecipes);
          await check('16-list-with-changes');
          await app.tap(find.byType(AppRow).first);
          await check('17-recipe-with-changes');
          app.store.readProblem = StoreProblem.other;
          await app.systemBack();
          await app.tap(find.byType(AppRow).last);
          await check('18-unread');
        });
      }
    }
  }

  testWidgets('a list that cannot be read says so and tries again', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start(
      size: smallScreen,
      text: 2,
      prepare: (store) => store.readProblem = StoreProblem.other,
    );
    await app.tapText('Recipes');
    expect(find.text('No recipes yet'), findsNothing);
    expect(find.textContaining('We can’t read that right now'), findsOneWidget);
    await expectPageFits(tester, 'unread', text: 2);
    app.store.readProblem = null;
    await app.tapText('Try again');
    expect(find.text('No recipes yet'), findsOneWidget);
  });
}
