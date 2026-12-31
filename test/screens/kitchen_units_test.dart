// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/ingredient_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/unit_weights_page.dart';
import 'package:macromamba/widgets/app_box.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Pieces, spoons and cups (step M3.2), with the foods and weights of
/// [kitchenFoods].
void main() {
  setUpAll(loadFont);

  Future<CookingTester> start(
    WidgetTester tester, {
    String language = 'en',
  }) async {
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods, language: language);
    return app;
  }

  /// Opens the Amount page of the first food.
  Future<CookingTester> open(WidgetTester tester, String food) async {
    final app = await start(tester);
    await app.tapLabel('Search for a food');
    await app.choose(food);
    return app;
  }

  List<String> chips(WidgetTester tester) => [
    for (final it in tester.widgetList<AppChip>(find.byType(AppChip))) it.text,
  ];
  String chosen(WidgetTester tester) => tester
      .widgetList<AppChip>(find.byType(AppChip))
      .singleWhere((it) => it.isSelected!)
      .text;
  String field(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField).first).controller!.text;
  String button(WidgetTester tester) =>
      tester.widget<AppButton>(find.byType(AppButton).last).text;

  testWidgets('the calories it adds stand at the right edge of their box, and '
      'below the text if there is no room', (tester) async {
    final app = await open(tester, 'Oil');
    await app.tapText('1 tablespoon');
    final text = find.text('That adds\n13.5 g');
    final number = find.text('119 kcal');
    final box = find.ancestor(of: number, matching: find.byType(AppBox));
    expect(tester.getRect(number).right, tester.getRect(box).right - 16);
    expect(tester.getRect(number).top, lessThan(tester.getRect(text).bottom));

    setScreen(tester, size: smallScreen, text: 2);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(number).top,
      greaterThanOrEqualTo(tester.getRect(text).bottom),
    );
    expectNothingCutOff(tester);
  });

  group('the amounts of the plan', () {
    testWidgets('2 tablespoons of oil are 27 g', (tester) async {
      final app = await open(tester, 'Oil');
      await app.tapText('1 tablespoon');
      expect(find.text('Tablespoons'), findsOneWidget);
      expect(field(tester), '1');
      await app.tapLabel('Tablespoons: more');
      expect(field(tester), '2');
      expect(find.text('That adds\n2 tablespoons = 27 g'), findsOneWidget);
      expect(find.text('239 kcal'), findsOneWidget);
      await app.tapText('Put it in the pot');
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('2 tablespoons'), findsOneWidget);
      expect(await app.storedAmounts(), ['Oil: 2.0 tablespoon = 27.0 g']);
    });

    testWidgets('2 onions are 160 g and 48 kcal, half of one 40 g and 12', (
      tester,
    ) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.type('2');
      expect(find.text('48 kcal'), findsOneWidget);
      await app.tapText('Put it in the pot');
      expect(find.text('2 pieces'), findsOneWidget);

      await app.tapText('Onion');
      await app.tapLabel('Pieces: less');
      await app.tapLabel('Pieces: less');
      expect(field(tester), '½');
      expect(find.text('12 kcal'), findsOneWidget);
      expect(find.text('½ piece = 40 g'), findsOneWidget);
      await app.tapText('Save');
      expect(find.text('½ piece'), findsOneWidget);
      expect(await app.storedAmounts(), ['Onion: 0.5 piece = 40.0 g']);

      for (final (typed, says) in [
        ('0,5', '½ piece'),
        ('1½', '1½ pieces'),
        ('0.3', '0.3 piece'),
      ]) {
        await app.tapText('Onion');
        await app.type(typed);
        await app.tapText('Save');
        expect(find.text(says), findsOneWidget);
      }
    });

    testWidgets('a slice of butter is 10 g and 74 kcal, in two taps', (
      tester,
    ) async {
      final app = await open(tester, 'Butter');
      expect(chips(tester), [
        '1 slice', '1 tablespoon', '1 pack', 'Grams', //
      ]);
      expect(chosen(tester), '1 slice');
      expect(field(tester), '1');
      expect(find.text('74 kcal'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isFalse);
      await app.tapText('Put it in the pot');
      expect(find.text('1 slice'), findsOneWidget);
      expect(find.text('74 kcal'), findsWidgets);
      expect(await app.storedAmounts(), ['Butter: 1.0 slice = 10.0 g']);
    });

    testWidgets('1 tablespoon of oil counts with 13.5 g, not with 14', (
      tester,
    ) async {
      final app = await open(tester, 'Oil');
      expect(chosen(tester), '1 tablespoon');
      // 884 kcal in 100 g: 119.3, and 123.8 with 14 g.
      expect(find.text('That adds\n14 g'), findsNothing);
      expect(find.text('That adds\n13.5 g'), findsOneWidget);
      expect(find.text('119 kcal'), findsOneWidget);
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Oil: 1.0 tablespoon = 13.5 g']);
    });
  });

  group('what one of it is', () {
    Future<CookingTester> openNoted(WidgetTester tester, String food) async {
      final app = CookingTester(tester);
      await app.start(openFoods: notedFoods);
      await app.tapLabel('Search for a food');
      await app.choose(food);
      return app;
    }

    testWidgets('stands beside its weight, and a small one names the large', (
      tester,
    ) async {
      final app = await openNoted(tester, 'Rice, dry');
      expect(find.text('1 piece = 80 g'), findsOneWidget);
      expect(
        find.text(
          'Small, such as a pita. For a large one, choose “1\u00a0pack”\n'
          'Our own estimate',
        ),
        findsOneWidget,
      );
      await app.tapText('1 pack');
      expect(find.text('1 pack = 400 g'), findsOneWidget);
      expect(find.text('One large loaf\nOur own estimate'), findsOneWidget);
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Rice, dry: 1.0 pack = 400.0 g']);
    });

    testWidgets('is said also while its weight is typed, and for an own one', (
      tester,
    ) async {
      final app = await openNoted(tester, 'Onion');
      expect(
        find.text('Whole, without peel\nOur own estimate'),
        findsOneWidget,
      );
      await app.tapText('1 piece = 1,000 g');
      expect(find.textContaining('Without peel\nFrom now on'), findsOneWidget);
      await app.type('700', into: find.byType(TextField).last);
      await app.tapText('Put it in the pot');
      await app.tapText('Onion');
      expect(find.text('Without peel\nYour own weight'), findsOneWidget);
      await app.tapLabel('Where the values come from');
      await app.tapText('1 piece');
      expect(find.text('1 piece: Whole, without peel'), findsOneWidget);
    });

    testWidgets('and the unit that comes first can differ from food to food', (
      tester,
    ) async {
      final app = await openNoted(tester, 'Minced beef');
      expect(chosen(tester), '1 pack');
      await app.tapText('1 piece');
      expect(
        find.text('Enough for one burger\nOur own estimate'),
        findsOneWidget,
      );
    });
  });

  group('grams typed as pieces', () {
    const question = 'That’s 160 pieces, 12,800 g in all. Did you mean 160 g?';

    testWidgets('are asked about, and one tap makes them grams', (
      tester,
    ) async {
      final app = await open(tester, 'Onion');
      await app.type('16');
      expect(find.textContaining('Did you mean'), findsNothing);
      await app.type('160');
      expect(find.text(question), findsOneWidget);
      expect(button(tester), 'Put it in the pot');
      await app.tapText('Use 160 g');
      expect(find.textContaining('Did you mean'), findsNothing);
      expect(chosen(tester), 'Grams');
      expect(field(tester), '160');
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Onion: 160.0 g = 160.0 g']);
    });

    testWidgets('go into the pot as pieces if that is meant, and are not '
        'asked about again', (tester) async {
      final app = await open(tester, 'Onion');
      await app.type('160');
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Onion: 160.0 piece = 12800.0 g']);
      await app.tapText('Onion');
      expect(find.text('160 pieces = 12,800 g'), findsOneWidget);
      expect(find.textContaining('Did you mean'), findsNothing);
      await app.type('170');
      expect(find.textContaining('Did you mean 170 g?'), findsOneWidget);
    });
  });

  testWidgets('without weights there are grams at once and no empty choice', (
    tester,
  ) async {
    final app = await open(tester, 'Mystery tea');
    expect(chips(tester), isEmpty);
    expect(find.text('In grams'), findsOneWidget);
    expect(tester.testTextInput.isVisible, isTrue);
    expect(button(tester), 'Type in the grams');
    await app.type('5');
    await app.tapText('Put it in the pot');
    expect(await app.storedAmounts(), ['Mystery tea: 5.0 g = 5.0 g']);
  });

  testWidgets('no number and a wrong one do not go into the pot', (
    tester,
  ) async {
    final app = await open(tester, 'Onion');
    await app.tapText('1 piece');
    for (final (typed, says) in [
      ('', 'Type in how many'),
      ('0', 'Type in more than 0'),
      ('0,0001', 'Type in more than 0'),
      ('x', 'Check the numbers'),
      ('1.500', 'Check the numbers'),
      ('100000', 'Check the numbers'),
    ]) {
      await app.type(typed);
      expect(button(tester), says, reason: typed);
      expect(find.textContaining('That adds'), findsNothing);
      await app.tap(find.byType(AppButton).last);
      await app.enter();
      expect(find.byType(AmountPage), findsOneWidget);
    }
    expect(app.store.writes, 0);
  });

  group('the weight of one', () {
    testWidgets(
      'of the user counts from then on, and changes no earlier meal',
      (tester) async {
        final app = await open(tester, 'Oil');
        await app.tapText('1 tablespoon');
        expect(find.text('1 tablespoon = 13.5 g'), findsOneWidget);
        expect(
          find.text('Level, 15 ml\nFrom the US food database (USDA)'),
          findsOneWidget,
        );
        await app.tapText('Put it in the pot');

        await app.tapText('Add a food');
        await app.choose('Oil');
        // It opens as the food was entered last.
        expect(chosen(tester), '1 tablespoon');
        await app.type('1');
        await app.tapText('1 tablespoon = 13.5 g');
        // What is typed now goes there, not into the number of spoons.
        expect(
          tester
              .widget<TextField>(find.byType(TextField).last)
              .focusNode!
              .hasFocus,
          isTrue,
        );
        expect(
          find.textContaining('From now on, this counts for Oil'),
          findsOne,
        );
        await app.type('12', into: find.byType(TextField).last);
        expect(find.text('That adds\n12 g'), findsOneWidget);
        await app.tapText('Put it in the pot');

        await app.restart(openFoods: kitchenFoods);
        await app.tapText('Go on with your meal');
        await app.tapText('Add a food');
        await app.choose('Oil');
        expect(find.text('1 tablespoon = 12 g'), findsOneWidget);
        expect(find.text('Level, 15 ml\nYour own weight'), findsOneWidget);
        await app.type('2');
        await app.tapText('Put it in the pot');
        expect(await app.storedAmounts(), [
          'Oil: 1.0 tablespoon = 13.5 g',
          'Oil: 1.0 tablespoon = 12.0 g',
          'Oil: 2.0 tablespoon = 24.0 g',
        ]);

        // The first one goes on with what it was put in with.
        await app.tap(find.text('Oil').first);
        expect(find.text('1 tablespoon = 13.5 g'), findsOneWidget);
        expect(find.textContaining('As when you put it in'), findsOneWidget);
        await app.type('3');
        await app.tapText('Save');
        expect(
          (await app.storedAmounts()).first,
          'Oil: 3.0 tablespoon = 40.5 g',
        );
      },
    );

    testWidgets('of ours does not look like one of the source', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      expect(find.text('Our own estimate'), findsOneWidget);
      expect(find.textContaining('USDA'), findsNothing);
      await app.tapLabel('Where the values come from');
      expect(find.text('80 g\nOur own estimate'), findsOneWidget);
      expect(find.textContaining('USDA'), findsNothing);
      expect(find.textContaining('Department of Agriculture'), findsNothing);
      await app.systemBack();
      await app.systemBack();
      await app.choose('Butter');
      await app.tapLabel('Where the values come from');
      expect(
        find.text('14 g\nLevel, 15 ml\nFrom the US food database (USDA)'),
        findsOneWidget,
      );
      expect(find.text('10 g\nOur own estimate'), findsOneWidget);
      expect(find.textContaining('Department of Agriculture'), findsOneWidget);
    });

    testWidgets('can be missing or wrong', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.tapText('1 piece = 80 g');
      for (final (typed, says) in [
        ('', 'Type in the grams'),
        ('0', 'Type in more than 0 g'),
        ('100000', 'Check the grams'),
      ]) {
        await app.type(typed, into: find.byType(TextField).last);
        expect(button(tester), says);
        await app.tap(find.byType(AppButton).last);
        expect(find.byType(AmountPage), findsOneWidget);
      }
      expect(app.store.writes, 0);
    });

    testWidgets('and the amount are both there after a failed try', (
      tester,
    ) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.tapText('1 piece = 80 g');
      await app.type('100', into: find.byType(TextField).last);
      app.store
        ..problem = StoreProblem.diskFull
        ..problemAfter = 1;
      await app.tapText('Put it in the pot');
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Onion: 1.0 piece = 100.0 g']);
    });

    testWidgets('that can’t be read is asked for again, and said', (
      tester,
    ) async {
      const note =
          'Your own weights for pieces and spoons can’t be read right now. '
          'Please check the grams.';
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.tapText('1 piece = 80 g');
      await app.type('100', into: find.byType(TextField).last);
      await app.tapText('Put it in the pot');
      await app.restart(
        openFoods: kitchenFoods,
        prepare: (store) => store.unreadable = 'unit_weight',
      );
      await app.tapText('Go on with your meal');
      await app.tapText('Add a food');
      await app.choose('Onion');
      expect(find.text(note), findsOneWidget);
      expect(find.text('1 piece = 80 g'), findsOneWidget);
      // Grams don't need them, but the way to the pieces is still there.
      await app.systemBack();
      app.store.unreadable = null;
      await app.tap(find.text('Onion').last);
      expect(find.text(note), findsNothing);
      expect(find.text('1 piece = 100 g'), findsOneWidget);
    });
  });

  group('what was typed', () {
    Finder weightField() => find.byType(TextField).last;
    Future<List<String>> ownWeights(CookingTester app) async =>
        (await app.tester.runAsync(
          () async => [
            for (final row in await app.store.real.select(
              'SELECT unit, grams FROM unit_weight WHERE deleted_at IS NULL',
            ))
              row.values.join(' '),
          ],
        ))!;

    /// The page of 1 tablespoon of oil in the pot.
    Future<CookingTester> oilInPot(WidgetTester tester) async {
      final app = await open(tester, 'Oil');
      await app.tapText('Put it in the pot');
      await app.tapText('Oil');
      expect(find.byType(IngredientPage), findsOneWidget);
      return app;
    }

    testWidgets('as a weight counts from now on only after "Save"', (
      tester,
    ) async {
      final app = await oilInPot(tester);
      await app.tapText('1 tablespoon = 13.5 g');
      await app.type('135', into: weightField());
      await app.systemBack();
      // Nothing is stored, and nothing is gone without a word.
      expect(find.text('You haven’t saved this yet'), findsOneWidget);
      expect(await ownWeights(app), isEmpty);
      await app.tapText('Go on typing');
      expect(find.text('135'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Don’t save');
      expect(find.byType(MealPage), findsOneWidget);
      expect(await ownWeights(app), isEmpty);
      expect(await app.storedAmounts(), ['Oil: 1.0 tablespoon = 13.5 g']);

      await app.tapText('Oil');
      await app.tapText('1 tablespoon = 13.5 g');
      await app.type('12', into: weightField());
      await app.tapText('Save');
      expect(await ownWeights(app), ['tablespoon 12.0']);
      expect(await app.storedAmounts(), ['Oil: 1.0 tablespoon = 12.0 g']);
    });

    testWidgets('as an amount for this pot is kept by going back', (
      tester,
    ) async {
      final app = await oilInPot(tester);
      await app.type('2');
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
      expect(await app.storedAmounts(), ['Oil: 2.0 tablespoon = 27.0 g']);
    });

    testWidgets('as a weight is asked for also on the way back to the '
        'search', (tester) async {
      final app = await open(tester, 'Oil');
      await app.type('3');
      await app.systemBack();
      expect(find.byType(AmountPage), findsNothing);
      await app.choose('Oil');
      await app.tapText('1 tablespoon = 13.5 g');
      await app.type('12', into: weightField());
      await app.systemBack();
      await app.tapText('Go on typing');
      expect(find.text('That adds\n12 g'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Don’t save');
      expect(find.byType(AmountPage), findsNothing);
      expect(app.store.writes, 0);
    });

    testWidgets('is still there after a look at another unit', (tester) async {
      final app = await open(tester, 'Oil');
      await app.type('2½');
      await app.tapText('1 tablespoon = 13.5 g');
      await app.type('12', into: weightField());
      await app.tapText('1 teaspoon');
      expect(field(tester), '1');
      expect(find.text('That adds\n4.5 g'), findsOneWidget);
      await app.type('x');
      await app.tapText('Grams');
      expect(field(tester), isEmpty);
      await app.type('33');
      await app.tapText('1 tablespoon');
      expect(field(tester), '2½');
      expect(find.text('12'), findsOneWidget);
      expect(find.text('That adds\n2½ tablespoons = 30 g'), findsOneWidget);
      await app.tapText('1 teaspoon');
      expect(field(tester), 'x');
      expect(button(tester), 'Check the numbers');
      await app.tapText('Grams');
      expect(field(tester), '33');
      await app.tapText('1 tablespoon');
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Oil: 2.5 tablespoon = 30.0 g']);
      expect(await ownWeights(app), ['tablespoon 12.0']);
    });

    testWidgets('as the weight from before counts again from now on', (
      tester,
    ) async {
      final app = await oilInPot(tester);
      await app.systemBack();
      await app.tapText('Add a food');
      await app.choose('Oil');
      await app.tapText('1 tablespoon = 13.5 g');
      await app.type('12', into: weightField());
      await app.tapText('Put it in the pot');
      expect(await ownWeights(app), ['tablespoon 12.0']);
      // The first one still has 13.5 g, and somebody wants that for all.
      await app.tap(find.text('Oil').first);
      await app.tapText('1 tablespoon = 13.5 g');
      expect(find.textContaining('From now on, this counts'), findsOneWidget);
      await app.type('13', into: weightField());
      await app.type('13.5', into: weightField());
      await app.tapText('Save');
      expect(await ownWeights(app), ['tablespoon 13.5']);

      // It stands there already, and the page says that it counts.
      await app.tap(find.text('Oil').last);
      await app.tapText('1 tablespoon = 12 g');
      await app.systemBack();
      expect(await ownWeights(app), ['tablespoon 13.5']);
      await app.tap(find.text('Oil').last);
      await app.tapText('1 tablespoon = 12 g');
      await app.tapText('Save');
      expect(await ownWeights(app), ['tablespoon 12.0']);
    });

    testWidgets('as a weight can be taken back, so that ours counts', (
      tester,
    ) async {
      final app = await open(tester, 'Oil');
      await app.tapText('1 tablespoon = 13.5 g');
      expect(find.textContaining('Back to'), findsNothing);
      await app.type('12', into: weightField());
      await app.tapText('Put it in the pot');
      await app.tapText('Add a food');
      await app.choose('Oil');
      await app.tapText('1 tablespoon = 12 g');
      await app.type('11', into: weightField());
      await app.tapText('Back to 13.5 g');
      expect(find.text('1 tablespoon = 13.5 g'), findsOneWidget);
      expect(find.text('That adds\n13.5 g'), findsOneWidget);
      // Only the button stores it.
      expect(await ownWeights(app), ['tablespoon 12.0']);
      await app.systemBack();
      expect(find.text('You haven’t saved this yet'), findsOneWidget);
      await app.tapText('Go on typing');
      await app.tapText('Put it in the pot');
      expect(await ownWeights(app), isEmpty);
      expect(await app.storedAmounts(), [
        'Oil: 1.0 tablespoon = 12.0 g',
        'Oil: 1.0 tablespoon = 13.5 g',
      ]);
    });
  });

  testWidgets('own weights that can’t be read are said wherever they are '
      'missing, and none is written over', (tester) async {
    const gone = 'so they’re missing here';
    final app = await open(tester, 'Onion');
    await app.tapText('1 piece = 80 g');
    await app.type('100', into: find.byType(TextField).last);
    await app.tapText('Put it in the pot');
    await app.restart(
      openFoods: kitchenFoods,
      prepare: (store) => store.unreadable = 'unit_weight',
    );
    final writes = app.store.writes;
    await app.tapText('Go on with your meal');
    await app.tapText('Onion');
    expect(
      find.textContaining('can’t be read right now. Please check the grams.'),
      findsOneWidget,
    );
    // The pencil would write over the weight that nobody can see.
    await app.tapText('1 piece = 100 g');
    expect(find.byType(TextField), findsOneWidget);

    await app.tapLabel('Where the values come from');
    expect(find.textContaining(gone), findsOneWidget);
    await app.tap(find.text('1 piece'));
    expect(find.byType(UnitWeightsPage), findsNothing);
    await app.tapText('Try again');
    expect(find.textContaining(gone), findsOneWidget);
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.textContaining(gone), findsNothing);
    expect(find.text('100 g\nYour own weight'), findsOneWidget);
    await app.systemBack();
    await app.systemBack();

    // A food without weights leads straight to the page that asks for them.
    await app.tapText('Add a food');
    await app.choose('Mystery tea');
    app.store.unreadable = 'unit_weight';
    await app.restart(
      openFoods: kitchenFoods,
      prepare: (store) => store.unreadable = 'unit_weight',
    );
    await app.tapText('Go on with your meal');
    await app.tapText('Add a food');
    await app.choose('Mystery tea');
    await app.tapText('Use pieces, spoons or cups');
    expect(find.byType(UnitWeightsPage), findsOneWidget);
    expect(find.textContaining(gone), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Save'), findsNothing);
    app.store.unreadable = null;
    await app.tapText('Try again');
    expect(find.byType(TextField), findsWidgets);
    expect(app.store.writes, writes);
  });

  testWidgets('a unit stays when the own food changes', (tester) async {
    final app = await open(tester, 'Oil');
    await app.tapLabel('Where the values come from');
    await app.tapText('Copy and change');
    await app.tapText('Save');
    await app.type('2');
    await app.tapText('Put it in the pot');
    expect(find.text('2 tablespoons'), findsOneWidget);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('My foods');
    await app.tap(find.byType(AppRow).first);
    await app.type(
      '800',
      into: find.descendant(
        of: find.byWidgetPredicate(
          (it) => it is AppField && it.label == 'Calories in kcal',
        ),
        matching: find.byType(TextField),
      ),
    );
    await app.tapText('Save');
    await app.tapText('Change it everywhere');
    await app.systemBack();
    await app.tapText('Cook');
    await app.tapText('Go on with your meal');
    expect(find.text('2 tablespoons'), findsOneWidget);
    expect(find.text('216 kcal'), findsWidgets);
    expect(
      (await app.storedAmounts()).single,
      endsWith(': 2.0 tablespoon = 27.0 g'),
    );
  });

  testWidgets('correcting our list changes no recipe', (tester) async {
    final app = await open(tester, 'Onion');
    await app.tapText('1 piece');
    await app.type('2');
    await app.tapText('Put it in the pot');
    await app.restart(
      openFoods: (language) => kitchenFoodsWith(language, onion: 90),
    );
    await app.tapText('Go on with your meal');
    expect(find.text('2 pieces'), findsOneWidget);
    expect(find.text('48 kcal'), findsWidgets);
    // Looking at it does not change it either.
    final writes = app.store.writes;
    await app.tapText('Onion');
    expect(find.text('1 piece = 80 g'), findsOneWidget);
    await app.systemBack();
    expect(app.store.writes, writes);
    expect(await app.storedAmounts(), ['Onion: 2.0 piece = 160.0 g']);
    // A new one has the new weight.
    await app.tapText('Add a food');
    await app.choose('Onion');
    expect(find.text('1 piece = 90 g'), findsOneWidget);
  });

  group('how the page opens', () {
    testWidgets('in grams with the keyboard for somebody who weighs', (
      tester,
    ) async {
      final app = await open(tester, 'Rice, dry');
      await app.tapText('Grams');
      expect(field(tester), isEmpty);
      expect(tester.testTextInput.isVisible, isTrue);
      await app.type('250');
      await app.tapText('Put it in the pot');
      await app.tapText('Add a food');
      await app.choose('Onion');
      // As quick as before: type and put in.
      expect(chosen(tester), 'Grams');
      expect(tester.testTextInput.isVisible, isTrue);
      await app.type('160');
      await app.enter();
      expect(await app.storedAmounts(), [
        'Rice, dry: 250.0 g = 250.0 g',
        'Onion: 160.0 g = 160.0 g',
      ]);
      await app.restart(openFoods: kitchenFoods);
      await app.tapText('Go on with your meal');
      await app.tapText('Add a food');
      await app.choose('Oil');
      expect(chosen(tester), 'Grams');
      expect(tester.testTextInput.isVisible, isTrue);
    });

    testWidgets('with one of its likeliest unit for everybody else', (
      tester,
    ) async {
      final app = await open(tester, 'Kidney beans');
      expect(chips(tester), ['1 can', 'Grams']);
      expect(chosen(tester), '1 can');
      await app.tapText('Put it in the pot');
      expect(find.text('1 can'), findsOneWidget);
      await app.tapText('Add a food');
      await app.choose('Oil');
      // Its first unit is the teaspoon.
      expect(chosen(tester), '1 tablespoon');
    });
  });

  group('an ingredient', () {
    testWidgets('changes from pieces to grams and back', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.type('2');
      await app.tapText('Put it in the pot');
      await app.tapText('Onion');
      await app.tapText('Grams');
      expect(field(tester), '160');
      await app.tapText('Save');
      expect(find.text('160 g'), findsOneWidget);
      expect(await app.storedAmounts(), ['Onion: 160.0 g = 160.0 g']);
      await app.tapText('Onion');
      await app.tapText('1 piece');
      expect(field(tester), '2');
      // Going back keeps what was typed, but choosing the unit is no change.
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
      expect(await app.storedAmounts(), ['Onion: 160.0 g = 160.0 g']);
      await app.tapText('Onion');
      await app.tapText('1 piece');
      await app.type('1');
      await app.systemBack();
      expect(await app.storedAmounts(), ['Onion: 1.0 piece = 80.0 g']);
    });

    testWidgets('that cannot be stored holds nobody back', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.tapText('Put it in the pot');
      await app.tapText('Onion');
      await app.type('3');
      app.store.problem = StoreProblem.diskFull;
      await app.systemBack();
      expect(find.byType(IngredientPage), findsOneWidget);
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
      expect(await app.storedAmounts(), ['Onion: 1.0 piece = 80.0 g']);
    });
  });

  group('a recipe', () {
    Future<CookingTester> saved(WidgetTester tester) async {
      final app = await open(tester, 'Onion');
      await app.tapText('1 piece');
      await app.type('2');
      await app.tapText('Put it in the pot');
      await app.tapText('Save');
      await app.type('Soup', into: find.byType(TextField).first);
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      return app;
    }

    testWidgets('shows and copies what was entered, also for more portions', (
      tester,
    ) async {
      final app = await saved(tester);
      await app.restart(
        openFoods: (language) => kitchenFoodsWith(language, onion: 90),
      );
      await app.tapText('Recipes');
      await app.tapText('Soup');
      expect(find.text('2 pieces'), findsOneWidget);
      await app.tapLabel('More for this recipe');
      await app.tapText('Make a copy');
      expect(find.text('2 pieces'), findsOneWidget);
      await app.tapText('Change');
      await app.setPortions(3);
      await app.tapText('Save');
      expect(find.text('2 pieces'), findsOneWidget);
      expect(await app.storedAmounts(), [
        'Onion: 2.0 piece = 160.0 g',
        'Onion: 2.0 piece = 160.0 g',
      ]);
    });

    testWidgets('keeps a change of the unit alone', (tester) async {
      final app = await saved(tester);
      await app.tapText('Change');
      await app.tapText('Onion');
      await app.tapText('Grams');
      expect(field(tester), '160');
      await app.tapText('Save');
      // It reads differently, so leaving asks.
      await app.systemBack();
      expect(find.text('Another amount: Onion'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Save');
      expect(find.text('160 g'), findsOneWidget);
      expect(await app.storedAmounts(), contains('Onion: 160.0 g = 160.0 g'));
    });

    testWidgets('is cooked with what was entered, or with other amounts just '
        'for that pot', (tester) async {
      final its = await saved(tester);
      Future<List<String>> inPots() async => (await tester.runAsync(
        () async => [
          for (final row in await its.store.real.select(
            'SELECT ingredients FROM pot WHERE deleted_at IS NULL '
            'ORDER BY change_no',
          ))
            for (final it in jsonDecode(row['ingredients']! as String) as List)
              switch (it as Map<String, Object?>) {
                {
                  'amount': final amount,
                  'unit': final unit,
                  'grams': final grams,
                } =>
                  '${(amount as num?)?.toDouble()} $unit = $grams g',
                _ => 'without an amount',
              },
        ],
      ))!;
      await its.tapText('I cooked it');
      await its.tapText('Count what’s left');
      expect(await inPots(), ['2.0 piece = 160.0 g']);
      await its.tapText('Other');
      await its.tapText('What’s in it');
      expect(find.text('2 pieces'), findsOneWidget);
      await its.restart(openFoods: kitchenFoods);
      await its.tapText('Recipes');
      await its.tapText('Soup');
      await its.tapText('I cooked it');
      await its.tapText('Amounts just for this pot');
      await its.tapText('Onion');
      await its.tapLabel('Pieces: more');
      await its.tapText('Save');
      expect(find.text('3 pieces'), findsOneWidget);
      await its.tapText('Done');
      expect(find.text('Changed, just for this pot'), findsOneWidget);
      await its.tapText('Count what’s left');
      expect((await inPots()).toSet(), {
        '2.0 piece = 160.0 g',
        '3.0 piece = 240.0 g',
      });
      expect(await its.storedAmounts(), ['Onion: 2.0 piece = 160.0 g']);
    });
  });

  group('own weights', () {
    Finder weight(String one) => find.descendant(
      of: find.byWidgetPredicate(
        (it) => it is AppField && it.label == '$one, g',
      ),
      matching: find.byType(TextField),
    );
    Future<List<String>> stored(CookingTester app) async =>
        (await app.tester.runAsync(
          () async => [
            for (final row in await app.store.real.select(
              'SELECT unit, food_source, grams FROM unit_weight '
              'WHERE deleted_at IS NULL ORDER BY unit',
            ))
              row.values.join(' '),
          ],
        ))!;

    testWidgets('are given to a food that has none, on the way into the '
        'pot', (tester) async {
      final app = await open(tester, 'Mystery tea');
      await app.tapText('Use pieces, spoons or cups');
      expect(find.byType(UnitWeightsPage), findsOneWidget);
      // Those that hardly any food has are behind one more tap.
      expect(weight('1 clove'), findsNothing);
      await app.tapText('More units');
      expect(weight('1 clove'), findsOneWidget);
      for (final (typed, says) in [
        ('x', 'Check the numbers'),
        ('0', 'Type in more than 0 g'),
        ('100000', 'Check the numbers'),
      ]) {
        await app.type(typed, into: weight('1 teaspoon'));
        await app.tapText(says);
        expect(find.byType(UnitWeightsPage), findsOneWidget);
      }
      await app.type('1,5', into: weight('1 teaspoon'));
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Save');
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Save');
      expect(find.byType(AmountPage), findsOneWidget);
      expect(chips(tester), ['1 teaspoon', 'Grams']);
      expect(await stored(app), ['teaspoon basic 1.5']);
      await app.tapText('1 teaspoon');
      await app.type('2');
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Mystery tea: 2.0 teaspoon = 3.0 g']);
    });

    testWidgets('can be taken away again, so that ours counts', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapLabel('Where the values come from');
      await app.tap(find.text('1 piece'));
      // Ours is not in the field, or saving would make it the user's.
      final field = tester.widget<TextField>(weight('1 piece'));
      expect(field.controller!.text, isEmpty);
      expect(field.decoration!.hintText, '80');
      await app.tapText('Save');
      expect(app.store.writes, 0);
      await app.tap(find.text('1 piece'));
      await app.type('100', into: weight('1 piece'));
      await app.tapText('Save');
      expect(find.text('100 g\nYour own weight'), findsOneWidget);
      await app.tap(find.text('1 piece'));
      await app.type('', into: weight('1 piece'));
      // What counts then is known.
      expect(
        tester.widget<TextField>(weight('1 piece')).decoration!.hintText,
        '80',
      );
      await app.tapText('Save');
      expect(find.text('80 g\nOur own estimate'), findsOneWidget);
      expect(await stored(app), isEmpty);
    });

    testWidgets('lead back to ours with one tap', (tester) async {
      final app = await open(tester, 'Onion');
      await app.tapLabel('Where the values come from');
      await app.tap(find.text('1 piece'));
      expect(find.textContaining('Back to'), findsNothing);
      await app.type('100', into: weight('1 piece'));
      await app.tapText('Save');
      await app.tap(find.text('1 piece'));
      String text() =>
          tester.widget<TextField>(weight('1 piece')).controller!.text;
      expect(text(), '100');
      // Also after something was typed once more.
      for (final typed in ['90', 'x']) {
        await app.type(typed, into: weight('1 piece'));
        await app.tapText('Back to 80 g');
        expect(text(), isEmpty);
        expect(find.text('Back to 80 g'), findsNothing);
      }
      expect(await stored(app), ['piece basic 100.0']);
      // Leaving without "Save" asks.
      await app.systemBack();
      expect(find.text('You haven’t saved this yet'), findsOneWidget);
      await app.tapText('Go on typing');
      await app.tapText('Save');
      expect(find.text('80 g\nOur own estimate'), findsOneWidget);
      expect(await stored(app), isEmpty);
    });

    testWidgets('are there for own foods, and a copy has those of its '
        'food', (tester) async {
      final app = await start(tester);
      Finder named(String label) => find.descendant(
        of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
        matching: find.byType(TextField),
      );
      await app.tapText('More');
      await app.tapText('My foods');
      await app.tapLabel('Add your own food');
      // It has to be there first.
      expect(find.text('What a piece or spoon weighs'), findsNothing);
      await app.type('Bread', into: named('Name'));
      await app.type('250', into: named('Calories in kcal'));
      await app.tapText('Save');
      await app.tapText('Bread');
      await app.tapText('What a piece or spoon weighs');
      await app.tapText('More units');
      await app.type('45', into: weight('1 slice'));
      await app.tapText('Save');
      await app.tapText('Save');
      expect(await stored(app), ['slice own 45.0']);
      await app.systemBack();

      await app.tapText('Cook');
      await app.tapLabel('Search for a food');
      await app.choose('Bread');
      await app.tapText('1 slice');
      await app.type('2');
      expect(find.text('225 kcal'), findsOneWidget);
      await app.tapText('Put it in the pot');
      await app.systemBack();
      // Its weight is gone with the food, but not what was put in.
      await app.tapText('More');
      await app.tapText('My foods');
      await app.tapText('Bread');
      await app.tapText('Delete');
      await app.tapText('Delete');
      await app.systemBack();
      await app.tapText('Cook');
      await app.tapText('Go on with your meal');
      expect(find.text('2 slices'), findsOneWidget);
      await app.tapText('Bread');
      expect(find.text('1 slice = 45 g'), findsOneWidget);
      await app.type('3');
      await app.tapText('Save');
      expect(await app.storedAmounts(), ['Bread: 3.0 slice = 135.0 g']);

      await app.tapText('Add a food');
      await app.choose('Oil');
      await app.tapLabel('Where the values come from');
      await app.tapText('Copy and change');
      await app.type('My oil', into: named('Name'));
      await app.tapText('Save');
      expect(chips(tester), ['1 teaspoon', '1 tablespoon', 'Grams']);
    });
  });

  testWidgets('the credits name the source, what we estimated, and what a '
      'spoon is', (tester) async {
    final app = await start(tester);
    await app.tapText('More');
    expect(
      find.textContaining('the others are our own estimates'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'a teaspoon holds 5 ml, a tablespoon 15 ml. A cup '
        'holds 250 ml',
      ),
      findsOneWidget,
    );
    expect(find.text(kitchenWeightsCredit), findsOneWidget);
  });

  group('a double tap', () {
    /// Both taps arrive before the new page could be seen.
    testWidgets('on a food in the search does not put it in the pot', (
      tester,
    ) async {
      final app = await start(tester);
      await app.tapLabel('Search for a food');
      await app.type('Butter');
      await app.tapTwice(
        find.text('Butter').last,
        find.text('Put it in the pot'),
      );
      expect(find.byType(AmountPage), findsOneWidget);
      expect(app.store.writes, 0);
      // One that is meant works.
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Butter: 1.0 slice = 10.0 g']);
      // Nor does one on a food in the pot take it out or change it.
      for (final under in ['Take it out', 'Save', '1 tablespoon']) {
        final writes = app.store.writes;
        await app.tapTwice(find.text('Butter'), find.text(under).last);
        expect(find.byType(IngredientPage), findsOneWidget, reason: under);
        expect(chosen(tester), '1 slice');
        expect(app.store.writes, writes);
        await app.systemBack();
      }
      await app.tapTwice(
        find.text('Butter'),
        find.bySemanticsLabel('Slices: more'),
      );
      expect(field(tester), '1');
    });
  });
}
