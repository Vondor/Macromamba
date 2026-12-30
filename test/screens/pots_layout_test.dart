// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'pots_harness.dart';

/// Every page of the cooked pots, in each state that looks different.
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
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          final app = await startWithPrep(
            tester,
            name: 'Hähnchenbrustfiletgeschnetzeltes mit Reis',
            size: smallScreen,
            text: text,
            language: language,
          );

          await app.tapText(texts.tabRecipes);
          await app.tapText('Hähnchenbrustfiletgeschnetzeltes mit Reis');
          await check('01-recipe');
          await app.tapText(texts.cookedIt);
          await check('02-cooked-days');
          await app.tapText(texts.cookedOn);
          await check('03-day');
          await app.tapText(texts.yesterday);
          await app.tapText(texts.otherNumber);
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.countWhatsLeft);
          await check('04-cooked-number-not-saved');
          app.store.problem = null;
          await app.tapText(texts.anythingDifferent);
          await check('05-only-this-pot');
          await app.tapText(texts.done);
          await app.tapText(texts.countWhatsLeft);
          await check('06-pots');

          await app.tapText(texts.otherChange);
          await check('07-pot');
          await app.type('1.000', into: find.byType(StepperField));
          await check('08-pot-wrong');
          await app.systemBack();
          await check('08b-left-no-number');
          await app.tapText(texts.goOnTyping);
          await app.type('0.5', into: find.byType(StepperField));
          await check('08c-pot-set');
          await app.tapText(texts.ateHalf);
          await check('08d-left-not-saved');
          await app.tapText(texts.saveLeft(0.5));
          await check('09-pots-half-undo');
          await app.tapText(texts.ateOne);
          await check('10-more-than-left');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.onlyTheRest(texts.portions(0.5)));
          await check('11-more-than-left-not-saved');
          app.store.problem = null;
          await app.tapText(texts.countAnyway(texts.portions(1)));
          await check('12-pots-empty-undo');
          await app.tapText(texts.otherChange);
          await check('13-pot-empty');
          await app.tapText(texts.whatsInPot);
          await check('14-contents');
          await app.systemBack();
          await app.tapText(texts.deletePot);
          await check('15-delete');
          await app.systemBack();
          await app.systemBack();
          await app.systemBack();
          await app.tapText(texts.tabMore);
          await check('16-more');
          await app.tapText(texts.cookedAhead);
          await check('17-nothing-ahead');
          // Below the fold with large text, and not built before.
          await tester.scrollUntilVisible(
            find.text(texts.showEmptyPots(1)),
            200,
            scrollable: find.byType(Scrollable).last,
          );
          await app.tapText(texts.showEmptyPots(1));
          await app.tapText(texts.otherChange);
          await app.tapText(texts.deletePot);
          await app.tapText(texts.delete);
          await tester.pumpAndSettle(const Duration(seconds: 9));
          await app.systemBack();
          await app.tapText(texts.bin);
          await check('18-bin');
        });
      }
    }
  }
}
