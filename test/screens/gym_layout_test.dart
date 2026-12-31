// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../widgets/harness.dart';
import 'gym_harness.dart';

/// Every page that the gym view of step M3.6 changes.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets('the gym view fits 320 x 640, '
            '$language-${brightness.name}-${(text * 100).round()}', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = await startGym(
            tester,
            size: smallScreen,
            text: text,
            language: language,
          );
          final texts = lookupAppTexts(Locale(language));
          await gymTour(
            app,
            texts,
            (page) => expectPageFits(tester, page, text: text),
          );
          // With something unknown.
          await app.tapTab(texts.tabRecipes);
          await app.type('Stew 14');
          await expectPageFits(tester, 'found', text: text);
          await app.tap(find.text('Stew 14').last);
          await expectPageFits(tester, 'at least', text: text);
        });
      }
    }
  }
}
