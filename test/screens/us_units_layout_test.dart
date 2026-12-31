// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../widgets/harness.dart';
import 'gym_harness.dart';

/// Every page that shows an amount, in US units (step M3.8).
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets('US units fit 320 x 640, '
            '$language-${brightness.name}-${(text * 100).round()}', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = await startGym(
            tester,
            isOn: brightness == Brightness.dark,
            size: smallScreen,
            text: text,
            language: language,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          await app.tapTab(texts.tabMore);
          await app.tapText(texts.settingsTitle);
          await app.tapText(texts.unitsTitle);
          await check('units');
          await app.tapText(texts.unitsUs);
          await check('units-us');
          await app.systemBack();
          await app.systemBack();
          await app.tapTab(texts.tabCook);
          await gymTour(app, texts, check);
        });
      }
    }
  }
}
