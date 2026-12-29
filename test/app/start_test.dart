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
        openFoods: noFoods,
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

  const unchanged = 'Nothing on your phone was changed.';

  for (final (problem, title, explanation, isUnchanged) in [
    (
      StoreProblem.newerApp,
      'Your data needs a newer Macromamba',
      'Update the app, then open it again',
      true,
    ),
    // It can be full just after the file was created or updated.
    (
      StoreProblem.diskFull,
      'Your phone is full',
      'Delete something you don’t need',
      false,
    ),
    (
      StoreProblem.damaged,
      'We can’t read your data',
      'everything you saved in the app is damaged',
      true,
    ),
    // Nobody knows what happened to the file.
    (
      StoreProblem.lost,
      'Your data is gone',
      'the file isn’t there any more',
      false,
    ),
    (
      StoreProblem.copyFailed,
      'We couldn’t get your data ready',
      'first makes a copy of your data. That didn’t work',
      true,
    ),
    (
      StoreProblem.migrationFailed,
      'We couldn’t update your data',
      'stores data in another way, and switching didn’t work',
      true,
    ),
    (
      StoreProblem.other,
      'We can’t open your data',
      'restart your phone, then open the app again',
      false,
    ),
  ]) {
    testWidgets('${problem.name} is explained, and trying again works', (
      tester,
    ) async {
      final wishes = await start(tester, [
        StoreException(problem),
        FakeStore(),
      ]);
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining(explanation), findsOneWidget);
      expect(find.text(unchanged), isUnchanged ? findsOneWidget : findsNothing);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('What are you cooking?'), findsOneWidget);
      expect(wishes, [WhenLost.report, WhenLost.report]);
    });
  }

  const noCopy = StoreException(StoreProblem.copyFailed);
  for (final button in ['Get the copy back', 'Start without data']) {
    testWidgets('after "$button" it no longer says that nothing was changed', (
      tester,
    ) async {
      await start(tester, [damaged, noCopy, noCopy]);
      expect(find.text(unchanged), findsOneWidget);
      await tester.tap(find.text(button));
      await tester.pumpAndSettle();
      if (button == 'Start without data') {
        await tester.tap(find.text(button));
        await tester.pumpAndSettle();
      }
      expect(find.text('We couldn’t get your data ready'), findsOneWidget);
      expect(find.text(unchanged), findsNothing);
      // Trying again does not make it true.
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text(unchanged), findsNothing);
    });
  }

  testWidgets('a store that opens, but cannot be read, may have changed', (
    tester,
  ) async {
    await start(tester, [FakeStore()..readProblem = StoreProblem.damaged]);
    expect(find.text('We can’t read your data'), findsOneWidget);
    expect(find.text(unchanged), findsNothing);
  });

  for (final next in [StoreProblem.diskFull, StoreProblem.damaged]) {
    testWidgets('starting without data fails at once: ${next.name} shows', (
      tester,
    ) async {
      // The answer is there before the next frame.
      final wishes = await start(tester, [lost, StoreException(next)]);
      await tester.tap(find.text('Start without data'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start without data'));
      await tester.pumpAndSettle();
      expect(wishes, [WhenLost.report, WhenLost.startEmpty]);
      expect(find.text('Start without your data?'), findsNothing);
      expect(
        find.text(
          next == StoreProblem.diskFull
              ? 'Your phone is full'
              : 'We can’t read your data',
        ),
        findsOneWidget,
      );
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
    // What it costs has to stand there before the answer.
    expect(find.textContaining('The app will be empty'), findsOneWidget);
    expect(find.textContaining('you can’t open it'), findsOneWidget);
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
        openFoods: noFoods,
        openStore: ({WhenLost whenLost = WhenLost.report}) => opening.future,
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.byType(RichText), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('One moment …'), findsOneWidget);
    opening.complete(FakeStore());
    await tester.pumpAndSettle();
    expect(find.text('What are you cooking?'), findsOneWidget);
  });

  for (final language in ['de', 'en', 'pl']) {
    for (final text in [1.0, 2.0]) {
      testWidgets('all problems, text ${(text * 100).round()} %, $language, '
          '320 x 640', (tester) async {
        // Touch areas on a very high screen, where no button is half scrolled
        // out of view.
        Future<void> check() async {
          expectNothingCutOff(tester);
          setScreen(tester, size: const Size(320, 3000), text: text);
          await tester.pumpAndSettle();
          expectTouchAreasAndNames(tester);
          setScreen(tester, size: smallScreen, text: text);
          await tester.pumpAndSettle();
        }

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
            await check();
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
        await check();
      });
    }
  }
}
