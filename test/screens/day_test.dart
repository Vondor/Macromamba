// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/screens/meal_pages.dart';
import 'package:macromamba/screens/pot_page.dart';
import 'package:macromamba/screens/pots_page.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'pots_harness.dart';

const _nothing = 'Nothing logged yet';
const _calculateOnly =
    'Only want to calculate a meal? Then you never need this page.';

/// The tab My day in the whole app, by hand.
void main() {
  setUpAll(loadFont);

  /// Cooks [foods] and leaves the pot of the new recipe, on the tab Recipes.
  Future<void> cookAhead(
    CookingTester app,
    String name,
    Map<String, num> foods, {
    required int portions,
  }) async {
    await app.tapTab('Cook');
    await app.cook(foods);
    if (portions > 1) await app.setPortions(portions);
    await app.tapText('Save');
    await app.type(name);
    await app.tapText('Save');
    await app.tapText('I cooked it');
    await app.tapText('Count what’s left');
    await app.systemBack();
  }

  Future<CookingTester> start(WidgetTester tester) async {
    final app = CookingTester(tester);
    await app.start(
      openFoods: (language) => exampleFoods(
        language,
        more: {
          'Chicken': example.chicken,
          'Broccoli': example.broccoli,
          'Skyr': example.skyr,
          'Banana': example.banana,
        },
      ),
    );
    return app;
  }

  /// With the chicken with rice cooked, 14 portions, and the day open.
  Future<CookingTester> withPot(WidgetTester tester) async {
    final app = await startWithPrep(tester, days: 7, mealsPerDay: 2);
    await app.tapTab('Recipes');
    await app.tapText('Chicken with rice');
    await app.tapText('I cooked it');
    await app.tapText('Count what’s left');
    await app.systemBack();
    await app.tapTab('My day');
    return app;
  }

  Finder eat(String pot) => find.bySemanticsLabel('$pot: I ate one');

  Future<int> entries(CookingTester app) async => (await app.tester.runAsync(
    () => app.store.real.select(
      'SELECT 1 FROM day_entry WHERE deleted_at IS NULL',
    ),
  ))!.length;

  testWidgets('skyr, chicken with rice and chili: 1,390 kcal, 104 g protein, '
      '31 g fat, 166 g carbs, whatever changes later', (tester) async {
    final app = await start(tester);
    await cookAhead(app, 'Skyr with banana', {
      'Skyr': 200,
      'Banana': 120,
    }, portions: 1);
    await cookAhead(app, 'Chicken with rice', {
      'Chicken': 2000,
      'Rice, dry': 1200,
      'Broccoli': 1500,
      'Oil': 60,
    }, portions: 14);
    await cookAhead(app, 'Chili', chili, portions: 4);

    await app.tapTab('My day');
    expect(find.text(_nothing), findsOneWidget);
    for (final pot in ['Skyr with banana', 'Chicken with rice', 'Chili']) {
      final isInReach = eat(pot).evaluate().isNotEmpty;
      if (!isInReach) await app.tapText('Show all');
      await app.tap(eat(pot));
      if (!isInReach) await app.systemBack();
    }
    void expectWholeDay() {
      expect(find.text('1,390'), findsOneWidget);
      expect(find.bySemanticsLabel('Eaten so far 1,390 kcal'), findsOneWidget);
      for (final amount in ['166 g', '31 g', '104 g']) {
        expect(find.text(amount), findsOneWidget);
      }
      for (final amount in ['238 kcal', '524 kcal', '628 kcal']) {
        expect(find.text(amount), findsOneWidget);
      }
    }

    expectWholeDay();
    expect(find.text('13 left\n524 kcal per portion'), findsOneWidget);
    expect(
      find.textContaining(RegExp(r'^\d\d:\d\d, 1 portion, cooked ahead$')),
      findsNWidgets(3),
    );

    // Less beef from now on.
    await app.tapTab('Recipes');
    await app.tapText('Chili');
    await app.tapText('Change');
    await app.tapText('Minced beef');
    await app.type('400');
    await app.tapText('Save');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    expectWholeDay();

    // The recipe and the pot are gone.
    await app.tapText('Show all');
    await app.tapLabel('Chicken with rice: other');
    await app.tapText('Delete this pot');
    await app.tapText('Delete');
    await app.systemBack();
    expect(eat('Chicken with rice'), findsNothing);
    expectWholeDay();
    await app.restart(openFoods: exampleFoods);
    await app.tapTab('My day');
    expectWholeDay();
  });

  testWidgets('nobody who only calculates is asked to log anything', (
    tester,
  ) async {
    final app = await start(tester);
    void expectNoWord() {
      expect(find.textContaining('log'), findsNothing);
      expect(find.textContaining('ate'), findsNothing);
      expect(find.textContaining('eaten'), findsNothing);
    }

    expectNoWord();
    await app.cook({'Onion': 160});
    expectNoWord();
    await app.tapText('Save');
    expectNoWord();
    await app.type('Onions');
    await app.tapText('Save');
    expectNoWord();
    await app.systemBack();
    expectNoWord();
    await app.tapTab('Cook');
    expectNoWord();
    expect(await entries(app), 0);
  });

  testWidgets('without a pot the empty day says how something gets there', (
    tester,
  ) async {
    final app = await startWithPrep(tester);
    await app.tapTab('My day');
    expect(find.text(_nothing), findsOneWidget);
    expect(find.text(_calculateOnly), findsOneWidget);
    expect(find.textContaining('tap “I cooked it”'), findsOneWidget);
    expect(find.text('I ate one'), findsNothing);
    expect(find.text('Cooked ahead'), findsNothing);
    expect(find.textContaining('kcal'), findsNothing);
    expect(find.textContaining('other days'), findsNothing);

    await app.tapTab('Recipes');
    await app.tapText('Chicken with rice');
    await app.tapText('I cooked it');
    await app.tapText('Count what’s left');
    await app.systemBack();
    await app.tapTab('My day');
    expect(find.textContaining('Tap “I ate one” above'), findsOneWidget);
    expect(find.text('I ate one'), findsOneWidget);
    expect(find.text('21 portions left'), findsOneWidget);
  });

  testWidgets('a portion can be taken back, on the day and on the pot’s page', (
    tester,
  ) async {
    final app = await withPot(tester);
    await app.tapText('I ate one');
    expect(find.text('524'), findsOneWidget);
    await app.tapText('Undo');
    expect(find.text(_nothing), findsOneWidget);
    expect(find.text('14 portions left'), findsOneWidget);
    expect(await entries(app), 0);

    // Later, when the row with "Undo" is gone.
    await app.tapText('I ate one');
    await app.tapTab('Cook');
    await app.tapTab('My day');
    expect(find.text('Undo'), findsNothing);
    await app.tapText('Show all');
    expect(find.byType(PotsPage), findsOneWidget);
    await app.tapText('Other');
    await app.tapText('I ate half a portion');
    await app.systemBack();
    expect(find.text('786'), findsOneWidget);
    expect(find.textContaining(', 0.5 portions, cooked ahead'), findsOneWidget);
    await app.tapText('Show all');
    await app.tapText('Other');
    await app.tapText('Undo the last change');
    await app.tapText('Other');
    await app.tapText('Undo the last change');
    await app.systemBack();
    expect(find.text(_nothing), findsOneWidget);
  });

  testWidgets(
    'the last portion leaves its pot and "Undo" until the day is left',
    (tester) async {
      final app = await withPot(tester);
      await app.tapText('Show all');
      await app.tapText('Other');
      await app.type('0.5');
      await app.tapText('Save: 0.5 left');
      await app.systemBack();
      // More than is there: asked once, and the way back leads to the day.
      await app.tapText('I ate one');
      expect(find.byType(MoreThanLeftPage), findsOneWidget);
      await app.tapText('Only what was left: 0.5 portions');
      expect(find.byType(DayPage), findsOneWidget);
      expect(find.text('262'), findsOneWidget);
      expect(find.text('Nothing left'), findsNWidgets(2));
      expect(find.text('I ate one'), findsNothing);
      expect(find.text('Undo'), findsOneWidget);
      await app.tapTab('More');
      await app.tapTab('My day');
      expect(find.text('262'), findsOneWidget);
      expect(find.text('Cooked ahead'), findsNothing);
    },
  );

  group('two quick taps', () {
    testWidgets('on "I ate one" take one portion', (tester) async {
      final app = await withPot(tester);
      await app.tapTwice(eat('Chicken with rice'), eat('Chicken with rice'));
      expect(await entries(app), 1);
      await app.tap(eat('Chicken with rice'));
      expect(await entries(app), 2);
    });

    testWidgets('while it is still being stored too', (tester) async {
      final app = await withPot(tester);
      final slowly = app.store.slowly = Completer<void>();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(eat('Chicken with rice'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(eat('Chicken with rice'));
      slowly.complete();
      app.store.slowly = null;
      await app.finish();
      expect(await entries(app), 1);
    });

    testWidgets('on "Undo" take one back, and take no other portion', (
      tester,
    ) async {
      final app = await withPot(tester);
      await app.tapText('I ate one');
      await app.tapText('I ate one');
      await app.tapTwice(find.text('Undo'), eat('Chicken with rice'));
      expect(await entries(app), 1);
    });
  });

  testWidgets('a pot’s button stays under the finger when others are eaten', (
    tester,
  ) async {
    final app = await withPot(tester);
    await app.tapText('I ate one');
    final place = tester.getCenter(eat('Chicken with rice'));
    for (var i = 0; i < 3; i++) {
      // Without scrolling to it, as a finger that stays where it is.
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tapAt(place);
      await app.finish();
      expect(tester.getCenter(eat('Chicken with rice')), place);
    }
    expect(await entries(app), 4);
  });

  Future<CookingTester> withFourPots(WidgetTester tester) async {
    final app = await startWithPots(tester, {
      'Soup': 3,
      'Chili': 4,
      'Rice': 5,
      'Curry': 6,
    });
    await app.tapTab('My day');
    return app;
  }

  testWidgets('of many pots the two most likely ones are in reach, and they '
      'change places only when the page is opened anew', (tester) async {
    final app = await withFourPots(tester);
    List<String> inReach() {
      final pots = [
        for (final name in ['Soup', 'Chili', 'Rice', 'Curry'])
          if (eat(name).evaluate().isNotEmpty) name,
      ];
      double top(String name) => tester.getTopLeft(eat(name)).dy;
      return pots..sort((a, b) => top(a).compareTo(top(b)));
    }

    // Never eaten from: the oldest first.
    expect(inReach(), ['Soup', 'Chili']);
    expect(find.text('18 portions left'), findsOneWidget);
    await app.tap(eat('Chili'));
    expect(inReach(), ['Soup', 'Chili']);
    await app.tapTab('Cook');
    await app.tapTab('My day');
    expect(inReach(), ['Chili', 'Soup']);

    await app.tapText('Show all');
    expect(find.byType(PotsPage), findsOneWidget);
    await tester.runAsync(() async {
      final pots = PotStore(app.store.real, now: () => DateTime(2099));
      final curry = (await pots.readAll()).last;
      await pots.take(curry.id, PotChangeKind.eaten, Portions.one);
    });
    await app.tap(eat('Soup'));
    await app.systemBack();
    // Eaten from while that page was open.
    expect(inReach(), ['Curry', 'Soup']);
    expect(find.text('15 portions left'), findsOneWidget);
  });

  testWidgets('what was eaten on the page Cooked ahead leaves no "Undo" and no '
      'empty pot on the day', (tester) async {
    final app = await startWithPots(tester, {'Soup': 1, 'Chili': 4});
    await app.tapTab('My day');
    await app.tapText('Show all');
    await app.tap(eat('Soup'));
    await app.tap(eat('Chili'));
    expect(find.text('Undo'), findsNWidgets(2));
    await app.systemBack();
    expect(find.text('Undo'), findsNothing);
    expect(find.text('Soup'), findsOneWidget, reason: 'only what was eaten');
    expect(find.text('Nothing left'), findsNothing);
    await app.tap(eat('Chili'));
    expect(find.text('Undo'), findsOneWidget);
  });

  testWidgets('pots that can’t be read are not taken for none', (tester) async {
    final app = await withPot(tester);
    await app.restart(prepare: (store) => store.unreadable = 'pot');
    await app.tapTab('My day');
    expect(find.text(_nothing), findsOneWidget);
    expect(find.textContaining('This page adds up'), findsNothing);
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.textContaining('Tap “I ate one” above'), findsOneWidget);
  });

  testWidgets('an entry says how much it was only if that is known', (
    tester,
  ) async {
    final app = await withPot(tester);
    for (var i = 0; i < 4; i++) {
      await app.tapText('I ate one');
    }
    await tester.runAsync(
      () => app.store.real.write((change) async {
        final rows = await change.select('SELECT id FROM day_entry');
        for (final (i, values) in const [
          {'time': '01:01', 'amount': null},
          {'time': '02:02', 'amount': 400, 'unit': 'g'},
          {'time': '03:03', 'kind': 'number', 'amount': null},
          {'time': '04:04', 'kind': 'recipe', 'amount': 2},
        ].indexed) {
          await change.update(
            SyncedTable.dayEntry,
            rows[i]['id']! as String,
            values,
          );
        }
      }),
    );
    await app.restart();
    await app.tapTab('My day');
    for (final time in ['01:01', '02:02', '03:03', '04:04']) {
      expect(find.text(time), findsOneWidget);
    }
    expect(find.text('unknown'), findsOneWidget);
    expect(find.textContaining('portions,'), findsNothing);
  });

  testWidgets('that something was not stored is over with the page', (
    tester,
  ) async {
    final app = await withPot(tester);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('I ate one');
    expect(find.textContaining('Your phone is full'), findsOneWidget);
    await app.tapTab('More');
    await app.tapTab('My day');
    expect(find.textContaining('Your phone is full'), findsNothing);
  });

  testWidgets('if it can’t be stored the day stays, and says so', (
    tester,
  ) async {
    final app = await withPot(tester);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('I ate one');
    expect(find.textContaining('Your phone is full'), findsOneWidget);
    expect(find.text(_nothing), findsOneWidget);
    expect(find.text('14 portions left'), findsOneWidget);
    app.store.problem = null;
    await app.tapText('I ate one');
    expect(find.textContaining('Your phone is full'), findsNothing);
    expect(find.text('524'), findsOneWidget);
  });

  testWidgets('a day that can’t be read is no empty day', (tester) async {
    final app = await withPot(tester);
    await app.tapText('I ate one');
    app.store.unreadable = 'day_entry';
    await app.tapText('I ate one');
    void expectUnread() {
      expect(
        find.textContaining('We can’t read what you ate today'),
        findsOneWidget,
      );
      expect(find.text(_nothing), findsNothing);
      expect(find.text('Eaten today'), findsNothing);
      // The old sum would be wrong.
      expect(find.text('524'), findsNothing);
    }

    expectUnread();
    // It was stored, and the pot says so.
    expect(find.text('12 portions left'), findsOneWidget);
    await app.tapText('Try again');
    expectUnread();
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.text('1,049'), findsOneWidget);

    await app.restart(prepare: (store) => store.unreadable = 'day_entry');
    await app.tapTab('My day');
    expectUnread();
  });

  testWidgets('pots that can’t be read hide no day', (tester) async {
    final app = await withPot(tester);
    await app.tapText('I ate one');
    await app.restart(prepare: (store) => store.unreadable = 'pot');
    await app.tapTab('My day');
    expect(find.text('524'), findsOneWidget);
    expect(
      find.textContaining('We can’t read what you cooked ahead'),
      findsOneWidget,
    );
    expect(find.text('I ate one'), findsNothing);
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.text('13 portions left'), findsOneWidget);
  });

  testWidgets('without calories in one of them the day has "at least"', (
    tester,
  ) async {
    final app = await start(tester);
    await cookAhead(app, 'Jam', {'Mystery jam': 100}, portions: 1);
    await cookAhead(app, 'Onions', {'Onion': 100}, portions: 1);
    await app.tapTab('My day');
    expect(find.text('1 left\nCalories unknown'), findsOneWidget);
    await app.tap(eat('Jam'));
    expect(find.bySemanticsLabel('Eaten so far unknown'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\b0\skcal')), findsNothing);
    await app.tap(eat('Onions'));
    expect(
      find.bySemanticsLabel('Eaten so far at least 30\u00a0kcal'),
      findsOneWidget,
    );
    expect(find.text('30 kcal'), findsOneWidget);
    expect(find.text('unknown'), findsOneWidget);
    expect(
      find.text(
        'Where the calories come from is unknown because a value is missing',
      ),
      findsOneWidget,
    );
  });

  group('midnight', () {
    late DateTime clock;

    /// Only the page of the day, with a clock that is set by hand.
    Future<CookingTester> dayAt(
      WidgetTester tester,
      DateTime at, {
      Future<CookingTester> Function(WidgetTester tester)? start,
    }) async {
      clock = at;
      final app = await (start ?? withPot)(tester);
      final pages = MealPages(
        store: app.store,
        openFoods: noFoods,
        now: () => clock,
      );
      addTearDown(pages.dispose);
      await tester.pumpWidget(inApp(DayPage(pages: pages)));
      await app.finish();
      return app;
    }

    testWidgets('begins a new day on the open page', (tester) async {
      final app = await dayAt(tester, DateTime(2027, 3, 3, 23, 59, 30));
      await app.tapText('I ate one');
      expect(find.textContaining('23:59, 1 portion'), findsOneWidget);
      // One tap takes half a second of the test's clock at least.
      clock = DateTime(2027, 3, 4, 0, 0, 1);
      await tester.pump(const Duration(seconds: 61));
      await app.finish();
      expect(find.text(_nothing), findsOneWidget);
      expect(
        find.text('What you ate on other days stays saved.'),
        findsOneWidget,
      );
      await app.tapText('I ate one');
      expect(find.textContaining('00:00, 1 portion'), findsOneWidget);
      expect(find.text('524'), findsOneWidget);
    });

    testWidgets('takes "Undo" and the emptied pots of yesterday with it', (
      tester,
    ) async {
      final app = await dayAt(
        tester,
        DateTime(2027, 3, 3, 23, 59, 30),
        start: (tester) =>
            startWithPots(tester, {'Soup': 1, 'Chili': 4, 'Rice': 5}),
      );
      await app.tap(eat('Soup'));
      await app.tap(eat('Chili'));
      expect(find.text('Undo'), findsNWidgets(2));
      expect(eat('Rice'), findsNothing);
      clock = DateTime(2027, 3, 4, 0, 0, 1);
      await tester.pump(const Duration(seconds: 61));
      await app.finish();
      expect(find.text('Undo'), findsNothing);
      expect(find.text('Soup'), findsNothing);
      expect(eat('Chili'), findsOneWidget);
      expect(eat('Rice'), findsOneWidget);
      expect(await entries(app), 2);
    });

    testWidgets('at the second it comes, and once more the night after', (
      tester,
    ) async {
      final app = await dayAt(tester, DateTime(2027, 3, 3, 23, 59, 30));
      await tester.pump(const Duration(seconds: 29));
      final asked = app.store.reads;
      clock = DateTime(2027, 3, 4);
      await tester.pump(const Duration(seconds: 1));
      expect(app.store.reads, greaterThan(asked));
      await app.finish();
      // Nothing is read as long as it is the same day.
      final then = app.store.reads;
      clock = DateTime(2027, 3, 4, 12);
      await tester.pump(const Duration(minutes: 5));
      expect(app.store.reads, then);
      clock = DateTime(2027, 3, 5);
      await tester.pump(const Duration(minutes: 1));
      expect(app.store.reads, greaterThan(then));
      await app.finish();
    });

    testWidgets('is noticed when the app comes back', (tester) async {
      final app = await dayAt(tester, DateTime(2027, 3, 3, 20));
      await app.tapText('I ate one');
      expect(find.text('524'), findsOneWidget);
      void become(AppLifecycleState state) =>
          tester.binding.handleAppLifecycleStateChanged(state);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        become(state);
      }
      clock = DateTime(2027, 3, 4, 7);
      for (final state in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        become(state);
      }
      await app.finish();
      expect(find.text(_nothing), findsOneWidget);
    });
  });
}
