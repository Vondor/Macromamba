// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/screens/change_recipe_page.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/nutrients_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/recipes_page.dart';
import 'package:macromamba/screens/save_recipe_page.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// With the real store and a real file. The numbers are those of
/// docs/BUILD_PLAN.md section 6 or worked out beside the test.
void main() {
  setUpAll(loadFont);

  /// The texts of the page in front, from top to bottom.
  List<String> shownTexts(WidgetTester tester) => [
    for (final text in tester.widgetList<AppText>(find.byType(AppText)))
      text.text.replaceAll(RegExp('[\u00a0\u202f]'), ' '),
  ];
  List<String> names(WidgetTester tester) => [
    for (final row in tester.widgetList<AppRow>(find.byType(AppRow))) row.title,
  ];

  /// The number in the line "Portions".
  String portions(WidgetTester tester) =>
      tester.widget<StepperField>(find.byType(StepperField)).controller.text;
  Future<void> openRecipes(CookingTester app) => app.tapText('Recipes');

  /// From the first page to that of the recipe.
  Future<void> save(
    CookingTester app,
    String name, {
    Map<String, num> foods = chili,
    int portions = 4,
  }) async {
    await app.cook(foods);
    await app.setPortions(portions);
    await app.tapText('Save');
    await app.type(name);
    await app.tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
  }

  Future<void> toFirstPage(CookingTester app) async {
    while (find.byType(CookPage).evaluate().isEmpty) {
      await app.systemBack();
    }
  }

  group('a saved recipe', () {
    testWidgets('of real foods shows the same after a restart', (tester) async {
      final app = CookingTester(tester);
      final foods = (await tester.runAsync(
        () async => openFoodCatalogue('en'),
      ))!;
      await app.start(openFoods: (_) => foods);
      await app.tapLabel('Onion');
      // Whoever weighs the first food is asked for the grams of the next.
      await app.tapText('Grams');
      await app.type('163.7');
      await app.tapText('Put it in the pot');
      await app.tapText('Add a food');
      await app.tapText('Rapeseed oil');
      await app.type('12.35');
      await app.tapText('Put it in the pot');
      await app.setPortions(3);
      await app.tapText('Finished weight');
      await app.type('160.5');
      await app.tapText('Done');
      final shown = shownTexts(tester);
      expect(shown[1], 'One of 3 portions has');
      final numbers = shown.sublist(2, 9);

      await app.tapText('Save');
      expect(
        find.text(
          'The app remembers the ingredients, the amounts and the 3 portions. '
          'It also remembers the finished weight, 160.5 g.',
        ),
        findsOneWidget,
      );
      await app.type('Fried onions');
      await app.enter();
      expect(find.byType(RecipePage), findsOneWidget);
      final saved = shownTexts(tester);
      expect(saved[1], 'One portion has');
      expect(saved.sublist(2, 9), numbers);
      expect(portions(tester), '3');
      expect(saved, containsAllInOrder(['Fried onions', '163.7 g', '12.35 g']));
      expect(saved, contains(startsWith('160.5 g, ')));

      await app.restart(openFoods: (_) => foods);
      await openRecipes(app);
      expect(find.text('${numbers[0]} kcal per portion'), findsOneWidget);
      await app.tapText('Fried onions');
      expect(shownTexts(tester), saved);
    });

    testWidgets('is on the tab Recipes, and Cook is free again', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Chili con carne');
      expect(shownTexts(tester), [
        'Chili con carne',
        'One portion has',
        '628',
        'kcal',
        'The calories come from',
        'Carbs',
        '64 g',
        'Fat',
        '24 g',
        'Protein',
        '36 g',
        'Portions',
        'See all values',
        'In the pot',
        '2,512 kcal',
        for (final (food, grams, kcal) in [
          ('Minced beef', '500', '1,060'),
          ('Kidney beans', '255', '268'),
          ('Tomatoes, tin', '400', '84'),
          ('Onion', '160', '48'),
          ('Oil', '20', '177'),
          ('Rice, dry', '250', '875'),
        ]) ...[food, '$grams g', '$kcal kcal'],
        'Add a note',
        // Nothing of the steps to come: no comparison.
        'Change',
        'I cooked it',
      ]);
      await app.tapText('See all values');
      expect(find.byType(NutrientsPage), findsOneWidget);
      expect(find.text('628 kcal'), findsOneWidget);
      expect(find.text('Weigh the finished meal'), findsNothing);
      await app.systemBack();
      await app.tapLabel('More for this recipe');
      expect(shownTexts(tester), [
        'Chili con carne',
        'Rename',
        'Put in a folder',
        'Send to someone',
        'Make a copy',
        'Change the copy, keep the original',
        'Delete',
        'You can get it back for 4 weeks.',
      ]);
      await app.systemBack();
      await app.systemBack();
      expect(shownTexts(tester), [
        'Recipes',
        'Chili con carne',
        '628 kcal per portion',
        'Cook',
        'Recipes',
        'My day',
        'More',
      ]);
      await app.systemBack();
      expect(find.text('What are you cooking?'), findsOneWidget);
      expect(find.text('Go on with your meal'), findsNothing);
    });

    testWidgets('is made once by two quick taps, and not while the store '
        'fails', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Save');
      await app.type('Onions');
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Save');
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      expect(find.text('Onions'), findsOneWidget);
      app.store
        ..problem = null
        ..writes = 0
        ..slowly = Completer();
      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.tap(find.text('Save'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(SaveRecipePage), findsOneWidget);
      app.store.slowly!.complete();
      app.store.slowly = null;
      await app.finish();
      expect(app.store.writes, 1);
      expect(find.byType(RecipePage), findsOneWidget);
    });

    testWidgets('that is not wanted leaves the meal open', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Save');
      await app.tapText('Don’t save');
      await app.tapText('Go on with your meal');
      expect(find.text('Onion'), findsOneWidget);
      await toFirstPage(app);
      await openRecipes(app);
      expect(find.text('No recipes yet'), findsOneWidget);
    });

    testWidgets('begun on the tab Recipes is a meal on the tab Cook until '
        'then', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Oil': 20});
      await toFirstPage(app);
      await openRecipes(app);
      await app.tap(find.bySemanticsLabel('New recipe').first);
      // What is open is not replaced without a word (D-019).
      expect(find.text('Start a new meal'), findsOneWidget);
      await app.systemBack();
      expect(find.byType(RecipesPage), findsOneWidget);
      await app.tap(find.bySemanticsLabel('New recipe').first);
      await app.pick('Onion', 160);
      expect(find.text('Back to the meal before (1 food)'), findsOneWidget);
      await app.systemBack();
      expect(find.text('1 food, 48 kcal so far'), findsOneWidget);
    });
  });

  group('names', () {
    testWidgets('may be the same', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Soup', foods: {'Onion': 160}, portions: 1);
      await toFirstPage(app);
      await save(app, ' Soup ', foods: {'Rice, dry': 100}, portions: 1);
      await app.systemBack();
      expect(names(tester), ['Soup', 'Soup']);
      for (final (kcal, food) in [('48', 'Onion'), ('350', 'Rice, dry')]) {
        // Two with the same name say for how many they are.
        await app.tapText('1 portion\n$kcal kcal per portion');
        expect(find.text(food), findsOneWidget);
        await app.systemBack();
      }
      // Also when one is renamed.
      await app.tapText('Cook');
      await save(app, 'Stew', foods: {'Oil': 20}, portions: 1);
      await app.tapLabel('More for this recipe');
      await app.tapText('Rename');
      await app.type('Soup');
      await app.tapText('Save');
      await app.systemBack();
      expect(names(tester), ['Soup', 'Soup', 'Soup']);
    });

    testWidgets('that are empty get a plain suggestion', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Minced beef': 500});
      await app.tapText('Save');
      expect(
        find.text('Without a name, it will be called “Minced beef”.'),
        findsOneWidget,
      );
      await app.systemBack();
      for (final food in ['Onion', 'Oil']) {
        await app.tapText('Add a food');
        await app.pick(food, 20);
      }
      await app.tapText('Save');
      await app.type('x');
      expect(find.textContaining('Without a name'), findsNothing);
      await app.type('   ');
      expect(
        find.text(
          'Without a name, it will be called “Minced beef and 2 more”.',
        ),
        findsOneWidget,
      );
      await app.tapText('Save');
      expect(find.text('Minced beef and 2 more'), findsOneWidget);
    });

    testWidgets('can be changed, on every page at once', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Chili');
      await app.tapLabel('More for this recipe');
      await app.tapText('Rename');
      expect(find.widgetWithText(TextField, 'Chili'), findsOneWidget);
      await app.type('Something else');
      await app.tapText('Cancel');
      await app.tapText('Rename');
      await app.type('Chili for the weekend');
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('Chili for the weekend'), findsOneWidget);
      await app.systemBack();
      expect(names(tester), ['Chili for the weekend']);
      expect(find.text('628 kcal per portion'), findsOneWidget);
    });
  });

  testWidgets('a long name of a copy is not cut off by changing it', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    final long = 'Soup ' * 19 + 'Soups';
    expect(long, hasLength(100));
    await save(app, long, foods: {'Onion': 160});
    await app.tapLabel('More for this recipe');
    await app.tapText('Make a copy');
    await app.tapLabel('More for this recipe');
    await app.tapText('Rename');
    final other = '$long (Copy)';
    await app.type(other);
    await app.tapText('Save');
    expect(find.text(other), findsOneWidget);
    // It gets no longer than that.
    await app.tapLabel('More for this recipe');
    await app.tapText('Rename');
    await app.type('$other!');
    expect(find.widgetWithText(TextField, other), findsOneWidget);
  });

  testWidgets('a food with corrected values is a change, and the question says '
      'so', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await save(app, 'Onions', foods: {'Onion': 160}, portions: 1);
    // As if the food had other values when the recipe was made.
    await tester.runAsync(
      () => app.store.real.write((change) async {
        final rows = await change.select('SELECT id FROM recipe_ingredient');
        await change.update(
          SyncedTable.recipeIngredient,
          rows.single['id']! as String,
          {
            'nutrients': encodeAmounts(
              Nutrients({Nutrient.calories: Amount.known(100)}),
            ),
          },
        );
      }),
    );
    await app.restart();
    await openRecipes(app);
    expect(find.text('160 kcal per portion'), findsOneWidget);
    await app.tapText('Onions');
    await app.tapText('Change');
    await app.tapText('Onion');
    await app.tapText('Take it out');
    await app.tapText('Add a food');
    await app.pick('Onion', 160);
    await app.systemBack();
    expect(find.text('Keep your changes?'), findsOneWidget);
    expect(find.text('Other values: Onion'), findsOneWidget);
    expect(find.textContaining('Another amount'), findsNothing);
    await app.tapText('Go on cooking');
    await app.tapText('Save');
    expect(find.text('48'), findsOneWidget);
  });

  testWidgets('changing a copy leaves the original alone, and the other way '
      'round', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await save(app, 'Chili');
    await app.tapLabel('More for this recipe');
    await app.tapText('Make a copy');
    expect(find.text('Chili (copy)'), findsOneWidget);
    expect(find.text('628'), findsOneWidget);

    await app.tapText('Change');
    await app.tapText('Minced beef');
    await app.type('400');
    await app.tapText('Save');
    await app.tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
    expect(find.text('575'), findsOneWidget);
    await app.systemBack();
    expect(names(tester), ['Chili', 'Chili (copy)']);
    expect(find.text('628 kcal per portion'), findsOneWidget);
    expect(find.text('575 kcal per portion'), findsOneWidget);

    await app.tapText('Chili');
    expect(find.text('500 g'), findsOneWidget);
    await app.tapText('Change');
    await app.setPortions(5);
    await app.tapText('Save');
    expect(find.text('502'), findsOneWidget);
    await app.restart();
    await openRecipes(app);
    expect(find.text('502 kcal per portion'), findsOneWidget);
    expect(find.text('575 kcal per portion'), findsOneWidget);
  });

  group('leaving a changed recipe', () {
    Future<CookingTester> changed(WidgetTester tester) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Chili', foods: {'Minced beef': 500, 'Onion': 160});
      await app.tapText('Change');
      await app.tapText('Add a food');
      await app.pick('Kidney beans', 255);
      await app.tapText('Onion');
      await app.type('100');
      await app.tapText('Save');
      return app;
    }

    void expectQuestion() {
      expect(find.byType(KeepChangesPage), findsOneWidget);
      expect(find.text('Keep your changes?'), findsOneWidget);
      expect(find.text('Added: Kidney beans'), findsOneWidget);
      expect(find.text('Another amount: Onion'), findsOneWidget);
    }

    for (final (name, back) in [
      ('the arrow', (CookingTester app) => app.tapLabel('Back')),
      ('the phone', (CookingTester app) => app.systemBack()),
    ]) {
      testWidgets('with $name asks once: keep', (tester) async {
        final app = await changed(tester);
        await back(app);
        expectQuestion();
        await app.tapText('Keep them');
        expect(find.byType(RecipePage), findsOneWidget);
        expect(find.text('Kidney beans'), findsOneWidget);
        // (1060 + 30 + 267.75) / 4
        expect(find.text('339'), findsOneWidget);
        await back(app);
        expect(find.byType(RecipesPage), findsOneWidget);
        expect(find.text('339 kcal per portion'), findsOneWidget);
      });

      testWidgets('with $name asks once: forget', (tester) async {
        final app = await changed(tester);
        await back(app);
        expectQuestion();
        await app.tapText('Forget them');
        expect(find.byType(RecipePage), findsOneWidget);
        expect(find.text('Kidney beans'), findsNothing);
        expect(find.text('160 g'), findsOneWidget);
        await back(app);
        expect(find.byType(RecipesPage), findsOneWidget);
        expect(find.text('277 kcal per portion'), findsOneWidget);
        expect(find.text('Changes not saved yet'), findsNothing);
      });

      testWidgets('with $name: go on', (tester) async {
        final app = await changed(tester);
        await back(app);
        await app.tapText('Go on cooking');
        expect(find.byType(MealPage), findsOneWidget);
        expect(find.text('Kidney beans'), findsOneWidget);
        await back(app);
        await back(app);
        expect(find.byType(MealPage), findsOneWidget);
      });
    }

    testWidgets('without a change, or with all of it undone, asks nothing', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Chili', foods: {'Minced beef': 500, 'Onion': 160});
      await app.tapText('Change');
      await app.systemBack();
      expect(find.byType(RecipePage), findsOneWidget);
      await app.tapText('Change');
      await app.tapText('Onion');
      await app.tapText('Take it out');
      await app.tapText('Onion: taken out');
      await app.setPortions(5);
      await app.setPortions(4);
      await app.tapLabel('Back');
      expect(find.byType(RecipePage), findsOneWidget);
      // Not even an edit was made of it.
      expect(find.text('Change'), findsOneWidget);
    });

    testWidgets('cannot keep an empty one', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await save(app, 'Onions', foods: {'Onion': 160});
      await app.tapText('Change');
      await app.tapText('Onion');
      await app.tapText('Take it out');
      expect(find.text('Save'), findsNothing);
      await app.systemBack();
      expect(find.text('A recipe needs at least one food'), findsOneWidget);
      expect(find.text('Keep them'), findsNothing);
      await app.tapText('Forget them');
      expect(find.text('160 g'), findsOneWidget);
    });

    testWidgets('waits while the answer is stored, and says if it cannot be', (
      tester,
    ) async {
      final app = await changed(tester);
      app.store.problem = StoreProblem.other;
      await app.tapText('Save');
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Keep them');
      expect(find.byType(KeepChangesPage), findsOneWidget);
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store
        ..problem = null
        ..slowly = Completer();
      await tester.tap(find.text('Keep them'));
      await tester.pump();
      await tester.tap(find.text('Forget them'));
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(KeepChangesPage), findsOneWidget);
      app.store.slowly!.complete();
      app.store.slowly = null;
      await app.finish();
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('Kidney beans'), findsOneWidget);
    });

    testWidgets('killed in the middle, nothing is lost', (tester) async {
      final app = await changed(tester);
      await app.restart();
      expect(find.text('Go on with your meal'), findsNothing);
      await openRecipes(app);
      expect(
        find.text('277 kcal per portion\nChanges not saved yet'),
        findsOneWidget,
      );
      await app.tapText('Chili');
      expect(find.text('Kidney beans'), findsNothing);
      expect(find.textContaining('without your changes'), findsOneWidget);
      await app.tapText('Go on changing it');
      expect(find.text('Kidney beans'), findsOneWidget);
      expect(find.text('100 g'), findsOneWidget);
      await app.systemBack();
      expectQuestion();
      await app.tapText('Keep them');
      expect(find.text('339'), findsOneWidget);
      expect(find.textContaining('without your changes'), findsNothing);
    });
  });

  testWidgets('a number of portions that is none is not saved as another one', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start(size: smallScreen);
    await app.cook(chili);
    const wrong = 'Any whole number from 1 to 999';
    Future<void> saveWrong() async {
      await app.setPortions(4);
      await app.setPortions(1000);
      await app.tapText('Save');
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text(wrong).hitTestable(), findsOneWidget);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '1000');
      expect(field.focusNode!.hasFocus, isTrue);
    }

    await saveWrong();
    // Also from the end of the page, where the field is out of sight.
    await tester.ensureVisible(find.text('Rice, dry'));
    await tester.pumpAndSettle();
    expect(find.text(wrong).hitTestable(), findsNothing);
    await tester.tap(find.text('Save'));
    await app.finish();
    expect(find.text(wrong).hitTestable(), findsOneWidget);
    await app.setPortions(5);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
    expect(portions(tester), '5');
    // The same in a recipe that is being changed.
    await app.tapText('Change');
    await saveWrong();
    await app.setPortions(2);
    await app.tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
    expect(portions(tester), '2');
  });

  testWidgets('changing a recipe does not touch the open meal', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await save(app, 'Chili');
    await toFirstPage(app);
    await app.cook({'Oil': 20});
    await toFirstPage(app);
    await openRecipes(app);
    await app.tapText('Chili');
    await app.tapText('Change');
    expect(find.text('Chili'), findsOneWidget);
    expect(find.textContaining('Back to the meal before'), findsNothing);
    await app.tapText('Onion');
    await app.tapText('Take it out');
    await app.tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
    await toFirstPage(app);
    expect(find.text('1 food, 177 kcal so far'), findsOneWidget);
    expect(find.textContaining('Back to the meal before'), findsNothing);
  });

  testWidgets('a change that makes the weight wrong takes it away, and a '
      'corrected one brings it back', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160});
    await app.tapText('Finished weight');
    await app.type('150');
    await app.tapText('Done');
    await app.tapText('Save');
    await app.type('Fried');
    await app.tapText('Save');
    expect(find.text('150 g, 32 kcal per 100 g'), findsOneWidget);
    await app.tapText('Change');
    Future<void> change(String grams) async {
      await app.tapText('Onion');
      await app.type(grams);
      await app.tapText('Save');
    }

    await change('200');
    expect(find.text('Still 150 g'), findsOneWidget);
    await change('160');
    expect(find.text('Still 150 g'), findsNothing);
    expect(find.text('150 g, 32 kcal per 100 g'), findsOneWidget);
    await change('200');
    await app.systemBack();
    expect(find.text('The finished weight no longer counts'), findsOneWidget);
    await app.tapText('Keep them');
    expect(find.text('Finished weight'), findsNothing);
  });

  testWidgets('the list says unknown and at least, never 0', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await save(app, 'Jam', foods: {'Mystery jam': 100}, portions: 1);
    expect(find.text('unknown'), findsWidgets);
    await toFirstPage(app);
    await save(
      app,
      'Onions with jam',
      foods: {'Onion': 160, 'Mystery jam': 100},
      portions: 2,
    );
    await toFirstPage(app);
    await openRecipes(app);
    expect(
      shownTexts(tester),
      containsAllInOrder([
        'Jam',
        'Calories unknown',
        'Onions with jam',
        'at least 24 kcal per portion',
      ]),
    );
  });

  testWidgets('the list is sorted and searched by name, and read out', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    for (final name in ['Żurek', 'omelette', 'Onion soup', 'Onion tart']) {
      await save(app, name, foods: {'Onion': 160}, portions: 1);
      await toFirstPage(app);
    }
    await openRecipes(app);
    expect(names(tester), ['omelette', 'Onion soup', 'Onion tart', 'Żurek']);
    await app.type('ONION s');
    expect(names(tester), ['Onion soup']);
    expect(find.bySemanticsLabel('1 recipe found'), findsOneWidget);
    await app.type('zurek');
    expect(names(tester), ['Żurek']);
    expect(
      tester.getSemantics(find.text('Żurek')),
      isSemantics(
        label: 'Żurek\n48 kcal per portion',
        isButton: true,
        hasTapAction: true,
      ),
    );
    await app.type('cake');
    expect(names(tester), isEmpty);
    expect(find.text('Nothing found for “cake”'), findsOneWidget);
    await app.type('');
    expect(names(tester), hasLength(4));
    // What was typed is still there after looking at a recipe.
    await app.type('tart');
    await app.tapText('Onion tart');
    await app.systemBack();
    expect(names(tester), ['Onion tart']);
  });

  testWidgets('the tab works without the foods', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await save(app, 'Chili');
    await app.restart(openFoods: (_) async => throw StateError('made up'));
    await openRecipes(app);
    expect(find.text('628 kcal per portion'), findsOneWidget);
    await app.tapLabel('New recipe');
    expect(find.text('We can’t load the foods'), findsOneWidget);
  });
}
