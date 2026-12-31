// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_page.dart';

import '../widgets/harness.dart';
import 'pots_harness.dart';

/// Whatever is done with one pot, the buttons of the others stay where they are
/// on the screen. Otherwise the next tap would take from another pot.
void main() {
  setUpAll(loadFont);

  const names = ['Soup', 'Chili', 'Hähnchenbrustfiletgeschnetzeltes', 'Curry'];

  for (final isDay in [true, false]) {
    for (final (size, text) in [
      (pictureScreen, 1.0),
      (smallScreen, 1.0),
      (smallScreen, 2.0),
    ]) {
      for (final language in ['de', 'en', 'pl']) {
        final name =
            '${isDay ? 'My day' : 'Cooked ahead'}, $language, '
            '${size.width.round()} at ${(text * 100).round()} %';
        testWidgets(name, (tester) async {
          final app = await startWithPots(
            tester,
            {names[0]: 1, names[1]: 11, names[2]: 5, names[3]: 2},
            size: size,
            text: text,
            language: language,
          );
          final texts = lookupAppTexts(Locale(language));
          await app.tapTab(texts.tabDay);
          if (!isDay) await app.tapText(texts.showAllPots);

          Finder eat(String pot) => find.bySemanticsLabel(texts.ateOneOf(pot));
          Map<String, Offset> places() => {
            for (final pot in names)
              if (eat(pot).evaluate().isNotEmpty)
                pot: tester.getTopLeft(eat(pot)),
          };

          var compared = 0;

          /// Without scrolling between looking and tapping, as a finger does.
          Future<void> tapStill(String pot, Finder what) async {
            await tester.pump(const Duration(milliseconds: 500));
            await tester.ensureVisible(what);
            await tester.pumpAndSettle();
            final before = places()..remove(pot);
            await tester.tap(what);
            await app.finish();
            final after = places();
            for (final MapEntry(key: other, value: place) in before.entries) {
              // With a note at the bottom fewer rows are built.
              if (after[other] == null && app.store.problem != null) continue;
              expect(after[other], place, reason: '$other after $pot');
              compared++;
            }
          }

          final undo = find.ancestor(
            of: find.text(texts.takeBack),
            matching: find.byType(Tappable),
          );
          for (final pot in isDay ? names.take(2) : names) {
            app.store.problem = StoreProblem.diskFull;
            await tapStill(pot, find.bySemanticsLabel(texts.ateOneOf(pot)));
            expect(find.text(texts.notSavedFull), findsOneWidget);
            app.store.problem = null;
            await tapStill(pot, find.bySemanticsLabel(texts.ateOneOf(pot)));
            expect(find.text(texts.notSavedFull), findsNothing);
            expect(undo, findsOneWidget);
            await tapStill(pot, undo);
            expect(undo, findsNothing);
            await tapStill(pot, find.bySemanticsLabel(texts.ateOneOf(pot)));
            await tapStill(pot, undo);
          }
          // The first one is emptied for good here.
          await tester.drag(find.byType(AppPage).last, const Offset(0, 5000));
          await tester.pumpAndSettle();
          await tapStill(
            names[0],
            find.bySemanticsLabel(texts.ateOneOf(names[0])),
          );
          await tapStill(
            names[1],
            find.bySemanticsLabel(texts.ateOneOf(names[1])),
          );
          // On the long page the first one may be out of sight.
          if (isDay) expect(undo, findsNWidgets(2));
          expect(compared, greaterThan(5));
        });
      }
    }
  }
}
