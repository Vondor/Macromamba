// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../widgets/harness.dart';
import 'week_harness.dart';

/// The pages of step M5.4 in each state that looks different.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('earlier days fit 320 x 640, $name', (tester) async {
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
          );
          final back = find.bySemanticsLabel(texts.dayBefore);

          await app.tapTab(texts.tabDay);
          await check('today');
          await app.tap(back);
          await check('yesterday');
          // Where it was when it was tapped: a tap in the test scrolls to it.
          final place = tester.getRect(back);
          await app.tapText('Potato soup');
          await app.tapText(texts.when);
          await check('when');
          await app.tap(back);
          final there = tester.getRect(back);
          await app.tap(back);
          expect(tester.getRect(back), there);
          await check('when, on another day');
          await app.tap(find.textContaining('18:40').last);
          await check('changed');
          await app.tapText(texts.save);
          await check('moved');
          await app.tap(back);
          await check('nothing logged');
          expect(tester.getRect(back), place);
          await app.tapText(texts.addToThisDay);
          await check('add');
          await app.tap(find.text(texts.again).first);
          await check('added');
          app.store.unreadable = 'day_entry';
          await app.tap(back);
          await check('not read');
          await app.tapLabel(texts.weeks);
          await app.tapLabel(texts.goToDay);
          await check('month, not read');
          app.store.unreadable = null;
          await app.tapLabel(texts.monthBefore);
          await app.tapLabel(texts.monthAfter);
          await check('month');
        });
      }
    }
  }

  testWidgets('seven days fit side by side on a phone of 360 dp', (
    tester,
  ) async {
    final app = await startOnThursday(tester, size: const Size(360, 640));
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    await app.tapLabel('Go to a day');
    expect(
      tester.getTopLeft(find.text('28')).dy,
      tester.getTopLeft(find.text('30')).dy,
    );
    await expectPageFits(tester, 'month at 360', text: 1);
  });
}
