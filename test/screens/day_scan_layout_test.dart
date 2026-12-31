// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/platform/barcode_camera.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'scan_harness.dart';

/// The pages that look different when a package is scanned for the day.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('a package for the day fits 320 x 640, $name', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          final app = ScanTester(tester);
          await app.start(
            size: smallScreen,
            text: text,
            language: language,
            openFoods: kitchenFoods,
          );
          await app.tapTab(texts.tabDay);
          await app.tapText(texts.ateSomething);
          await check('what did you eat');
          await app.tapText(texts.singleFood);
          await check('which food');
          await app.type('qqqq');
          await check('no food found');
          await app.systemBack();

          app.problem = CameraProblem.denied;
          await app.tapText(texts.scanPackage);
          await check('no camera');
          await app.systemBack();
          app.problem = null;

          for (final (page, answer) in <(String, Lookup)>[
            ('missing', const ProductMissing()),
            ('without values', const ProductWithoutValues()),
            for (final it in LookupProblem.values) (it.name, LookupFailed(it)),
          ]) {
            app.list.answers[oatBarcode] = answer;
            await app.tapText(texts.scanPackage);
            await app.scan(oatBarcode);
            expect(find.text(texts.justGuessCalories), findsOneWidget);
            await check(page);
            await app.systemBack();
          }

          app.knows(
            found(name: 'Oat biscuits with pumpkin seeds and dark chocolate'),
          );
          await app.tapText(texts.scanPackage);
          await app.scan(oatBarcode);
          await app.tapText(texts.yesThatsRight);
          await check('how much');
          await app.type('50');
          await app.tapText(texts.addToMyDay);
          await check('the day');
          await app.tapText(texts.ateSomething);
          await check('eaten before');
          await app.tapText(
            'Oat biscuits with pumpkin seeds and dark chocolate',
          );
          await check('another amount');
        });
      }
    }
  }
}
