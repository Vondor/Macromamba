// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/screens/eaten_at.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'pots_harness.dart';

/// What went wrong when somebody else tried step M5.3 by hand.
void main() {
  setUpAll(loadFont);

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
    matching: find.byType(TextField),
  );

  Future<List<String>> stored(CookingTester app) async =>
      (await app.tester.runAsync(
        () async => [
          for (final row in await app.store.real.select('''
SELECT name, amount, unit FROM day_entry WHERE deleted_at IS NULL
  ORDER BY change_no'''))
            '${row['name']} ${row['amount']} ${row['unit']}',
        ],
      ))!;

  Future<CookingTester> start(WidgetTester tester) async {
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    return app;
  }

  testWidgets('"Again" uses the corrected values of an own food at once', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.type('my bar');
    await app.tapText('Add it yourself');
    await app.type('400', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.type('50');
    await app.tapText('Add to my day');
    expect(find.text('200'), findsOneWidget);

    await app.tapTab('More');
    await app.tapText('My foods');
    await app.tapText('My bar');
    await app.type('300', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    expect(find.text('50 g, 150 kcal'), findsOneWidget);
    await app.tap(find.bySemanticsLabel('My bar: again'));
    // 200 kcal, and 50 g of what has 300 kcal per 100 g by now.
    expect(find.text('350'), findsOneWidget);
  });

  testWidgets('"Undo" of a removal can be tried again if it was not stored', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('700');
    await app.tapText('Add to my day');
    await app.tapText('Meal');
    await app.tapText('Remove from my day');
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Undo');
    expect(find.textContaining('then try again'), findsOneWidget);
    app.store.problem = null;
    expect(find.text('Undo'), findsOneWidget);
    await app.tapText('Undo');
    expect(find.text('700 kcal'), findsOneWidget);
  });

  testWidgets('a weight that can’t be right does not come to the day', (
    tester,
  ) async {
    final app = await start(tester);
    await app.cook(chili);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText('Chili');
    await app.tapText('I weighed it');
    // A 0 is missing: 1,900 g.
    await app.type('190', into: find.byType(TextField).first);
    await app.type('400', into: find.byType(TextField).last);
    expect(find.textContaining('That can’t be right'), findsOneWidget);
    expect(find.text('Add to my day'), findsNothing);
    await app.tapText('Check the numbers');
    expect(find.byType(DayPage), findsNothing);
    expect(await stored(app), isEmpty);

    await app.type('1900', into: find.byType(TextField).first);
    // More than there is.
    await app.type('2000', into: find.byType(TextField).last);
    expect(find.textContaining('more than the whole'), findsOneWidget);
    expect(find.textContaining('That can’t be right'), findsNothing);
    await app.tapText('Check the numbers');
    expect(await stored(app), isEmpty);
    await app.type('400', into: find.byType(TextField).last);
    await app.tapText('Add to my day');
    expect(await stored(app), ['Chili 400.0 g']);
  });

  testWidgets('the page about the file says that what was eaten is not in it, '
      'also without a pot', (tester) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('700');
    await app.tapText('Add to my day');
    await app.tapTab('More');
    await app.tapText('Save or get data');
    // It says "There’s nothing to save yet" and no more.
    expect(find.text('There’s nothing to save yet'), findsOneWidget);
    expect(find.textContaining('ate isn’t in the file'), findsOneWidget);
    await app.systemBack();
    await app.tapTab('Cook');
    await app.cook({'Oil': 20});
    await app.tapText('Save');
    await app.type('Stew');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('More');
    await app.tapText('Save or get data');
    expect(find.text('Save the file'), findsOneWidget);
    expect(find.textContaining('ate isn’t in the file'), findsOneWidget);
  });

  testWidgets('"Again" follows an own food into the bin and back', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.type('my bar');
    await app.tapText('Add it yourself');
    await app.type('400', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.type('50');
    await app.tapText('Add to my day');

    Future<void> openFood() async {
      await app.tapTab('More');
      await app.tapText('My foods');
      await app.tapText('My bar');
    }

    Future<void> expectAgain(String text) async {
      await app.tapTab('My day');
      await app.tapText('I ate something');
      expect(find.text(text), findsOneWidget);
      await app.systemBack();
    }

    await openFood();
    await app.type('300', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.systemBack();
    await expectAgain('50 g, 150 kcal');

    // Without the food only the copy in the entry is left.
    await openFood();
    await app.tapText('Delete');
    await app.tapText('Delete');
    await app.systemBack();
    await expectAgain('50 g, 200 kcal');

    await app.tapTab('More');
    await app.tapText('Bin');
    await app.tapText('Food “My bar”');
    await app.systemBack();
    await expectAgain('50 g, 150 kcal');
  });

  testWidgets('"Again" for a saved recipe has its calories of now', (
    tester,
  ) async {
    final app = await start(tester);
    await app.cook(chili);
    await app.setPortions(4);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText('Chili');
    await app.tapText('Add to my day');
    expect(find.text('628 kcal'), findsOneWidget);

    await app.tapTab('Recipes');
    await app.tapText('Chili');
    await app.tapText('Change');
    await app.setPortions(5);
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    expect(find.text('1 portion, 502 kcal'), findsOneWidget);
    await app.tap(find.bySemanticsLabel('Chili: again'));
    // What was logged before stays as it was.
    expect(find.text('628 kcal'), findsOneWidget);
    expect(find.text('502 kcal'), findsOneWidget);
  });

  testWidgets('a plate of a changed recipe asks for the weight of the whole', (
    tester,
  ) async {
    final app = await start(tester);
    await app.cook(chili);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText('Chili');
    await app.tapText('I weighed it');
    await app.type('1900', into: find.byType(TextField).first);
    await app.type('400', into: find.byType(TextField).last);
    await app.tapText('Add to my day');

    await app.tapTab('Recipes');
    await app.tapText('Chili');
    await app.tapText('Change');
    await app.tapText('Add a food');
    await app.pick('Dry wine', 500);
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    expect(find.text('400 g, calories unknown'), findsOneWidget);
    await app.tap(find.bySemanticsLabel('Chili: again'));
    // Nothing unknown is logged by one tap.
    expect(await stored(app), hasLength(1));
    await app.type('2400', into: find.byType(TextField).first);
    await app.tapText('Add to my day');
    expect(await stored(app), ['Chili 400.0 g', 'Chili 400.0 g']);
  });

  group('correcting a portion from a pot', () {
    Future<CookingTester> withLast(WidgetTester tester) async {
      final app = await startWithPots(tester, {'Soup': 2});
      await app.tapTab('My day');
      await app.tapText('I ate something');
      await app.tapText('I ate one');
      return app;
    }

    testWidgets('to what is left asks nothing', (tester) async {
      final app = await withLast(tester);
      await app.tapText('Soup');
      await app.tapText('2');
      await app.tapText('Save');
      expect(find.byType(DayPage), findsOneWidget);
      expect(await stored(app), ['Soup 2.0 portion']);
    });

    for (final (answer, amount) in [
      ('Count 3 portions anyway', '3.0'),
      ('Only what was left: 2 portions', '2.0'),
    ]) {
      testWidgets('to more asks: $answer', (tester) async {
        final app = await withLast(tester);
        await app.tapText('Soup');
        await app.type('3');
        await app.tapText('Save');
        expect(find.text('That’s more than what’s left'), findsOneWidget);
        expect(
          find.text('With this entry included, there were 2 portions'),
          findsOneWidget,
        );
        expect(await stored(app), ['Soup 1.0 portion']);
        await app.tapText(answer);
        expect(find.byType(DayPage), findsOneWidget);
        expect(await stored(app), ['Soup $amount portion']);
        expect(find.textContaining('left'), findsNothing);
      });
    }
  });

  testWidgets('a number that was typed is not dropped without a word', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.systemBack();
    expect(find.text('What did you eat?'), findsOneWidget);
    await app.tapText('Restaurant or don’t know');
    await app.type('650', into: find.byType(TextField).last);
    await app.systemBack();
    expect(find.text('You haven’t saved this yet'), findsOneWidget);
    await app.tapText('Go on typing');
    expect(find.text('650'), findsOneWidget);
    await app.type('', into: find.byType(TextField).last);
    await app.type('Kebab', into: find.byType(TextField).first);
    await app.tapLabel('Back');
    await app.tapText('Don’t save');
    expect(find.text('What did you eat?'), findsOneWidget);
    expect(await stored(app), isEmpty);
  });

  testWidgets('a piece that weighs something else now is told as logged', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.choose('Onion');
    await app.tapText('1 piece');
    await app.tapText('Add to my day');
    await tester.runAsync(
      () => app.store.real.write(
        (change) async => change.update(
          SyncedTable.dayEntry,
          (await change.select('SELECT id FROM day_entry')).single['id']!
              as String,
          {'grams': 95.0},
        ),
      ),
    );
    await app.restart(openFoods: kitchenFoods);
    await app.tapTab('My day');
    await app.tapText('Onion');
    expect(find.textContaining('As when you logged it'), findsOneWidget);
    expect(find.textContaining('put it in'), findsNothing);
  });

  group('the time', () {
    /// The page at [now], beginning with [value].
    Future<EatenAt> open(
      WidgetTester tester, {
      DayTime? value,
      required DateTime Function() now,
    }) async {
      setScreen(tester, size: pictureScreen);
      final at = EatenAt(now, value);
      addTearDown(at.dispose);
      await tester.pumpWidget(inApp(WhenPage(at: at)));
      await tester.pumpAndSettle();
      return at;
    }

    Future<void> tap(WidgetTester tester, String label) async {
      await tester.pump(const Duration(milliseconds: 600));
      await tester.tap(find.bySemanticsLabel(label));
      await tester.pumpAndSettle();
    }

    void expectTime(String time) =>
        expect(find.text('Take $time'), findsOneWidget);

    testWidgets('goes on in the next hour, and never past now', (tester) async {
      await open(
        tester,
        value: (day: '2027-03-03', time: '12:58'),
        now: () => DateTime(2027, 3, 3, 13, 7),
      );
      await tap(tester, 'Minute: more');
      expectTime('13:00');
      await tap(tester, 'Minute: less');
      expectTime('12:55');
      await tap(tester, 'Hour: more');
      expectTime('13:07');
      await tap(tester, 'Hour: more');
      await tap(tester, 'Minute: more');
      expectTime('13:07');
      await tap(tester, 'Minute: less');
      expectTime('13:05');
      await tap(tester, 'Minute: more');
      expectTime('13:07');
    });

    testWidgets('stops at midnight', (tester) async {
      await open(
        tester,
        value: (day: '2027-03-03', time: '01:03'),
        now: () => DateTime(2027, 3, 3, 13, 7),
      );
      await tap(tester, 'Hour: less');
      expectTime('00:03');
      await tap(tester, 'Hour: less');
      expectTime('00:00');
      await tap(tester, 'Minute: less');
      expectTime('00:00');
    });

    testWidgets('of a day that is over ends with it', (tester) async {
      await open(
        tester,
        value: (day: '2027-03-02', time: '23:30'),
        now: () => DateTime(2027, 3, 3, 0, 10),
      );
      await tap(tester, 'Hour: more');
      expect(find.text('Take yesterday, 23:59'), findsOneWidget);
    });

    testWidgets('the day goes back and on, but never past today', (
      tester,
    ) async {
      await open(
        tester,
        value: (day: '2027-03-02', time: '18:40'),
        now: () => DateTime(2027, 3, 3, 13, 7),
      );
      expect(find.text('Take yesterday, 18:40'), findsOneWidget);
      await tap(tester, 'The day after');
      // Not later than now, but the time is not forgotten.
      expectTime('13:07');
      expect(
        tester.getSemantics(find.bySemanticsLabel('The day after')),
        isSemantics(isButton: true, isEnabled: false, hasTapAction: false),
      );
      await tap(tester, 'The day before');
      expect(find.text('Take yesterday, 18:40'), findsOneWidget);
      await tap(tester, 'The day before');
      await tap(tester, 'The day before');
      expect(find.text('Take Sunday, 18:40'), findsOneWidget);
    });

    testWidgets('29 February can be chosen, and what is long ago says its '
        'date', (tester) async {
      await open(
        tester,
        value: (day: '2028-03-01', time: '18:40'),
        now: () => DateTime(2028, 3, 20, 13, 7),
      );
      expect(find.text('1 Mar'), findsOneWidget);
      await tap(tester, 'The day before');
      expect(find.text('29 Feb'), findsOneWidget);
    });

    testWidgets('later than now can stay, but gets no later', (tester) async {
      await open(
        tester,
        value: (day: '2027-03-03', time: '14:00'),
        now: () => DateTime(2027, 3, 3, 13, 7),
      );
      await tap(tester, 'Hour: more');
      expectTime('14:00');
      await tap(tester, 'Hour: less');
      expectTime('13:00');
    });
  });
}
