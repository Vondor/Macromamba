// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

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

  // Very large numbers, a true 0, 29 February and a clock that was ahead.
  for (final text in [1.3, 1.5, 2.0]) {
    for (final language in ['de', 'en', 'pl']) {
      final name = '$language-${(text * 100).round()}';
      testWidgets('extremes fit 320 x 640, $name', (tester) async {
        final texts = lookupAppTexts(Locale(language));
        Future<void> check(String page) =>
            expectPageFits(tester, page, text: text);
        final app = await startOnThursday(
          tester,
          now: () => DateTime(2028, 3, 1, 13),
          size: smallScreen,
          text: text,
          language: language,
          prepare: (db) async {
            for (final (day, name, values) in [
              ('2028-02-29', 'Feast', dish(12000, 1000, 500, 200)),
              ('2028-02-29', 'Jam', dish(null)),
              ('2028-02-28', 'Water', dish(0, 0, 0, 0)),
              ('2028-02-22', 'Bread', dish(12345.6, 900)),
              ('2028-02-24', 'Jam', dish(null)),
              ('2028-02-25', 'Jam', dish(null, null, null, 5)),
              ('2028-02-26', 'Jam', dish(1500, 100, 40)),
              ('2028-03-03', 'Bread', dish(200)),
              ('2029-03-03', 'Bread', dish(200)),
            ]) {
              await eatFood(db, name, values, day, '18:00');
            }
            await DayStore(db).add(Eaten.number('Restaurant', 11000), (
              day: '2028-02-23',
              time: '19:00',
            ));
          },
        );
        await app.tapTab(texts.tabDay);
        await app.tapLabel(texts.weeks);
        await check('this week');
        await app.tapLabel(texts.weekBefore);
        await check('last week');
        await app.tapLabel(texts.goToDay);
        await check('month');
        await app.systemBack();
        await app.tap(find.textContaining('2029'));
        await check('a day to come');
        await app.tapText('Bread');
        await app.tapText(texts.removeFromDay);
        await check('a day to come, now empty');
        await app.tap(find.text(texts.today).last);
        await app.tapLabel(texts.dayBefore);
        await check('29 February');
      });
    }
  }
}
