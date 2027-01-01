// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';

const _place = 'content://files/1';

/// Every page about the file, in each state that looks different.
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
          final files = PhoneFiles(tester);
          final app = CookingTester(tester);
          final texts = lookupAppTexts(Locale(language));

          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);

          Future<void> saveRecipe(String name) async {
            await app.tapText(texts.tabCook);
            await app.tapLabel(texts.searchLabel);
            await app.type('Bohneneintopf');
            await app.tap(find.byType(AppRow).first);
            await app.type('100');
            await app.enter();
            await app.tapText(texts.save);
            await app.type(name);
            await app.enter();
            await app.systemBack();
          }

          await app.start(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabMore);
          await check('01-more');
          await app.tapText(texts.saveOrGetData);
          await check('02-nothing-to-save');
          await app.systemBack();

          await app.tapText(texts.myFoods);
          await app.tapLabel(texts.addOwnFood);
          for (final (label, typed) in [
            (texts.foodName, 'Bohneneintopf'),
            (texts.caloriesField, '120'),
          ]) {
            await app.type(
              typed,
              into: find.descendant(
                of: find.byWidgetPredicate(
                  (it) => it is AppField && it.label == label,
                ),
                matching: find.byType(TextField),
              ),
            );
          }
          await app.tapText(texts.save);
          await app.systemBack();
          await saveRecipe('Chili');
          // Begun and left.
          await app.tapText(texts.tabCook);
          await app.tapLabel(texts.searchLabel);
          await app.type('Bohneneintopf');
          await app.tap(find.byType(AppRow).first);
          await app.type('100');
          await app.enter();
          await app.systemBack();

          await app.tapText(texts.tabMore);
          await app.tapText(texts.saveOrGetData);
          expect(find.text(texts.openMealNotInFile), findsOneWidget);
          await check('03-save');
          // Nobody has to scroll to learn that anyone can read the file.
          if (text == 1) {
            expect(
              tester.getBottomLeft(find.text(texts.passwordOff)).dy,
              lessThan(tester.getTopLeft(find.byType(AppButton).first).dy),
            );
          }
          files.errors['writeFile'] = PlatformException(
            code: 'full',
            details: {'isLeft': true, 'isOldLost': true},
          );
          await app.tapAndWait(
            texts.saveTheFile,
            '${texts.fileNotSavedFull} ${texts.oldFileLost} '
            '${texts.fileNotWhole}',
          );
          await check('04-not-saved');
          files.errors['pickNewFile'] = PlatformException(code: 'noWindow');
          await app.tapAndWait(texts.saveTheFile, texts.noFileWindow);
          await check('05-no-window');
          files.errors.clear();
          await app.tapAndWait(texts.saveTheFile, texts.fileSaved);
          await check('06-saved');
          await app.tapText(texts.ok);
          final file = files.files[_place]!;

          // With a password.
          Finder field(String label) => find.descendant(
            of: find.byWidgetPredicate(
              (it) => it is AppField && it.label == label,
            ),
            matching: find.byType(TextField),
          );
          await app.tapText(texts.saveOrGetData);
          await app.tapText(texts.password);
          await check('06a-password');
          await app.tapText(texts.setPassword);
          await check('06b-password-missing');
          await app.type('Kresse', into: field(texts.password));
          await app.tapText(texts.setPassword);
          await check('06c-passwords-differ');
          await app.type('Kresse', into: field(texts.passwordAgain));
          await app.tapText(texts.setPassword);
          expect(find.text(texts.passwordOn), findsOneWidget);
          await check('06d-password-on');
          await app.tapAndWait(texts.saveTheFile, texts.fileSaved);
          await check('06e-saved-with-password');
          final locked = files.files[_place]!;
          files.leftOver = {'place': _place, 'isNew': true, 'isLocked': true};
          await app.restart(size: smallScreen, text: text, language: language);
          await app.waitFor(find.text(texts.passwordAskedAgain));
          await check('06f-password-asked-again');
          await app.systemBack();
          expect(find.text(texts.passwordGone), findsOneWidget);
          await check('06g-password-gone');
          files.files[_place] = file;

          // Now another phone.
          await tester.pumpWidget(const SizedBox());
          final other = CookingTester(tester);
          await other.start(size: smallScreen, text: text, language: language);
          await other.tapText(texts.tabMore);
          await other.tapText(texts.saveOrGetData);
          await other.tapAndWait(texts.getFromFile, texts.addQuestion);
          await check('07-question');
          other.store.problem = StoreProblem.diskFull;
          await other.tapText(texts.addIt);
          await check('08-not-added');
          other.store.problem = null;
          await other.tapText(texts.addIt);
          expect(find.text(texts.done), findsOneWidget);
          await check('09-added');
          await other.systemBack();
          await other.tapAndWait(texts.getFromFile, texts.addQuestion);
          await other.tapText(texts.addIt);
          expect(find.text(texts.nothingNew), findsOneWidget);
          await check('10-nothing-new');
          await other.systemBack();

          files.files[_place] = locked;
          await other.tapAndWait(texts.getFromFile, texts.fileHasPassword);
          await check('10a-asks-password');
          await other.type('Salbei');
          await other.tapAndWait(texts.openIt, texts.wrongPassword);
          await check('10b-wrong-password');
          await other.systemBack();

          files.files[_place] = Uint8List(3);
          await other.tapAndWait(texts.getFromFile, texts.badFileTitle);
          await check('11-damaged');
          await other.tapText(texts.ok);
          files.files[_place] = Uint8List.fromList(
            String.fromCharCodes(file)
                .replaceFirst('"version":1', '"version":99')
                .codeUnits,
          );
          await other.tapAndWait(texts.getFromFile, texts.newerFileTitle);
          await check('12-newer');
          await other.tapText(texts.ok);
          files.errors['readFile'] = PlatformException(code: 'failed');
          await other.tapAndWait(texts.getFromFile, texts.fileNotOpened);
          await check('13-not-opened');

          // And one with an open meal only.
          await tester.pumpWidget(const SizedBox());
          final third = CookingTester(tester);
          await third.start(size: smallScreen, text: text, language: language);
          await third.tapLabel(texts.searchLabel);
          await third.type(
            {'de': 'Zwiebel', 'en': 'Onion', 'pl': 'Cebula'}[language]!,
          );
          await third.tap(find.byType(AppRow).first);
          await third.type('100');
          await third.enter();
          await third.systemBack();
          await third.tapText(texts.tabMore);
          await third.tapText(texts.saveOrGetData);
          expect(find.text(texts.openMealFirst), findsOneWidget);
          await check('14-only-a-meal');

          // One with recipes, foods and weights, one with other weights only.
          final onion = {
            'de': 'Zwiebel',
            'en': 'Onion',
            'pl': 'Cebula',
          }[language]!;
          Future<CookingTester> withWeight(String grams) async {
            await tester.pumpWidget(const SizedBox());
            final app = CookingTester(tester);
            await app.start(
              openFoods: kitchenFoods,
              size: smallScreen,
              text: text,
              language: language,
            );
            await app.tapLabel(texts.searchLabel);
            await app.type(onion);
            await app.tap(find.byType(AppRow).first);
            await app.tapLabel(texts.whereFrom);
            await app.tapText(
              texts.counted(KitchenCount.one, KitchenUnit.piece),
            );
            await app.type(grams, into: find.byType(TextField).first);
            await app.tapText(texts.save);
            await app.systemBack();
            await app.systemBack();
            await app.systemBack();
            await app.tapText(texts.tabMore);
            await app.tapText(texts.saveOrGetData);
            return app;
          }

          files.errors.clear();
          files.files[_place] = file;
          final fourth = await withWeight('100');
          await check('15-only-weights');
          await fourth.tapAndWait(texts.getFromFile, texts.addQuestion);
          await fourth.tapText(texts.addIt);
          await fourth.systemBack();
          await check('16-with-weights');
          await fourth.tapAndWait(texts.saveTheFile, texts.fileSaved);
          await check('17-saved-with-weights');
          final fifth = await withWeight('90');
          await fifth.tapAndWait(texts.getFromFile, texts.addQuestion);
          await check('18-question-with-weights');
          await fifth.tapText(texts.addIt);
          expect(find.text(texts.keptWeights), findsOneWidget);
          await check('19-kept-weights');
          await fifth.systemBack();
          await fifth.tapAndWait(texts.getFromFile, texts.addQuestion);
          await fifth.tapText(texts.addIt);
          expect(find.text(texts.nothingAdded), findsOneWidget);
          await check('20-nothing-added');
        });
      }
    }
  }
}
