// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/recipe_note.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'note_harness.dart';
import 'receive_harness.dart';
import 'scale_harness.dart';

/// Every page with the note of a recipe, in each state that looks different.
void main() {
  setUpAll(loadFont);

  const dish = 'Donauwelleneintopf für das ganze Wochenende';
  const word = 'Kartoffelpüreepulverpackung';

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
          final files = PhoneFiles(tester);
          final app = await openBowl(
            tester,
            name: dish,
            size: smallScreen,
            text: text,
            language: language,
          );
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);

          await check('01-none');
          await app.tapText(texts.addNote);
          await check('02-empty-field');
          app.store.problem = StoreProblem.diskFull;
          await app.type('$word\n$longNote');
          await app.tapText(texts.save);
          await check('03-not-saved');
          app.store.problem = null;
          await app.systemBack();
          await check('04-keep');
          await app.tapText(texts.keepThem);
          await check('05-long');
          await app.tapText(texts.readWholeNote);
          await check('06-whole');
          await app.tapText(texts.changeNote);
          await app.type('x ' * (mostNoteLength ~/ 2 - 1));
          await check('07-little-room');
          await app.type('x ' * mostNoteLength);
          await check('08-too-long');
          await app.type(shortNote);
          await app.tapText(texts.save);
          await check('09-short');
          await app.setPortions(21);
          await check('10-as-written');
          await app.tapText(texts.save);
          await check('11-save-for-others');
          await app.tapText(texts.asNewRecipe);
          await app.type('Bowl');
          await app.tapText(texts.save);
          await app.tapText(texts.change);
          await check('12-being-changed');
          await app.systemBack();

          await app.tapLabel(texts.moreForRecipe);
          await app.tapText(texts.sendRecipe);
          await app.waitFor(find.text(texts.pickMessenger));
          await check('13-send');
          await app.systemBack();
          await app.systemBack();
          await app.systemBack();

          await app.tapLabel(texts.moreForRecipes);
          await app.tapText(texts.sendRecipes);
          await app.tapText('Bowl');
          await app.tapText(dish);
          await app.tapText(texts.goOnWith(2));
          await app.waitFor(find.text(texts.pickMessenger));
          await check('14-send-two');

          final both = changed(await app.fileOf(names: ['Bowl', dish]), (it) {
            for (final recipe in it['recipes'] as List) {
              (recipe as Map)['name'] = '${recipe['name']} 2';
            }
          });
          final one = await sentBy(tester, (it) async {
            await it.cookChili();
            await it.note('Chili con carne', longNote);
          }, names: ['Chili con carne']);
          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: kitchenFoods,
          );
          await app.openFile(files, one, texts.someoneSent);
          await check('15-received');
          await tester.scrollUntilVisible(
            find.text(texts.keepRecipe),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await app.tapText(texts.keepRecipe);
          await app.waitFor(find.byType(RecipePage));
          await app.openFile(files, both, texts.someoneSent);
          await check('16-received-two');
        });

        testWidgets('a meal with nothing but a note fits, $name', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          final app = await openBowl(
            tester,
            size: smallScreen,
            text: text,
            language: language,
          );
          await tester.runAsync(() async {
            final meals = OpenMealStore(app.store.real);
            // One in the bin, one that is open.
            for (var i = 0; i < 2; i++) {
              final meal = await meals.start(riceBowl.first.$1);
              await meals.takeOut(meal.id, meal.ingredients.single.id);
              await meals.setNote(meal.id, '$word\n$longNote');
            }
          });
          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: bowlFoods,
          );
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          await check('17-only-note');
          await app.tapText(texts.goOnWithMeal);
          await check('18-only-note-open');
          await app.systemBack();
          await app.tapText(texts.tabMore);
          await app.tapText(texts.bin);
          await check('19-only-note-bin');
        });
      }
    }
  }
}
