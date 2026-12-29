// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/store_problem_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';

void main() {
  setUpAll(loadFont);

  /// Opens with [answers], one after the other: a store, or what is thrown.
  /// Returns with which wish the store was asked for.
  Future<List<WhenLost>> start(
    WidgetTester tester,
    List<Object> answers,
  ) async {
    final wishes = <WhenLost>[];
    await tester.pumpWidget(
      MacromambaApp(
        openStore: ({WhenLost whenLost = WhenLost.report}) async {
          wishes.add(whenLost);
          final answer = answers[wishes.length - 1];
          return answer is AppDatabase ? answer : throw answer;
        },
      ),
    );
    await tester.pumpAndSettle();
    return wishes;
  }

  const newer = StoreException(StoreProblem.newerApp);
  const damaged = StoreException(StoreProblem.damaged);
  const lost = StoreException(StoreProblem.lost);

  for (final (problem, title) in [
    (StoreProblem.newerApp, 'Your data needs a newer Macromamba'),
    (StoreProblem.diskFull, 'Your phone is full'),
    (StoreProblem.damaged, 'We can’t read your data'),
    (StoreProblem.lost, 'Your data is gone'),
    (StoreProblem.copyFailed, 'We couldn’t get your data ready'),
    (StoreProblem.migrationFailed, 'We couldn’t update your data'),
    (StoreProblem.other, 'We can’t open your data'),
  ]) {
    testWidgets('${problem.name} is explained, and trying again works', (
      tester,
    ) async {
      final wishes = await start(tester, [
        StoreException(problem),
        FakeStore(),
      ]);
      expect(find.text(title), findsOneWidget);
      expect(find.text('Nothing on your phone was changed.'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('What are you cooking?'), findsOneWidget);
      expect(wishes, [WhenLost.report, WhenLost.report]);
    });
  }

  testWidgets('any other error gets a page too', (tester) async {
    await start(tester, [StateError('made up')]);
    expect(find.text('We can’t open your data'), findsOneWidget);
    expect(find.textContaining('made up'), findsNothing);
  });

  testWidgets('damaged: the copy comes back', (tester) async {
    final wishes = await start(tester, [damaged, FakeStore()]);
    await tester.tap(find.text('Get the copy back'));
    await tester.pumpAndSettle();
    expect(wishes.last, WhenLost.putCopyBack);
    expect(find.text('What are you cooking?'), findsOneWidget);
  });

  testWidgets('lost, and there is no copy', (tester) async {
    await start(tester, [lost, lost, newer]);
    await tester.tap(find.text('Get the copy back'));
    await tester.pumpAndSettle();
    expect(find.textContaining('We found no copy'), findsOneWidget);
    expect(find.text('Get the copy back'), findsNothing);
    // Another problem is no longer about the copy.
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.textContaining('We found no copy'), findsNothing);
  });

  testWidgets('starting without data is asked twice', (tester) async {
    final wishes = await start(tester, [damaged, FakeStore()]);
    await tester.tap(find.text('Start without data'));
    await tester.pumpAndSettle();
    expect(find.text('Start without your data?'), findsOneWidget);
    expect(wishes, [WhenLost.report]);

    // Android's way back leads to the page before.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('We can’t read your data'), findsOneWidget);

    await tester.tap(find.text('Start without data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(wishes, [WhenLost.report]);

    await tester.tap(find.text('Start without data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start without data'));
    await tester.pumpAndSettle();
    expect(wishes, [WhenLost.report, WhenLost.startEmpty]);
    expect(find.text('What are you cooking?'), findsOneWidget);
  });

  testWidgets('a slow opening says so', (tester) async {
    final opening = Completer<AppDatabase>();
    await tester.pumpWidget(
      MacromambaApp(
        openStore: ({WhenLost whenLost = WhenLost.report}) => opening.future,
      ),
    );
    await tester.pump();
    expect(find.text('One moment …'), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('One moment …'), findsOneWidget);
    opening.complete(FakeStore());
    await tester.pumpAndSettle();
    expect(find.text('What are you cooking?'), findsOneWidget);
  });

  for (final language in ['de', 'en', 'pl']) {
    for (final text in [1.0, 2.0]) {
      testWidgets('all problems, text ${(text * 100).round()} %, $language, '
          '320 x 640', (tester) async {
        setScreen(tester, size: smallScreen, text: text);
        for (final problem in StoreProblem.values) {
          for (final hasNoCopy in [false, true]) {
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              inApp(
                StoreProblemPage(
                  problem: problem,
                  hasNoCopy: hasNoCopy,
                  onOpen: (_) {},
                ),
                language: language,
              ),
            );
            await tester.pumpAndSettle();
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
          }
        }
        // The question, from the last page about lost data.
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          inApp(
            StoreProblemPage(problem: StoreProblem.lost, onOpen: (_) {}),
            language: language,
          ),
        );
        await tester.pumpAndSettle();
        final button = find.text(
          lookupAppTexts(Locale(language)).startWithoutData,
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expectNothingCutOff(tester);
        expectTouchAreasAndNames(tester);
      });
    }
  }
}
