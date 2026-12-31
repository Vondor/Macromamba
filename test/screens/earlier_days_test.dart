// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/widgets/app_page.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'week_harness.dart';

/// Step M5.4 of docs/BUILD_PLAN.md, in the whole app and by hand.
void main() {
  setUpAll(loadFont);

  const before = 'The day before', after = 'The day after';
  Finder again() => find.bySemanticsLabel('Lasagne: again');

  Future<CookingTester> myDay(
    WidgetTester tester, {
    DateTime Function()? now,
  }) async {
    final app = await startOnThursday(tester, now: now);
    await app.tapTab('My day');
    return app;
  }

  /// What the page of the day has as its title.
  String title(WidgetTester tester) => tester
      .widget<AppPage>(
        find.descendant(
          of: find.byType(DayPage),
          matching: find.byType(AppPage),
        ),
      )
      .title!;

  Future<int> left(
    CookingTester app, [
    String pot = 'Chicken with rice',
  ]) async => (await app.tester.runAsync(
    () async => (await PotStore(
      app.store.real,
    ).readAll()).firstWhere((it) => it.name == pot).left.number.toInt(),
  ))!;

  Future<List<String>> stored(CookingTester app, String day) async =>
      (await app.tester.runAsync(
        () async => [
          for (final it in (await DayStore(app.store.real).read(day)).entries)
            '${it.time} ${it.name} ${it.amount}',
        ],
      ))!;

  testWidgets('one tap shows yesterday; "Today", the tab, the way back and a '
      'new start lead to today', (tester) async {
    final app = await myDay(tester);
    expect(title(tester), 'Today');
    expect(find.text('Thursday, 31 December'), findsOneWidget);
    expect(find.text('866'), findsOneWidget);
    for (final back in [
      () => app.tap(find.text('Today').last),
      () => app.tapTab('My day'),
      () => app.tapLabel(after),
      app.systemBack,
      () async {
        await app.tapTab('Cook');
        await app.tapTab('My day');
      },
      () async {
        await app.restart();
        await app.tapTab('My day');
      },
    ]) {
      app.taps = 0;
      await app.tapLabel(before);
      expect(app.taps, 1);
      expect(title(tester), 'Yesterday');
      expect(find.text('Wednesday, 30 December'), findsOneWidget);
      expect(find.text('1,227'), findsOneWidget);
      expect(find.text('Eaten that day'), findsOneWidget);
      expect(find.text('Cooked ahead'), findsNothing, reason: 'that is now');
      await back();
      expect(title(tester), 'Today');
      expect(find.text('866'), findsOneWidget);
    }
    // Then the way back is as it was.
    await app.systemBack();
    expect(find.text('Cook', skipOffstage: true), findsWidgets);
    expect(find.byType(DayPage), findsNothing);
  });

  testWidgets('three quick taps go back three days', (tester) async {
    await myDay(tester);
    final place = tester.getCenter(find.bySemanticsLabel(before));
    for (var i = 0; i < 3; i++) {
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 120));
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pumpAndSettle();
    expect(title(tester), 'Monday');
    // The arrows stay under the finger all the time.
    expect(tester.getCenter(find.bySemanticsLabel(before)), place);
  });

  testWidgets('something forgotten yesterday: three taps, with the time of '
      'last time, and only yesterday changes', (tester) async {
    final app = await myDay(tester);
    await app.tapLabel(before);
    app.taps = 0;
    await app.tapText('Add to this day');
    expect(find.text('Yesterday, 30 December'), findsOneWidget);
    await app.tap(again());
    expect(app.taps, 2);
    expect(title(tester), 'Yesterday');
    expect(find.text('1,867'), findsOneWidget);
    expect(find.text('Added: Lasagne'), findsOneWidget);
    expect(find.text('19:15, 1 portion'), findsOneWidget);
    expect(await stored(app, '2026-12-31'), hasLength(2));

    await app.tapText('Undo');
    expect(find.text('1,227'), findsOneWidget);
    expect(await stored(app, '2026-12-30'), hasLength(3));
  });

  testWidgets('everything else begins at noon and says so', (tester) async {
    final app = await myDay(tester);
    await app.tapLabel(before);
    await app.tapText('Add to this day');
    await app.tapText('Restaurant or don’t know');
    expect(find.text('Yesterday, 30 December'), findsOneWidget);
    expect(find.text('Yesterday, 12:00'), findsOneWidget);
    await app.tapText('700');
    await app.tapText('Add to this day');
    expect(await stored(app, '2026-12-30'), contains('12:00 Meal 700.0'));

    await app.tapText('Add to this day');
    await app.tapText('A single food');
    await app.choose('Onion');
    expect(find.text('Yesterday, 12:00'), findsOneWidget);
    await app.type('100');
    await app.tapText('Add to this day');
    expect(await stored(app, '2026-12-30'), contains('12:00 Onion 100.0'));
  });

  testWidgets('a day without entries says so, never 0, and can be filled', (
    tester,
  ) async {
    final app = await myDay(tester);
    for (var i = 0; i < 2; i++) {
      await app.tapLabel(before);
    }
    expect(title(tester), 'Tuesday');
    expect(find.text('29 December'), findsOneWidget);
    expect(find.text('Nothing logged'), findsOneWidget);
    expect(find.textContaining('kcal'), findsNothing);
    expect(find.text('0'), findsNothing);
    await app.tapText('Add to this day');
    await app.tap(again());
    expect(title(tester), 'Tuesday');
    expect(find.text('640'), findsOneWidget);
    expect(await stored(app, '2026-12-29'), ['19:15 Lasagne 1.0']);
  });

  testWidgets(
    'a portion from a pot comes to the day and off the pot, and back',
    (tester) async {
      final app = await myDay(tester);
      await app.tapLabel(before);
      await app.tapText('Add to this day');
      // The chili was cooked today, so nobody had it yesterday.
      expect(find.bySemanticsLabel('Chili con carne: I ate one'), findsNothing);
      await app.tapLabel('Chicken with rice: I ate one');
      expect(find.text('1,751'), findsOneWidget);
      expect(await left(app), 12);
      await app.tapText('Undo');
      expect(await left(app), 13);
      expect(find.text('1,227'), findsOneWidget);
    },
  );

  testWidgets('no pot is offered for a day before it was cooked, but its '
      'recipe', (tester) async {
    final app = await myDay(tester);
    for (var i = 0; i < 5; i++) {
      await app.tapLabel(before);
    }
    expect(title(tester), 'Saturday');
    await app.tapText('Add to this day');
    expect(find.text('Cooked ahead'), findsNothing);
    expect(find.bySemanticsLabel('Chicken with rice: again'), findsOneWidget);
  });

  testWidgets(
    'a pot counted by hand meanwhile loses nothing, and asks nothing',
    (tester) async {
      var clock = DateTime(2026, 12, 31, 13);
      final app = await startOnThursday(
        tester,
        now: () => clock,
        prepare: (db) async {
          final pot = (await PotStore(db).readAll()).first;
          await PotStore(db, now: () => clock).count(pot.id, Portions.half);
        },
      );
      clock = DateTime(2026, 12, 31, 14);
      await app.tapTab('My day');
      await app.tapLabel(before);
      await app.tapText('Add to this day');
      await app.tapLabel('Chicken with rice: I ate one');
      expect(find.text('1,751'), findsOneWidget);
      final pot = (await tester.runAsync(
        () async => (await PotStore(app.store.real).readAll()).first,
      ))!;
      expect(pot.left, Portions.half);
      // Nor is it asked for when it is removed.
      await app.tap(find.text('Chicken with rice').first);
      await app.tapText('Remove from my day');
      expect(title(tester), 'Yesterday');
      expect(find.text('1,227'), findsOneWidget);
    },
  );

  testWidgets('moved to the day before, both sums change and nothing else', (
    tester,
  ) async {
    final app = await myDay(tester);
    await app.tapLabel(before);
    await app.tapText('Potato soup');
    expect(find.text('Yesterday, 18:40'), findsNWidgets(2));
    await app.tapText('When');
    await app.tapLabel(before);
    await app.tapText('Take Tuesday, 18:40');
    await app.tapText('Save');
    expect(title(tester), 'Yesterday');
    expect(find.text('762'), findsOneWidget);
    expect(find.text('Moved: Potato soup (Tuesday)'), findsOneWidget);
    await app.tapLabel(before);
    expect(find.text('465'), findsOneWidget);
    expect(find.text('18:40, 1.5 portions'), findsOneWidget);
    expect(find.textContaining('Moved'), findsNothing);
    expect(await left(app), 13);
    expect(await stored(app, '2026-12-31'), hasLength(2));
  });

  testWidgets('added to another day than the one that is open, it says which', (
    tester,
  ) async {
    final app = await myDay(tester);
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('700');
    await app.tapText('When');
    await app.tapLabel(before);
    await app.tapText('Take yesterday, 13:00');
    await app.tapText('Add to this day');
    expect(find.text('866'), findsOneWidget);
    expect(find.text('Added: Meal (Yesterday)'), findsOneWidget);
    await app.tapText('Undo');
    expect(await stored(app, '2026-12-30'), hasLength(3));
  });

  testWidgets('an hour ago can be yesterday', (tester) async {
    final app = await myDay(tester, now: () => DateTime(2026, 12, 31, 0, 20));
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('400');
    await app.tapText('When');
    await app.tapText('1 hour ago');
    expect(find.text('Yesterday, 23:20'), findsOneWidget);
  });

  testWidgets('midnight names an open earlier day anew and leaves it open', (
    tester,
  ) async {
    var clock = DateTime(2026, 12, 31, 23, 59, 30);
    final app = await myDay(tester, now: () => clock);
    await app.tapLabel(before);
    clock = DateTime(2027, 1, 1, 0, 0, 1);
    await tester.pump(const Duration(seconds: 61));
    await app.finish();
    expect(title(tester), 'Wednesday');
    expect(find.text('30 December 2026'), findsOneWidget);
    expect(find.text('1,227'), findsOneWidget);
    await app.tap(find.text('Today').last);
    expect(find.text('Friday, 1 January'), findsOneWidget);
    expect(find.text('Nothing logged yet'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel(after)),
      isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
    );
  });

  testWidgets('a day that can’t be read is no day without entries', (
    tester,
  ) async {
    final app = await myDay(tester);
    app.store.unreadable = 'day_entry';
    await app.tapLabel(before);
    expect(find.textContaining('what you ate that day'), findsOneWidget);
    expect(find.text('Nothing logged'), findsNothing);
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.text('1,227'), findsOneWidget);
  });

  testWidgets('if it can’t be stored the page stays, for that day too', (
    tester,
  ) async {
    final app = await myDay(tester);
    await app.tapLabel(before);
    await app.tapText('Add to this day');
    app.store.problem = StoreProblem.diskFull;
    await app.tap(again());
    expect(find.textContaining('Your phone is full'), findsOneWidget);
    app.store.problem = null;
    await app.tap(again());
    expect(find.text('1,867'), findsOneWidget);
  });

  group('any date', () {
    testWidgets('of this month, with a dot where something is logged', (
      tester,
    ) async {
      final app = await myDay(tester);
      await app.tapLabel('Weeks');
      await app.tapLabel('Go to a day');
      expect(find.text('December 2026'), findsOneWidget);
      for (final day in ['Saturday, 26', 'Wednesday, 30', 'Thursday, 31']) {
        expect(
          find.bySemanticsLabel('$day December, something is logged'),
          findsOneWidget,
        );
      }
      expect(
        find.bySemanticsLabel('Tuesday, 29 December, nothing logged'),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('The month after')),
        isSemantics(isEnabled: false, hasTapAction: false),
      );
      await app.tapLabel('Saturday, 26 December, something is logged');
      expect(title(tester), 'Saturday');
      expect(find.text('640'), findsOneWidget);
      // And from there into the month of that day.
      await app.tapLabel('Weeks');
      await app.tapLabel('Go to a day');
      await app.tapLabel('The month before');
      expect(find.text('November 2026'), findsOneWidget);
      await app.tapLabel('Sunday, 1 November, nothing logged');
      expect(title(tester), 'Sunday');
      expect(find.text('1 November'), findsOneWidget);
    });

    testWidgets('no day to come can be opened if nothing is logged there', (
      tester,
    ) async {
      final app = await myDay(tester, now: () => DateTime(2026, 12, 28, 13));
      await app.tapLabel('Weeks');
      await app.tapLabel('Go to a day');
      expect(find.text('29'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('29 December')), findsNothing);
      await tester.tap(find.text('29'), warnIfMissed: false);
      await app.finish();
      expect(find.text('December 2026'), findsOneWidget);
    });

    testWidgets('if it can’t be read, no day is called empty', (tester) async {
      final app = await myDay(tester);
      app.store.unreadable = 'day_entry';
      await app.tapLabel('Weeks');
      await app.tapLabel('Go to a day');
      expect(find.textContaining('We can’t read'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('nothing logged')), findsNothing);
      expect(find.bySemanticsLabel('Tuesday, 29 December'), findsOneWidget);
      app.store.unreadable = null;
    });
  });

  testWidgets('a portion moved to before its pot was cooked says so, and can '
      'be stored', (tester) async {
    final app = await myDay(tester);
    await app.tapText('Chili con carne');
    expect(find.textContaining('cooked later'), findsNothing);
    await app.tapText('When');
    await app.tapLabel(before);
    await app.tap(find.textContaining('Take yesterday'));
    expect(
      find.text(
        'This was cooked later, on 31 December. You can save it anyway.',
      ),
      findsOneWidget,
    );
    await expectPageFits(tester, 'before it was cooked', text: 1);
    await app.tapText('Save');
    expect(find.text('Moved: Chili con carne (Yesterday)'), findsOneWidget);
    expect(await left(app, 'Chili con carne'), 3);
  });

  testWidgets('from a pot that was counted as empty a forgotten portion can '
      'still be added to a day before that', (tester) async {
    final app = await startOnThursday(
      tester,
      prepare: (db) async {
        final pots = PotStore(db, now: () => DateTime(2026, 12, 31, 12));
        final [chicken, chili] = await pots.readAll();
        await pots.count(chicken.id, Portions.none);
        await pots.count(chili.id, Portions.none);
      },
    );
    await app.tapTab('My day');
    await app.tapText('I ate something');
    expect(find.bySemanticsLabel('Chicken with rice: I ate one'), findsNothing);
    await app.systemBack();
    await app.tapLabel(before);
    await app.tapText('Add to this day');
    expect(find.textContaining('Nothing left'), findsOneWidget);
    // That one was cooked today.
    expect(find.bySemanticsLabel('Chili con carne: I ate one'), findsNothing);
    await app.tapLabel('Chicken with rice: I ate one');
    expect(find.text('Added: Chicken with rice'), findsOneWidget);
    // 1,227 and 524
    expect(find.text('1,751'), findsOneWidget);
    expect(await left(app), 0);
    await app.tapText('Undo');
    expect(find.text('1,227'), findsOneWidget);
    expect(await left(app), 0);
  });
}
