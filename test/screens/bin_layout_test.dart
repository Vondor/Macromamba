// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'bin_harness.dart';
import 'cook_harness.dart';

/// The bin and the ways into it, in each state that looks different.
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

          await app.start(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabMore);
          await check('more');
          await app.tapText(texts.bin);
          await check('empty');
          expect(find.text(texts.emptyBin), findsNothing);
          await app.systemBack();

          const recipe = 'Donauwelleneintopf für das ganze Wochenende';
          await app.fillBin(recipe: recipe, food: 'Proteinnudelauflauf');
          // An open meal, and the pages know of it.
          await app.tapText(texts.tabCook);
          await app.tapLabel(texts.searchLabel);
          await app.type('x0');
          await app.systemBack();
          await app.tapText(texts.tabMore);
          await app.tapText(texts.bin);
          expect(find.textContaining(texts.goneIn(27)), findsOneWidget);
          await check('full');
          final soon = find.textContaining(texts.goneSoon);
          await tester.scrollUntilVisible(soon, 100);
          expect(soon, findsOneWidget);
          await tester.scrollUntilVisible(find.text(recipe), -100);
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(recipe);
          expect(find.text(texts.notSavedFull), findsOneWidget);
          await check('not brought back');
          app.store.problem = null;
          await app.tapText(recipe);
          for (final it in [
            find.text(texts.binFood('Proteinnudelauflauf')),
            soon,
          ]) {
            await tester.scrollUntilVisible(it, 100);
            await app.tap(it);
          }
          await check('brought back');

          // Below the list if the text is large.
          await tester.scrollUntilVisible(find.text(texts.emptyBin), 100);
          await app.tapText(texts.emptyBin);
          await check('question');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.emptyIt);
          await check('not emptied');
          app.store.problem = null;
          await app.tapText(texts.keepEverything);
          await app.systemBack();
          app.store.readProblem = StoreProblem.other;
          await app.tapText(texts.bin);
          await check('unread');
          app.store.readProblem = null;
          await app.tapText(texts.tryAgain);
          await app.systemBack();

          await app.tapText(texts.tabRecipes);
          await app.tapText(recipe);
          await app.tapText(texts.change);
          await app.setPortions(9);
          await app.restart(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabRecipes);
          await app.tap(find.text(recipe));
          await app.tapLabel(texts.moreForRecipe);
          await check('menu');
          await app.tapText(texts.delete);
          expect(find.text(texts.changesGoAlong), findsOneWidget);
          await check('delete');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.delete);
          await check('not deleted');
        });
      }
    }
  }
}
