// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/folder_choice_pages.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'folder_harness.dart';

const _long =
    'Donauwelleneintöpfe und Kartoffelpuffer für das ganze '
    'Wochenende mit allen Verwandten aus Wuppertal';

/// Every page for folders, in each state that looks different.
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
          final app = CookingTester(tester);
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          Finder button() => find.byType(AppButton).last;
          final list = find.byType(Scrollable).first;
          Future<void> toTop() async {
            await tester.drag(list, const Offset(0, 9000));
            await tester.pumpAndSettle();
          }

          // A long list builds only what is in sight.
          Future<void> tapRow(String title) async {
            await toTop();
            await tester.scrollUntilVisible(
              find.text(title),
              100,
              scrollable: list,
            );
            await app.tapText(title);
          }

          await app.start(size: smallScreen, text: text, language: language);
          await app.fillFolders({
            _long: {'Cheesecake': 380, 'Donauwelle': 290},
            'B': {'Chili con carne': 628},
            null: {_long.substring(12): 640, 'Pancakes': 420},
          });
          await app.restart(size: smallScreen, text: text, language: language);
          await app.tapText(texts.tabRecipes);
          await check('01-folders');
          await app.type('e');
          await check('02-search');
          await app.type('');
          await app.tapLabel(texts.moreForRecipes);
          await check('03-behind-the-dots');
          await app.tapText(texts.putInFolders);
          await check('04-pick');
          await app.tap(button());
          await check('05-none-ticked');
          await tapRow('Pancakes');
          await tapRow('Donauwelle');
          await toTop();
          await app.type('chili');
          await check('06-picked');
          await tapRow('Chili con carne');
          await app.systemBack();
          await check('06b-leave');
          await app.tapText(texts.goOnPicking);
          await tapRow('Chili con carne');
          await app.tap(button());
          expect(find.byType(WhichFolderPage), findsOneWidget);
          await check('07-which-folder');
          app.store.problem = StoreProblem.diskFull;
          await tapRow('B');
          await check('08-not-moved');
          app.store.problem = null;
          await tapRow(texts.newFolder);
          await check('09-new-folder');
          await app.tapText(texts.save);
          await check('10-no-name');
          await app.type(_long);
          await check('11-is-there');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.save);
          await check('12-not-made');
          app.store.problem = null;
          await app.tapText(texts.save);
          await check('13-moved');
          await tester.pump(const Duration(seconds: 9));
          await tester.pumpAndSettle();

          await tapRow(_long);
          await check('14-folder');
          await tapRow('Cheesecake');
          await app.tapLabel(texts.moreForRecipe);
          await check('15-recipe-menu');
          await app.tapText(texts.putInFolder);
          await check('16-now-here');
          await app.systemBack();
          await app.systemBack();
          await app.systemBack();
          await toTop();
          await app.tapLabel(texts.moreForFolder);
          await check('17-folder-menu');
          await app.tapText(texts.rename);
          await app.type('b');
          await app.tapText(texts.save);
          await check('18-name-taken');
          await app.systemBack();
          await app.tapText(texts.putMoreIn);
          await check('19-put-more-in');
          await toTop();
          await app.type('cheese');
          await check('19b-already-in-it');
          await app.systemBack();
          await app.tapText(texts.deleteTheFolder);
          await check('20-delete');
          app.store.problem = StoreProblem.other;
          await app.tapText(texts.deleteTheFolder);
          expect(find.text(texts.notSaved), findsOneWidget);
          await check('21-not-deleted');
          app.store.problem = null;
          await app.systemBack();
          await app.systemBack();

          await toTop();
          await app.tapLabel(texts.newRecipe);
          await app.type(switch (language) {
            'de' => 'Zwiebel',
            'pl' => 'Cebula',
            _ => 'Onion',
          });
          await app.tap(find.byType(AppRow).first);
          await app.type('100');
          await app.tap(button());
          await app.tapText(texts.save);
          expect(find.textContaining('Donauwelleneintöpfe'), findsWidgets);
          await check('22-save');
          await app.systemBack();
          await app.systemBack();

          await app.tapText(texts.tabRecipes);
          await tapRow(_long);
          await toTop();
          await app.tapLabel(texts.moreForFolder);
          await app.tapText(texts.deleteTheFolder);
          await app.tapText(texts.deleteTheFolder);
          await check('23-deleted');
          await tapRow('B');
          await check('24-empty');
          await app.systemBack();
          await tester.pump(const Duration(seconds: 9));
          await tester.pumpAndSettle();
          await app.tapText(texts.tabMore);
          await app.tapText(texts.bin);
          await check('25-bin');
          await app.tap(find.byType(AppRow).first);
          await check('26-back');
          await app.systemBack();
          await app.tapText(texts.saveOrGetData);
          await check('27-file');
        });
      }
    }
  }
}
