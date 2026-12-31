// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/platform/barcode_camera.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'scan_harness.dart';

/// Every page about packages, in each state that looks different.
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
          final app = ScanTester(tester)..hasSettings = false;
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);

          await app.start(size: smallScreen, text: text, language: language);
          await check('01-cook');
          await app.tapLabel(texts.searchLabel);
          await check('02-search');
          await app.type('qqqq');
          await check('03-nothing-found');
          await app.systemBack();

          await app.tapText(texts.scanPackage);
          // All of it before anything can be sent, however large the text is.
          for (final it in [texts.scanPackage, texts.whatScanSends]) {
            expect(tester.getRect(find.text(it)).bottom, lessThan(640));
          }
          await check('04-scan');
          await app.tapText(texts.typeNumberInstead);
          await check('05-type');
          tester.view.viewInsets = const FakeViewPadding(bottom: 280);
          await tester.showKeyboard(find.byType(EditableText));
          await tester.pumpAndSettle();
          final field = tester.getRect(find.byType(EditableText));
          expect(field.bottom, lessThanOrEqualTo(640 - 280));
          expect(tester.takeException(), isNull);
          tester.view.viewInsets = FakeViewPadding.zero;
          for (final wrong in ['', '29 l', '29000', '2900000000017']) {
            await app.type(wrong);
            await app.tapText(texts.lookItUp);
            expect(
              tester.widget<AppField>(find.byType(AppField)).error,
              isNotNull,
            );
            await check('06-type-wrong $wrong');
          }
          await app.systemBack();
          await app.systemBack();

          for (final it in CameraProblem.values) {
            app.problem = it;
            await app.tapText(texts.scanPackage);
            if (it == CameraProblem.denied) {
              await app.tapText(texts.openPhoneSettings);
            }
            await check('07-camera ${it.name}');
            await app.systemBack();
          }
          app.problem = null;

          for (final (page, answer) in [
            ('missing', const ProductMissing()),
            ('without values', const ProductWithoutValues()),
            for (final it in LookupProblem.values) (it.name, LookupFailed(it)),
          ]) {
            app.list.answers[oatBarcode] = answer;
            await app.tapText(texts.scanPackage);
            await app.scan(oatBarcode);
            await check('08-$page');
            await app.systemBack();
          }

          app.knows(
            found(
              name: 'Oat biscuits with pumpkin seeds and dark chocolate',
              sets: [
                inputSet(
                  nutrients({...oatValues, 'proteins': 38}),
                  per: '100ml',
                ),
              ],
            ),
          );
          final slowly = Completer<void>();
          app.list.slowly = slowly.future;
          await app.tapText(texts.scanPackage);
          await app.scan(oatBarcode);
          await check('09-waiting');
          slowly.complete();
          await app.finish();
          expect(find.text(texts.valuesLookOdd), findsOneWidget);
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.yesThatsRight);
          await check('10-check-not-saved');
          app.store.problem = null;
          await app.tapText(texts.correctIt);
          await check('11-correct');
          await app.systemBack();
          await app.tapText(texts.yesThatsRight);
          await check('12-amount');
          await app.tapLabel(texts.whereFrom);
          await check('13-info');
          await app.systemBack();
          await app.systemBack();
          await app.tapLabel(texts.searchLabel);
          await app.type('oat');
          await check('14-search-scanned');
          await app.systemBack();
          await app.tapTab(texts.tabMore);
          await app.tapText(texts.myFoods);
          await check('15-my-foods');
          await app.systemBack();

          await app.tapText(texts.saveOrGetData);
          expect(find.text(texts.scannedPackages), findsOneWidget);
          await check('16-only-scanned');
          await app.systemBack();

          await app.tapText(texts.myFoods);
          await app.tapText(
            'Oat biscuits with pumpkin seeds and dark chocolate',
          );
          await check('17-product');
          await app.tapText(texts.correctIt);
          await check('18-correct-later');
          await app.tapText(texts.save);
          await app.tapText(
            'Oat biscuits with pumpkin seeds and dark chocolate',
          );
          await app.tapText(texts.delete);
          expect(find.text(texts.productCountsAgain), findsOneWidget);
          await check('19-delete-corrected');
        });
      }
    }
  }
}
