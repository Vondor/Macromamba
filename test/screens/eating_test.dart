// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'pots_harness.dart';

const _prep = 'Chicken with rice';

/// "What did you eat?" in the whole app, by hand.
void main() {
  setUpAll(loadFont);

  Future<CookingTester> start(WidgetTester tester) async {
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    await app.tapTab('My day');
    return app;
  }

  Future<CookingTester> withRecipe(WidgetTester tester) async {
    final app = await startWithPrep(tester, days: 7, mealsPerDay: 2);
    await app.tapTab('My day');
    return app;
  }

  Future<void> weigh(CookingTester app, String food, num grams) async {
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.choose(food);
    if (find.text('Grams').evaluate().isNotEmpty) await app.tapText('Grams');
    await app.type('$grams');
    await app.tapText('Add to my day');
    expect(find.byType(DayPage), findsOneWidget);
  }

  Future<void> logNumber(CookingTester app, String name, num calories) async {
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.type(name, into: find.byType(TextField).first);
    await app.type('$calories', into: find.byType(TextField).last);
    await app.tapText('Add to my day');
    expect(find.byType(DayPage), findsOneWidget);
  }

  Future<List<String>> stored(CookingTester app) async =>
      (await app.tester.runAsync(
        () async => [
          for (final row in await app.store.real.select('''
SELECT name, amount, unit, time FROM day_entry WHERE deleted_at IS NULL
  ORDER BY change_no'''))
            '${row['name']} ${row['amount']} ${row['unit']}',
        ],
      ))!;

  Finder againButton(String name) => find.bySemanticsLabel('$name: again');

  group('few taps, counted from the day and back to it:', () {
    testWidgets('something eaten before takes 2', (tester) async {
      final app = await start(tester);
      await weigh(app, 'Onion', 160);
      app.taps = 0;
      await app.tapText('I ate something');
      await app.tap(againButton('Onion'));
      expect(app.taps, 2);
      expect(find.byType(DayPage), findsOneWidget);
      expect(await stored(app), ['Onion 160.0 g', 'Onion 160.0 g']);
    });

    testWidgets('and 3 if much else was eaten since', (tester) async {
      final app = await start(tester);
      await tester.runAsync(() async {
        for (var i = 0; i < 9; i++) {
          await DayStore(
            app.store.real,
          ).add(Eaten.number('Meal $i', 100.0 + i), dayTimeOf(DateTime.now()));
        }
      });
      await app.restart(openFoods: kitchenFoods);
      await app.tapTab('My day');
      app.taps = 0;
      await app.tapText('I ate something');
      expect(find.text('Again'), findsNWidgets(4));
      expect(againButton('Meal 0'), findsNothing);
      await app.tapText('Show more');
      await app.tap(againButton('Meal 0'));
      expect(app.taps, 3);
      expect(find.byType(DayPage), findsOneWidget);
      expect(await stored(app), hasLength(10));
    });

    testWidgets('one portion of a saved recipe takes 4', (tester) async {
      final app = await withRecipe(tester);
      app.taps = 0;
      await app.tapText('I ate something');
      await app.tapText('One of my recipes');
      await app.tapText(_prep);
      await app.tapText('Add to my day');
      expect(app.taps, 4);
      expect(find.byType(DayPage), findsOneWidget);
      expect(await stored(app), ['$_prep 1.0 portion']);
      expect(find.text('524'), findsOneWidget);
    });

    testWidgets('a new food takes 4 with typed grams', (tester) async {
      final app = await start(tester);
      app.taps = 0;
      await app.tapText('I ate something');
      await app.tapText('A single food');
      await app.choose('Minced beef');
      await app.type('20');
      await app.tapText('Add to my day');
      expect(app.taps, 4);
      expect(await stored(app), ['Minced beef 20.0 g']);
    });

    testWidgets('and 5 as a piece', (tester) async {
      final app = await start(tester);
      app.taps = 0;
      await app.tapText('I ate something');
      await app.tapText('A single food');
      await app.choose('Onion');
      await app.tapText('1 piece');
      await app.tapText('Add to my day');
      expect(app.taps, 5);
      expect(await stored(app), ['Onion 1.0 piece']);
      expect(find.text('24 kcal'), findsOneWidget);
    });

    testWidgets('a guessed number takes 4', (tester) async {
      final app = await start(tester);
      app.taps = 0;
      await app.tapText('I ate something');
      await app.tapText('Restaurant or don’t know');
      await app.tapText('700');
      await app.tapText('Add to my day');
      expect(app.taps, 4);
      expect(await stored(app), ['Meal 700.0 kcal']);
    });
  });

  testWidgets('without recipe, pot or entry nothing speaks of them', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapText('I ate something');
    for (final text in [
      'One of my recipes',
      'Cooked ahead',
      'Eaten before',
      'Something else',
    ]) {
      expect(find.text(text), findsNothing);
    }
    expect(find.text('A single food'), findsOneWidget);
    expect(find.text('Restaurant or don’t know'), findsOneWidget);
  });

  testWidgets('a number adds calories only, and the day says so', (
    tester,
  ) async {
    final app = await withRecipe(tester);
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText(_prep);
    await app.tapText('Add to my day');
    List<String> sums() => [
      for (final it in tester.widgetList<Text>(find.byType(Text)))
        if (RegExp(r'^\d+ g$').hasMatch(it.data ?? '')) it.data!,
    ];
    final before = sums();
    expect(before, hasLength(3));
    await logNumber(app, 'Pizzeria', 700);
    expect(find.text('1,224'), findsOneWidget);
    expect(sums(), before);
    expect(find.textContaining('at least'), findsNothing);
    expect(
      find.text(
        'Carbs, fat and protein don’t include “Pizzeria”, because you only '
        'gave its calories.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('only calories known'), findsOneWidget);
    await logNumber(app, 'Café', 300);
    expect(
      find.textContaining('don’t include 2 entries, because'),
      findsOneWidget,
    );
  });

  testWidgets('nothing found leads to an own food and to a number with the '
      'name that was typed', (tester) async {
    final app = await start(tester);
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.type('kebab');
    expect(find.text('Add it yourself'), findsOneWidget);
    await app.tapText('Restaurant or don’t know');
    expect(find.text('Kebab'), findsOneWidget);
    await app.tapText('700');
    await app.tapText('Add to my day');
    expect(await stored(app), ['Kebab 700.0 kcal']);
  });

  testWidgets('a food eaten before opens with its last amount', (tester) async {
    final app = await start(tester);
    await weigh(app, 'Onion', 135);
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.choose('Onion');
    expect(find.text('135'), findsOneWidget);
    await app.tapText('Add to my day');
    expect(await stored(app), ['Onion 135.0 g', 'Onion 135.0 g']);
  });

  testWidgets('the name of something eaten before leads to another amount', (
    tester,
  ) async {
    final app = await start(tester);
    await weigh(app, 'Onion', 160);
    await app.tapText('I ate something');
    await app.tapText('Onion');
    await app.type('80');
    await app.tapText('Add to my day');
    expect(await stored(app), ['Onion 160.0 g', 'Onion 80.0 g']);
  });

  testWidgets('a weighed plate asks for the weight of the whole once', (
    tester,
  ) async {
    final app = await withRecipe(tester);
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText(_prep);
    await app.tapText('I weighed it');
    final fields = find.byType(TextField);
    await app.type('400', into: fields.last);
    // Not worked out as long as something is missing.
    expect(find.textContaining('kcal'), findsNothing);
    await app.tapText('Type in the grams');
    expect(find.byType(DayPage), findsNothing);
    await app.type('6000', into: fields.first);
    // 7340.3 kcal in 6 kg.
    expect(find.text('489 kcal'), findsOneWidget);
    await app.tapText('Add to my day');
    expect(await stored(app), ['$_prep 400.0 g']);

    // The next time it is known, and more than there was is noticed.
    await app.tapText('I ate something');
    await app.tapText(_prep);
    expect(find.text('Finished weight'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await app.type('7000');
    expect(find.textContaining('more than the whole'), findsOneWidget);
  });

  group('an entry', () {
    testWidgets('can be corrected in amount and time', (tester) async {
      final app = await start(tester);
      await weigh(app, 'Onion', 160);
      expect(find.text('48 kcal'), findsOneWidget);
      await app.tapText('Onion');
      await app.type('80');
      await app.tapText('When');
      await app.tapLabel('Minute: less');
      final button = tester.widget<Text>(find.textContaining('Take '));
      await app.tapText(button.data!);
      await app.tapText('Save');
      expect(find.text('24 kcal'), findsOneWidget);
      final time = button.data!.substring('Take '.length);
      expect(find.text('$time, 80 g'), findsOneWidget);
      expect(await stored(app), hasLength(1));
    });

    testWidgets('is not left with a correction without a word', (tester) async {
      final app = await start(tester);
      await weigh(app, 'Onion', 160);
      await app.tapText('Onion');
      await app.systemBack();
      expect(find.byType(DayPage), findsOneWidget);
      await app.tapText('Onion');
      await app.type('80');
      await app.systemBack();
      expect(find.byType(DayPage), findsNothing);
      expect(await stored(app), ['Onion 160.0 g']);
    });

    testWidgets('can be removed and brought back', (tester) async {
      final app = await start(tester);
      await weigh(app, 'Onion', 160);
      await app.tapText('Onion');
      await app.tapText('Remove from my day');
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(find.text('Removed: Onion'), findsOneWidget);
      await app.tapText('Undo');
      expect(find.text('48 kcal'), findsOneWidget);
      expect(find.text('Back in your day: Onion'), findsOneWidget);
    });

    for (final (answer, left) in [
      ('Yes, put it back', '14 portions left'),
      ('No, it’s gone', '13 portions left'),
    ]) {
      testWidgets('from a pot is removed: $answer', (tester) async {
        final app = await startWithPots(tester, {'Soup': 14});
        await app.tapTab('My day');
        await app.tapText('I ate something');
        await app.tapText('I ate one');
        expect(find.text('13 portions left'), findsOneWidget);
        await app.tapText('Soup');
        await app.tapText('Remove from my day');
        // Nothing has happened yet.
        expect(await stored(app), hasLength(1));
        await app.tapText(answer);
        expect(find.text(left), findsOneWidget);
        expect(await stored(app), isEmpty);
        await app.tapText('Undo');
        expect(find.text('13 portions left'), findsOneWidget);
        expect(await stored(app), hasLength(1));
      });
    }

    testWidgets('from a pot counts there what it is corrected to', (
      tester,
    ) async {
      final app = await startWithPots(tester, {'Soup': 14});
      await app.tapTab('My day');
      await app.tapText('I ate something');
      await app.tapText('I ate one');
      await app.tapText('Soup');
      await app.tapText('2');
      await app.tapText('Save');
      expect(find.text('12 portions left'), findsOneWidget);
      expect(find.textContaining('2 portions, cooked ahead'), findsOneWidget);
    });

    testWidgets('and "again" outlive a deleted recipe', (tester) async {
      final app = await withRecipe(tester);
      await app.tapText('I ate something');
      await app.tapText('One of my recipes');
      await app.tapText(_prep);
      await app.tapText('Add to my day');
      await app.tapTab('Recipes');
      await app.tapText(_prep);
      await app.tapLabel('More for this recipe');
      await app.tapText('Delete');
      await app.tapText('Delete');
      await app.tapTab('My day');
      await app.tapText('I ate something');
      expect(find.text('One of my recipes'), findsNothing);
      await app.tap(againButton(_prep));
      expect(find.text('1,049'), findsOneWidget);
      await app.tap(find.text(_prep).first);
      expect(find.text('Save'), findsOneWidget);
    });
  });

  testWidgets('two quick taps log one thing', (tester) async {
    final app = await start(tester);
    await weigh(app, 'Onion', 160);
    await app.tapText('I ate something');
    final place = tester.getCenter(againButton('Onion'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(place);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(place);
    await app.finish();
    expect(await stored(app), hasLength(2));

    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('700');
    final button = tester.getCenter(find.text('Add to my day'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(button);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(button);
    await app.finish();
    expect(await stored(app), hasLength(3));
  });

  testWidgets('a full phone keeps what was typed', (tester) async {
    final app = await start(tester);
    await app.tapText('I ate something');
    await app.tapText('Restaurant or don’t know');
    await app.tapText('700');
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Add to my day');
    expect(find.textContaining('Your phone is full'), findsOneWidget);
    expect(await stored(app), isEmpty);
    app.store.problem = null;
    await app.tapText('Add to my day');
    expect(await stored(app), ['Meal 700.0 kcal']);
  });

  testWidgets('a food without calories is unknown everywhere, never 0', (
    tester,
  ) async {
    final app = await start(tester);
    await weigh(app, 'Mystery jam', 50);
    expect(find.bySemanticsLabel('Eaten so far unknown'), findsOneWidget);
    await app.tapText('I ate something');
    expect(find.text('50 g, calories unknown'), findsOneWidget);
    await app.tapText('Mystery jam');
    expect(find.textContaining(RegExp(r'\b0\skcal')), findsNothing);
  });
}
