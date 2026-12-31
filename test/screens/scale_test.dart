// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/screens/change_recipe_page.dart';
import 'package:macromamba/screens/cooked_page.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/screens/days_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/save_recipe_page.dart';
import 'package:macromamba/screens/saving.dart';
import 'package:macromamba/screens/scaled_pages.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'scale_harness.dart';

/// Cooking more or less of a recipe, by hand in the whole app. One portion of
/// the rice bowl has 126 + 280 + 34 + 36.4 + 119.34 = 595.74 kcal and
/// 28.2 + 6 + 3.8 + 3.25 = 41.25 g protein.
void main() {
  setUpAll(loadFont);

  List<String> texts(WidgetTester tester) => [
    for (final it in tester.widgetList<AppText>(find.byType(AppText)))
      it.text.replaceAll(RegExp('[\u00a0\u202f]'), ' '),
  ];

  /// Those of the page in front.
  void expectTexts(WidgetTester tester, List<String> wanted) =>
      expect(texts(tester), containsAll(wanted));

  /// From the first text to the last one after the line "Portions": what a
  /// portion has.
  List<String> portion(WidgetTester tester) {
    final all = texts(tester);
    return all.sublist(all.indexOf('One portion has'), all.indexOf('Portions'));
  }

  String number(WidgetTester tester) => tester
      .widget<StepperField>(find.byType(StepperField).first)
      .controller
      .text;

  const bowl = [
    'Chicken breast: 120.0 g = 120.0 g',
    'Rice, dry: 80.0 g = 80.0 g',
    'Broccoli: 100.0 g = 100.0 g',
    'Egg: 0.5 piece = 26.0 g',
    'Oil: 1.0 tablespoon = 13.5 g',
  ];
  const bowlFor21 = [
    'Chicken breast: 2520.0 g = 2520.0 g',
    'Rice, dry: 1680.0 g = 1680.0 g',
    'Broccoli: 2100.0 g = 2100.0 g',
    'Egg: 10.5 piece = 546.0 g',
    'Oil: 21.0 tablespoon = 283.5 g',
  ];
  const shownFor21 = [
    '2,520 g',
    '1,680 g',
    '2,100 g',
    '10½ pieces',
    '21 tablespoons',
  ];
  const shownFor1 = ['120 g', '80 g', '100 g', '½ piece', '1 tablespoon'];

  Future<List<Map<String, Object?>>> rows(
    CookingTester app,
    String sql,
  ) async => (await app.tester.runAsync(() => app.store.real.select(sql)))!;

  /// The amounts in the only pot, as they are stored.
  Future<List<String>> pot(CookingTester app) async {
    final row = (await rows(app, 'SELECT ingredients FROM pot')).single;
    return [
      for (final it in jsonDecode(row['ingredients']! as String) as List)
        '${it['food_name']}: ${(it['amount'] as num).toDouble()} ${it['unit']} = ${it['grams']} g',
    ];
  }

  group('a recipe for 1 looked at for 21', () {
    testWidgets('shows all amounts for 21 in their units, and the same '
        'portion', (tester) async {
      final app = await openBowl(tester);
      expectTexts(tester, shownFor1);
      expect(
        find.textContaining('The recipe is for').hitTestable(),
        findsNothing,
      );
      final before = portion(tester);
      expect(before, containsAllInOrder(['596', '41 g']));
      await app.setPortions(21);
      expectTexts(tester, [
        ...shownFor21,
        'The recipe is for 1',
        'Oil, salt and spices rarely need 21 times as much. Tap one to use less.',
      ]);
      expect(portion(tester), before);
      // The app lowers nothing itself: 21 x 119.34.
      expectTexts(tester, ['2,506 kcal']);
    });

    testWidgets('has the same values in the whole table, and what is unknown '
        'stays unknown', (tester) async {
      final app = await openBowl(
        tester,
        foods: [
          ...riceBowl,
          (
            food(
              6,
              'Mystery jam',
              Nutrients({Nutrient.fat: Amount.known(10)}),
              10,
            ),
            null,
          ),
        ],
      );
      Future<List<String>> table() async {
        await app.tapText('See all values');
        final all = texts(tester);
        await app.systemBack();
        // Above that it says how many portions there are.
        return all.sublist(all.indexOf('Calories'));
      }

      final before = await table();
      expect(before.join(), contains('at least'));
      for (final portions in [21, 999, 2]) {
        await app.setPortions(portions);
        expect(await table(), before, reason: '$portions');
      }
    });

    testWidgets('and back to 1, in any steps, is what it was, and nothing was '
        'stored', (tester) async {
      final app = await openBowl(tester);
      final before = texts(tester);
      app.store.writes = 0;
      for (final portions in [21, 7, 999, 3, 13, 2, 21]) {
        await app.setPortions(portions);
      }
      expectTexts(tester, shownFor21);
      for (var i = 0; i < 3; i++) {
        await app.tapLabel('Portions: more');
      }
      await app.tapLabel('Portions: less');
      expect(number(tester), '23');
      expectTexts(tester, ['11½ pieces', '2,760 g']);
      await app.setPortions(1);
      expect(texts(tester), before);
      expect(find.text('Change'), findsOneWidget);
      await app.setPortions(21);
      // Looking at the pages behind the buttons changes nothing either.
      await app.tapText('I cooked it');
      await app.systemBack();
      await app.tapText('Save');
      await app.systemBack();
      await app.tapText('Oil');
      await app.systemBack();
      expect(app.store.writes, 0);
      expect(await app.storedAmounts(), bowl);
      // Whoever comes back sees the recipe.
      await app.systemBack();
      await app.tapText('Rice bowl');
      expect(texts(tester), before);
    });

    testWidgets('of a recipe for 3, smaller amounts lead back exactly '
        'too', (tester) async {
      final app = await openBowl(
        tester,
        division: (portions: 3, mealsPerDay: null),
      );
      final before = texts(tester);
      final values = portion(tester);
      await app.setPortions(1);
      expectTexts(tester, ['40 g', 'about 27 g', 'about 33 g']);
      expect(portion(tester), values);
      expect(find.textContaining('rarely need'), findsNothing);
      await app.setPortions(4);
      expectTexts(tester, ['160 g']);
      expect(find.textContaining('rarely need to grow'), findsOneWidget);
      await app.setPortions(3);
      expect(texts(tester), before);
    });
  });

  group('"I cooked it"', () {
    testWidgets('makes a pot of the scaled amounts and leaves the recipe', (
      tester,
    ) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('I cooked it');
      expect(find.byType(CookedPage), findsOneWidget);
      expectTexts(tester, ['596 kcal']);
      expect(number(tester), '21');
      await app.tapText('Count what’s left');
      expect(find.text('21 left'), findsOneWidget);
      expect(await pot(app), bowlFor21);
      expect(await app.storedAmounts(), bowl);
      expect(
        await rows(app, "SELECT * FROM recipe WHERE kind = 'saved'"),
        hasLength(1),
      );
    });

    testWidgets('takes the amount that was changed along', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Oil');
      await app.type('8');
      await app.tapText('Take 8 tablespoons');
      await app.tapText('I cooked it');
      expectTexts(tester, ['522 kcal']);
      await app.tapText('Amounts just for this pot');
      expectTexts(tester, ['8 tablespoons', '10½ pieces']);
    });
  });

  group('saving', () {
    testWidgets('as a new recipe leaves the old one', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Save');
      expectTexts(tester, [
        'Save for 21 portions',
        '“Rice bowl (21 portions)”. The old one stays.',
        'Rice bowl is then for 21 portions. The old one goes to the bin for '
            '4 weeks.',
      ]);
      await app.tapText('As a new recipe');
      expect(
        find.widgetWithText(TextField, 'Rice bowl (21 portions)'),
        findsOneWidget,
      );
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('Rice bowl (21 portions)'), findsOneWidget);
      expect(number(tester), '21');
      expectTexts(tester, shownFor21);
      expect(
        await app.storedAmounts(),
        unorderedEquals([...bowl, ...bowlFor21]),
      );

      // The next one is not "(21 portions) (7 portions)".
      await app.setPortions(7);
      await app.tapText('Save');
      expectTexts(tester, ['“Rice bowl (7 portions)”. The old one stays.']);
    });

    testWidgets('instead of the old one, which is in the bin', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Save');
      await app.tapText('Instead of the old one');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(
        find.text('Saved. The old one is in the bin, under More.'),
        findsOneWidget,
      );
      expect(number(tester), '21');
      expect(find.text('Change'), findsOneWidget);
      expect(await app.storedAmounts(), bowlFor21);
      await app.systemBack();
      expect(find.text('Rice bowl'), findsOneWidget);
      await app.tapText('More');
      await app.tapText('Bin');
      // Both have the same name.
      expect(find.textContaining('1 portion\nGone in'), findsOneWidget);
      await app.tapText('Bring back');
      await app.systemBack();
      await app.tapTab('Recipes');
      expect(find.text('1 portion\n596 kcal per portion'), findsOneWidget);
      expect(find.text('21 portions\n596 kcal per portion'), findsOneWidget);
      expect(
        await app.storedAmounts(),
        unorderedEquals([...bowl, ...bowlFor21]),
      );
    });

    testWidgets('that fails says so, keeps everything, and works the next '
        'time, once also for two quick taps', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Save');
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Instead of the old one');
      expect(find.byType(SaveScaledPage), findsOneWidget);
      expect(find.byType(NotSavedNote), findsOneWidget);
      await app.tapText('As a new recipe');
      await app.tapText('Save');
      expect(find.byType(NotSavedNote), findsOneWidget);
      expect(await app.storedAmounts(), bowl);
      app.store
        ..problem = null
        ..writes = 0
        ..slowly = Completer();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      app.store.slowly!.complete();
      app.store.slowly = null;
      await app.finish();
      expect(app.store.writes, 1);
      expect(find.text('Rice bowl (21 portions)'), findsOneWidget);
      expect(await rows(app, 'SELECT id FROM recipe'), hasLength(2));
    });

    testWidgets('by a quick second tap does not choose on the page that '
        'opens', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      app.store.writes = 0;
      await app.tapTwice(
        find.text('Save'),
        find.text('Instead of the old one'),
      );
      expect(find.byType(SaveScaledPage), findsOneWidget);
      await app.systemBack();
      await app.tapTwice(
        find.text('I cooked it'),
        find.text('Count what’s left'),
      );
      expect(find.byType(CookedPage), findsOneWidget);
      expect(app.store.writes, 0);
    });

    testWidgets('does not replace a recipe with begun changes', (tester) async {
      final app = await openBowl(tester);
      await app.tapText('Change');
      await app.tapText('Broccoli');
      await app.type('150');
      await app.systemBack();
      await app.restart(openFoods: bowlFoods);
      await app.tapTab('Recipes');
      await app.tapText('Rice bowl');
      expect(find.text('Go on changing it'), findsOneWidget);
      await app.setPortions(21);
      // The changes are not part of the recipe yet.
      expectTexts(tester, ['2,100 g']);
      await app.tapText('Save');
      app.store.writes = 0;
      expect(find.textContaining('Not possible yet'), findsOneWidget);
      await app.tapText('Instead of the old one');
      expect(find.byType(SaveScaledPage), findsOneWidget);
      expect(app.store.writes, 0);
    });
  });

  group('one ingredient', () {
    testWidgets('can be changed, and the page says what a portion then '
        'has', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      app.store.writes = 0;
      await app.tapText('Oil');
      expect(find.byType(ScaledIngredientPage), findsOneWidget);
      expectTexts(tester, [
        '21 times as much would be 21 tablespoons.',
        '596 kcal',
        'as in the recipe',
        'Keep 21 tablespoons',
      ]);
      await app.type('8');
      // 595.74 - 119.34 + 8 x 119.34 / 21.
      expectTexts(tester, [
        '8 tablespoons = 108 g',
        '522 kcal',
        'instead of 596 kcal',
      ]);
      await app.tapText('Take 8 tablespoons');
      expect(portion(tester), containsAllInOrder(['522', '41 g']));
      expectTexts(tester, ['8 tablespoons', 'Your amount', '10½ pieces']);

      // Another number comes from the recipe again, not from the 8 spoons.
      await app.setPortions(42);
      expectTexts(tester, ['42 tablespoons', '596']);
      expect(find.textContaining('You changed amounts'), findsOneWidget);
      await app.setPortions(21);
      expectTexts(tester, ['8 tablespoons', '522']);
      await app.tapText('Oil');
      await app.tapText('Back to 21 tablespoons');
      expectTexts(tester, ['21 tablespoons', '596']);
      expect(find.text('Your amount'), findsNothing);
      expect(app.store.writes, 0);
      expect(await app.storedAmounts(), bowl);
    });

    testWidgets('that was changed is saved as it is shown', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Oil');
      await app.type('8,5');
      await app.tapText('Take 8½ tablespoons');
      await app.tapText('Chicken breast');
      expectTexts(tester, ['21 times as much would be 2,520 g.']);
      await app.type('2500');
      // Going back takes it along, as when a recipe is changed.
      await app.systemBack();
      await app.tapText('Save');
      await app.tapText('Instead of the old one');
      expect(await app.storedAmounts(), [
        'Chicken breast: 2500.0 g = 2500.0 g',
        ...bowlFor21.sublist(1, 4),
        'Oil: 8.5 tablespoon = 114.75 g',
      ]);
    });

    testWidgets('takes no wrong amount: the button leads to the field, and '
        'back keeps the one from before', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      for (final (wrong, button) in [
        ('', 'Type in how many'),
        ('0', 'Type in more than 0'),
        ('x', 'Check the numbers'),
        ('1.234', 'Check the numbers'),
        ('100000', 'Check the numbers'),
      ]) {
        await app.tapText('Oil');
        await app.type(wrong);
        final shown = texts(tester);
        expect(shown, isNot(contains('One portion then has')), reason: wrong);
        await app.tap(find.text(button));
        expect(find.byType(ScaledIngredientPage), findsOneWidget);
        await app.systemBack();
        expectTexts(tester, ['21 tablespoons']);
        expect(find.text('Your amount'), findsNothing);
      }
    });

    testWidgets('that is unknown stays unknown', (tester) async {
      final app = await openBowl(
        tester,
        foods: [(food(6, 'Mystery jam', Nutrients({}), 30), null)],
      );
      expectTexts(tester, ['unknown']);
      await app.setPortions(21);
      expectTexts(tester, ['630 g', 'unknown']);
      await app.tapText('Mystery jam');
      await app.type('500');
      expectTexts(tester, ['unknown']);
      expect(find.textContaining(RegExp(r'\b0 kcal')), findsNothing);
      await app.tapText('Take 500 g');
      expect(find.textContaining(RegExp(r'\b0 kcal')), findsNothing);
    });
  });

  testWidgets('the finished weight of the old amount does not count', (
    tester,
  ) async {
    final app = await openBowl(tester, finishedGrams: 400);
    expect(find.textContaining('400 g, '), findsOneWidget);
    await app.setPortions(21);
    expect(find.textContaining('400 g'), findsNothing);
    expect(
      find.text('It was weighed for another amount, so it doesn’t count here.'),
      findsOneWidget,
    );
    await app.tapText('Save');
    await app.tapText('Instead of the old one');
    expect(find.text('Finished weight'), findsNothing);
    expect(
      await rows(
        app,
        'SELECT finished_weight_g FROM recipe WHERE deleted_at IS NULL',
      ),
      [
        {'finished_weight_g': null},
      ],
    );
  });

  group('for several days', () {
    Future<void> takeWeek(CookingTester app) async {
      await app.tapText('Cooking for several days?');
      await app.type('7', into: find.byType(StepperField).first);
      await app.type('3', into: find.byType(StepperField).last);
      await app.tapText('Take 21 portions');
    }

    testWidgets('a recipe asks, and "Cook more" keeps the portion', (
      tester,
    ) async {
      final app = await openBowl(tester);
      await app.tapText('Change');
      await takeWeek(app);
      expect(find.byType(MoreOrDividePage), findsOneWidget);
      expectTexts(tester, [
        'That makes 21 portions',
        'The recipe is for 1 portion.',
        '21 times the ingredients. One portion stays at 596 kcal.',
        // 595.74 / 21.
        'The ingredients stay. One portion then has 28 kcal.',
      ]);
      expect(
        tester.getSemantics(find.text('Cook more')),
        isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
      );
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Go on');
      expect(find.byType(NotSavedNote), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Go on');
      expect(find.byType(DaysPage), findsNothing);
      expectTexts(tester, [...shownFor21, '596', '7 days, 3 meals a day']);
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(await app.storedAmounts(), bowlFor21);
    });

    testWidgets('"Only divide it" gives the numbers from before this step', (
      tester,
    ) async {
      final app = await openBowl(tester);
      await app.tapText('Change');
      await takeWeek(app);
      await app.tapText('Only divide it');
      await app.tapText('Go on');
      expect(find.byType(ChangeRecipePage), findsOneWidget);
      // 595.74 / 21 and three of them.
      expectTexts(tester, [...shownFor1, '28', '85 kcal']);
      expect(await app.storedPortions(), [21]);
    });

    testWidgets('the same number is not asked about', (tester) async {
      final app = await openBowl(
        tester,
        division: (portions: 21, mealsPerDay: null),
      );
      await app.tapText('Change');
      await takeWeek(app);
      expect(find.byType(MoreOrDividePage), findsNothing);
      expect(find.byType(ChangeRecipePage), findsOneWidget);
      expectTexts(tester, ['7 days, 3 meals a day']);
    });

    testWidgets('a meal in the pot can be cooked for more too, and is only '
        'divided by whoever does not read', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160, 'Oil': 20});
      await takeWeek(app);
      expect(
        tester.getSemantics(find.text('Only divide it')),
        isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
      );
      await app.systemBack();
      await app.systemBack();
      expect(await app.stored(), ['Onion 160', 'Oil 20']);
      expect(await app.storedPortions(), [1]);
      await takeWeek(app);
      await app.tapText('Cook more');
      await app.tapTwice(find.text('Go on'), find.text('Save'));
      expect(find.byType(SaveRecipePage), findsNothing);
      expect(find.byType(MealPage), findsOneWidget);
      expect(await app.stored(), ['Onion 3360', 'Oil 420']);
      expect(await app.storedPortions(), [21]);
    });

    testWidgets('a recipe for days stays one as long as the days are '
        'whole', (tester) async {
      final app = await openBowl(
        tester,
        division: (portions: 6, mealsPerDay: 3),
      );
      expect(find.text('2 days, 3 meals a day'), findsOneWidget);
      await app.setPortions(21);
      expect(find.text('7 days, 3 meals a day'), findsOneWidget);
      await app.setPortions(20);
      expect(find.textContaining('3 meals a day'), findsNothing);
      await app.setPortions(6);
      expect(find.text('2 days, 3 meals a day'), findsOneWidget);
    });
  });

  testWidgets('own foods and scanned products scale like the others', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start(openFoods: bowlFoods);
    final own = (await tester.runAsync(
      () => OwnFoodStore(
        app.store.real,
      ).add('Aunt’s sauce', Nutrients({Nutrient.calories: Amount.known(100)})),
    ))!;
    await storeRecipe(app, 'Sauce and biscuits', [
      (
        (
          foodSource: own.source,
          foodKey: own.key,
          foodName: own.name,
          per100Grams: own.per100Grams,
          grams: 80,
        ),
        null,
      ),
      (
        (
          foodSource: 'product',
          foodKey: '2900000000018',
          foodName: 'Oat biscuits',
          per100Grams: example.rice,
          grams: 25,
        ),
        const Entered(KitchenUnit.piece, KitchenCount.whole(2)),
      ),
    ]);
    await app.restart(openFoods: bowlFoods);
    await app.tapTab('Recipes');
    await app.tapText('Sauce and biscuits');
    // 80 + 87.5.
    expectTexts(tester, ['168']);
    await app.setPortions(21);
    expectTexts(tester, ['168', '1,680 g', '42 pieces', '1,838 kcal']);
    await app.tapText('Oat biscuits');
    await app.type('40');
    expectTexts(tester, ['40 pieces = 500 g']);
    await app.tapText('Take 40 pieces');
    await app.tapText('Save');
    await app.tapText('Instead of the old one');
    expect(await app.storedAmounts(), [
      'Aunt’s sauce: 1680.0 g = 1680.0 g',
      'Oat biscuits: 40.0 piece = 500.0 g',
    ]);
  });

  testWidgets('a portion that is logged is one of the recipe, whatever was '
      'looked at', (tester) async {
    final app = await openBowl(tester);
    await app.setPortions(21);
    await app.tapText('Oil');
    await app.type('8');
    await app.tapText('Take 8 tablespoons');
    await app.systemBack();
    await app.tapText('Don’t save');
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText('Rice bowl');
    await app.tapText('Add to my day');
    expect(find.byType(DayPage), findsOneWidget);
    expectTexts(tester, ['596']);
    expect(await app.storedAmounts(), bowl);
  });

  group('the number of portions', () {
    testWidgets('goes from 1 to 999, and a wrong one is told instead of going '
        'on with the one before', (tester) async {
      final app = await openBowl(tester);
      await app.tapLabel('Portions: less');
      expect(number(tester), '1');
      await app.setPortions(999);
      await app.tapLabel('Portions: more');
      expect(number(tester), '999');
      expectTexts(tester, ['119,880 g', '499½ pieces', '596']);
      await app.setPortions(21);
      for (final wrong in ['0', '1000', '1.5', '1,5', 'x']) {
        await app.type(wrong);
        expect(find.text('Any whole number from 1 to 999'), findsOneWidget);
        for (final button in ['I cooked it', 'Save', 'See all values', 'Oil']) {
          await app.tapText(button);
          expect(find.byType(RecipePage), findsOneWidget, reason: button);
          expect(number(tester), wrong, reason: button);
        }
      }
      // An empty field is no wrong number; the one before counts.
      await app.type('');
      await app.enter();
      expect(number(tester), '21');
      expectTexts(tester, shownFor21);
    });

    testWidgets('of a huge recipe: amounts that nobody can type are shown in '
        'grams', (tester) async {
      final app = await openBowl(
        tester,
        foods: [
          (
            food(11, 'Egg', example.rice, 10400),
            const Entered(KitchenUnit.piece, KitchenCount.whole(200)),
          ),
        ],
      );
      expectTexts(tester, ['200 pieces', '36,400']);
      await app.setPortions(999);
      expectTexts(tester, ['10,389,600 g', '36,400']);
      await app.tapText('Egg');
      await app.tapText('Keep 10,389,600 g');
      await app.tapText('Save');
      await app.tapText('Instead of the old one');
      expect(await app.storedAmounts(), ['Egg: 10389600.0 g = 10389600.0 g']);
    });

    testWidgets('does not move its buttons under the finger, also with an '
        'amount of the user’s', (tester) async {
      for (final (size, text) in [(pictureScreen, 1.0), (smallScreen, 2.0)]) {
        final app = await openBowl(tester, size: size, text: text);
        await app.setPortions(20);
        await app.tapText('Oil');
        await app.type('2');
        await app.tapText('Take 2 tablespoons');
        final more = find.bySemanticsLabel('Portions: more');
        await tester.ensureVisible(more);
        await tester.pumpAndSettle();
        final place = tester.getTopLeft(more);
        for (var i = 0; i < 3; i++) {
          await tester.pump(const Duration(milliseconds: 500));
          await tester.tap(more);
          await app.finish();
          expect(tester.getTopLeft(more), place, reason: '$size $i');
        }
        expect(number(tester), '23');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('from 1 to 2 does not move them either', (tester) async {
      final app = await openBowl(tester);
      final more = find.bySemanticsLabel('Portions: more');
      final place = tester.getTopLeft(more);
      await tester.tap(more);
      await app.finish();
      expect(number(tester), '2');
      expect(tester.getTopLeft(more), place);
    });
  });

  group('a recipe that is no longer what it was', () {
    testWidgets('deleted beside the page: nothing is stored, and the page says '
        'so', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Save');
      await tester.runAsync(() async {
        final recipes = RecipeStore(app.store.real);
        await recipes.delete((await recipes.readAll()).single.id);
      });
      await app.tapText('Instead of the old one');
      expect(find.byType(NotSavedNote), findsOneWidget);
      expect(await app.storedAmounts(), isEmpty);
      await app.systemBack();
      await app.systemBack();
      expect(tester.takeException(), isNull);
    });

    testWidgets('changed by the user: it is looked at anew', (tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Oil');
      await app.type('8');
      await app.tapText('Take 8 tablespoons');
      await app.setPortions(1);
      await app.tapText('Change');
      await app.tapText('Broccoli');
      await app.type('150');
      await app.systemBack();
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(number(tester), '1');
      await app.setPortions(21);
      expectTexts(tester, ['3,150 g', '21 tablespoons']);
      expect(find.text('Your amount'), findsNothing);
    });
  });

  testWidgets('21 spoons for 21 portions may become 22 without being asked for '
      'grams, but 220 are asked about', (tester) async {
    final app = await openBowl(tester);
    await app.setPortions(21);
    await app.tapText('Oil');
    await app.type('22');
    expect(find.textContaining('Did you mean'), findsNothing);
    await app.tapText('Keep 21 tablespoons');
    await app.tapText('Save');
    await app.tapText('Instead of the old one');
    await app.tapText('Change');
    await app.tapText('Oil');
    expect(find.textContaining('Did you mean'), findsNothing);
    await app.type('22');
    expect(find.textContaining('Did you mean'), findsNothing);
    await app.type('220');
    expect(find.textContaining('Did you mean 220 g?'), findsOneWidget);
  });

  testWidgets('a long name fits, and the suggestion keeps it whole', (
    tester,
  ) async {
    final long = '${'Soup ' * 19}Soups';
    final app = await openBowl(tester, name: long);
    await app.setPortions(21);
    await app.tapText('Save');
    await app.tapText('As a new recipe');
    await app.tapText('Save');
    expect(find.text('$long (21 portions)'), findsOneWidget);
  });

  testWidgets('what a screen reader says', (tester) async {
    final app = await openBowl(tester);
    await app.setPortions(21);
    expect(find.bySemanticsLabel('Portions: more'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^Portions')), findsWidgets);
    await app.tapText('Oil');
    await app.type('8');
    expect(
      tester.getSemantics(find.text('One portion then has')),
      isSemantics(isLiveRegion: true),
    );
  });

  group('thirds', () {
    testWidgets('of a piece are whole ones for 3, also in the pot', (
      tester,
    ) async {
      // What typing "1/3" stores.
      final app = await openBowl(
        tester,
        foods: [
          (
            food(11, 'Egg', example.rice, 17.316),
            Entered(KitchenUnit.piece, KitchenCount.of(0.333)!),
          ),
        ],
      );
      expectTexts(tester, ['about 1/3 piece']);
      await app.setPortions(21);
      expectTexts(tester, ['7 pieces']);
      await app.setPortions(3);
      expectTexts(tester, ['1 piece']);
      await app.tapText('I cooked it');
      await app.tapText('Count what’s left');
      expect(await pot(app), ['Egg: 1.0 piece = 52.0 g']);
      expect(await app.storedAmounts(), ['Egg: 0.333 piece = 17.316 g']);
    });

    testWidgets('of a recipe for 3 saved for 1 add up again', (tester) async {
      final app = await openBowl(
        tester,
        division: (portions: 3, mealsPerDay: null),
      );
      await app.setPortions(1);
      await app.tapText('Save');
      await app.tapText('Instead of the old one');
      expect(
        await app.storedAmounts(),
        contains('Broccoli: 33.333 g = 33.333 g'),
      );
      // Its own list says it as simply.
      expectTexts(tester, ['about 33 g', '40 g']);
      await app.setPortions(3);
      await app.tapText('Save');
      await app.tapText('Instead of the old one');
      expect(await app.storedAmounts(), bowl);
    });
  });

  testWidgets('odd amounts are said simply in the list, and exactly on their '
      'own page, whose field takes back what stands in it', (tester) async {
    for (final (language, grams, spoons, exact, pot) in [
      ('en', 'about 133 g', 'about 1 1/3 tablespoons', '133.3330', 'Oil'),
      ('de', 'etwa 133 g', 'etwa 1 1/3 Esslöffel', '133,3330', 'Öl'),
      ('pl', 'ok. 133 g', 'ok. 1 1/3 łyżki', '133,3330', 'Olej'),
    ]) {
      final app = await openBowl(
        tester,
        language: language,
        division: (portions: 3, mealsPerDay: null),
        foods: [
          (food(10, 'Broccoli', example.broccoli, 200), null),
          (
            food(4, 'Oil', example.oil, 27),
            const Entered(KitchenUnit.tablespoon, KitchenCount.whole(2)),
          ),
          (food(9, 'Chicken breast', example.chicken, 5), null),
        ],
      );
      await app.setPortions(2);
      expectTexts(tester, [grams, spoons, if (language == 'en') 'about 3.3 g']);
      expect(find.textContaining(RegExp('[.,]333')), findsNothing);
      expect(
        find.bySemanticsLabel(
          RegExp(RegExp.escape(grams).replaceAll(' ', r'\s')),
        ),
        findsWidgets,
      );
      for (final (name, typed) in [('Broccoli', exact), (pot, '1 1/3')]) {
        await app.tapText(name);
        expect(number(tester), typed);
        await app.type('8');
        await app.type(typed);
        // One button, and no question.
        final own = language == 'en' ? 'as in the recipe' : null;
        if (own != null) expectTexts(tester, [own]);
        expect(find.byType(AppNote), findsNothing);
        await app.systemBack();
        expect(find.byType(RecipePage), findsOneWidget);
        expectTexts(tester, [grams, spoons]);
      }
      if (language == 'de') {
        await app.tapText(pot);
        // A button begins with a capital, whatever comes first.
        expectTexts(tester, ['Etwa 1 1/3 Esslöffel behalten']);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('100 spoons of oil for 2 are asked about, and one tap makes them '
      'grams', (tester) async {
    final app = await openBowl(tester);
    await app.setPortions(2);
    await app.tapText('Oil');
    expect(find.textContaining('Did you mean'), findsNothing);
    await app.type('100');
    expect(find.textContaining('Did you mean 100 g?'), findsOneWidget);
    await app.tapText('Use 100 g');
    expect(find.textContaining('Did you mean'), findsNothing);
    expect(number(tester), '100');
    await app.tapText('Take 100 g');
    expectTexts(tester, ['100 g', 'Your amount']);
    // It is still in grams, and the way back to the spoons is there.
    await app.tapText('Oil');
    expect(number(tester), '100');
    await app.tapText('Back to 2 tablespoons');
    expectTexts(tester, ['2 tablespoons']);
  });

  testWidgets('without known calories nothing says "as in the recipe" about '
      'another amount', (tester) async {
    final app = await openBowl(
      tester,
      foods: [(food(6, 'Mystery jam', Nutrients({}), 30), null)],
    );
    await app.setPortions(21);
    await app.tapText('Mystery jam');
    expect(find.text('as in the recipe'), findsOneWidget);
    await app.type('5');
    expect(find.text('One portion then has'), findsOneWidget);
    expect(find.text('as in the recipe'), findsNothing);
    expect(find.textContaining('instead of'), findsNothing);
  });

  testWidgets('one button as long as both would do the same', (tester) async {
    final app = await openBowl(tester);
    await app.setPortions(2);
    await app.tapText('Oil');
    expect(find.text('Keep 2 tablespoons'), findsOneWidget);
    expect(find.text('Take 2 tablespoons'), findsNothing);
    await app.type('1');
    expect(find.text('Take 1 tablespoon'), findsOneWidget);
    expect(find.text('Keep 2 tablespoons'), findsOneWidget);
    await app.type('2');
    expect(find.text('Take 2 tablespoons'), findsNothing);
    await app.type('1');
    await app.tapText('Take 1 tablespoon');
    await app.tapText('Oil');
    expect(find.text('Take 1 tablespoon'), findsOneWidget);
    expect(find.text('Back to 2 tablespoons'), findsOneWidget);
  });

  group('leaving with a changed amount', () {
    Future<CookingTester> changed(WidgetTester tester) async {
      final app = await openBowl(tester);
      await app.setPortions(21);
      await app.tapText('Oil');
      await app.type('8');
      await app.tapText('Take 8 tablespoons');
      return app;
    }

    for (final (name, back) in [
      ('the arrow', (CookingTester app) => app.tapLabel('Back')),
      ('the phone', (CookingTester app) => app.systemBack()),
    ]) {
      testWidgets('by $name asks, and goes on or leaves', (tester) async {
        final app = await changed(tester);
        // Also when another number is looked at by then.
        await app.setPortions(3);
        await back(app);
        expect(find.byType(LeaveScaledPage), findsOneWidget);
        expectTexts(tester, [
          'You haven’t saved this yet',
          'You changed amounts for 21 portions. If you leave now, they are '
              'gone.',
        ]);
        await app.tapText('Go on cooking');
        expect(find.byType(RecipePage), findsOneWidget);
        await app.setPortions(21);
        expectTexts(tester, ['8 tablespoons']);
        await back(app);
        app.store.writes = 0;
        await app.tapText('Don’t save');
        expect(find.byType(RecipePage), findsNothing);
        expect(find.text('596 kcal per portion'), findsOneWidget);
        expect(app.store.writes, 0);
        expect(await app.storedAmounts(), bowl);
      });
    }

    testWidgets('can save it, for the number it is for', (tester) async {
      final app = await changed(tester);
      await app.setPortions(3);
      await app.systemBack();
      await app.tapText('Save');
      expect(find.text('Save for 21 portions'), findsOneWidget);
      await app.tapText('Instead of the old one');
      expect(
        await app.storedAmounts(),
        contains('Oil: 8.0 tablespoon = 108.0 g'),
      );
      // Nothing is left to ask about.
      await app.systemBack();
      expect(find.byType(LeaveScaledPage), findsNothing);
      expect(find.byType(RecipePage), findsNothing);
    });

    testWidgets('that was taken back asks nothing, nor does a number that was '
        'only looked at', (tester) async {
      final app = await changed(tester);
      await app.tapText('Oil');
      await app.tapText('Back to 21 tablespoons');
      await app.systemBack();
      expect(find.byType(LeaveScaledPage), findsNothing);
      expect(find.byType(RecipePage), findsNothing);
    });

    testWidgets('by a quick second tap answers nothing', (tester) async {
      final app = await changed(tester);
      await app.tapTwice(
        find.bySemanticsLabel('Back'),
        find.text('Don’t save'),
      );
      expect(find.byType(LeaveScaledPage), findsOneWidget);
    });
  });
}
