// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'pots_harness.dart';

/// The page of the day in each state that looks different.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('the day fits 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          const dish = 'Hähnchenbrustfiletgeschnetzeltes mit Reis';
          final app = await startWithPrep(
            tester,
            name: dish,
            size: smallScreen,
            text: text,
            language: language,
          );

          await app.tapTab(texts.tabDay);
          await check('empty, nothing cooked');
          await app.tapTab(texts.tabRecipes);
          await app.tapText(dish);
          await app.tapText(texts.cookedIt);
          await app.tapText(texts.countWhatsLeft);
          await app.systemBack();
          await app.tapTab(texts.tabDay);
          await check('empty, with a pot');
          await app.tapText(texts.ateSomething);
          await app.tapText(texts.ateOne);
          await check('one eaten');
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.takeBack);
          await check('not saved');
          app.store.problem = null;
          for (final name in [dish, '']) {
            await app.tapText(texts.ateSomething);
            await app.tapText(texts.eatenOut);
            await app.type(name, into: find.byType(TextField).first);
            await app.tapText('700');
            await app.tapText(texts.addToMyDay);
            await check('with a number');
          }
          app.store.unreadable = 'day_entry';
          await app.tapText(texts.takeBack);
          await check('day not read');
          await app.restart(
            size: smallScreen,
            text: text,
            language: language,
            prepare: (store) => store.unreadable = 'pot',
          );
          await app.tapTab(texts.tabDay);
          await check('pots not read');
        });
      }
    }
  }
}
