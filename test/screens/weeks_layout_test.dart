// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/data/day_store.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'week_harness.dart';

/// The page of step M5.10 in each state that looks different.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('weeks fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          final app = await startOnThursday(
            tester,
            size: smallScreen,
            text: text,
            language: language,
            prepare: (db) async {
              await eatInPictures(db);
              await DayStore(db).add(Eaten.number('Restaurant', 700), (
                day: '2026-12-29',
                time: '19:00',
              ));
              await eatFood(
                db,
                'Mystery jam',
                dish(null),
                '2026-11-24',
                '18:00',
              );
            },
          );
          await app.tapTab(texts.tabDay);
          await app.tapLabel(texts.weeks);
          await check('this week');
          await app.tapLabel(texts.weekBefore);
          await check('last week');
          await app.tapText(texts.showAllEaten);
          await check('all weeks');
          for (var i = 0; i < 4; i++) {
            await app.tapLabel(texts.weekBefore);
          }
          await check('nothing complete');
          app.store.brokenDay = '2026-12-23';
          await app.systemBack();
          await app.tapLabel(texts.weeks);
          await app.tapLabel(texts.weekBefore);
          await check('a day not read');
          app.store.unreadable = 'day_entry';
          await app.tapText(texts.tryAgain);
          await check('not read');
        });

        testWidgets('the first days fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          final app = CookingTester(tester)
            ..now = () => DateTime(2026, 12, 31, 13);
          await app.start(size: smallScreen, text: text, language: language);
          await app.tapTab(texts.tabDay);
          await app.tapLabel(texts.weeks);
          await expectPageFits(tester, 'nothing logged', text: text);
          await tester.runAsync(
            () => eatFood(
              app.store.real,
              'Soup',
              dish(400),
              '2026-12-31',
              '12:00',
            ),
          );
          await app.systemBack();
          await app.tapLabel(texts.weeks);
          await expectPageFits(tester, 'the first day', text: text);
        });
      }
    }
  }
}
