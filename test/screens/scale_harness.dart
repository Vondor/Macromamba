// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Made up, like all foods of the tests. It says nothing about fibre.
final _egg = Nutrients({
  Nutrient.calories: Amount.known(140),
  Nutrient.protein: Amount.known(12.5),
  Nutrient.fat: Amount.known(9.5),
  Nutrient.carbohydrates: Amount.known(0.5),
});

/// The foods of the rice bowl, with weights for a piece of egg and spoons of
/// oil.
Future<FoodCatalogue> bowlFoods(String language) => exampleFoods(
  language,
  more: {
    'Chicken breast': example.chicken,
    'Broccoli': example.broccoli,
    'Egg': _egg,
  },
  weights: KitchenWeights.parse(
    [
      'macromamba-kitchen-weights\t1\t2\tmade up',
      'code\tunit\tgrams\torigin',
      'X000004\ttablespoon\t13.5\town',
      'X000011\tpiece\t52\town',
    ].join('\n'),
  ),
);

NewIngredient food(int code, String name, Nutrients values, double grams) => (
  foodSource: 'basic',
  foodKey: 'X${'$code'.padLeft(6, '0')}',
  foodName: name,
  per100Grams: values,
  grams: grams,
);

/// What a test puts into a recipe: a food, and how it was entered.
typedef Put = (NewIngredient, Entered?);

/// The recipe of step M3.9 in docs/BUILD_PLAN.md, with two more.
final List<Put> riceBowl = [
  (food(9, 'Chicken breast', example.chicken, 120), null),
  (food(5, 'Rice, dry', example.rice, 80), null),
  (food(10, 'Broccoli', example.broccoli, 100), null),
  (
    food(11, 'Egg', _egg, 26),
    const Entered(KitchenUnit.piece, KitchenCount.half),
  ),
  (
    food(4, 'Oil', example.oil, 13.5),
    const Entered(KitchenUnit.tablespoon, KitchenCount.one),
  ),
];

/// Stores a recipe beside the app and returns its id.
Future<String> storeRecipe(
  CookingTester app,
  String name,
  List<Put> foods, {
  Division division = (portions: 1, mealsPerDay: null),
  double? finishedGrams,
}) async => (await app.tester.runAsync(() async {
  final meals = OpenMealStore(app.store.real);
  var meal = await meals.start(foods.first.$1, entered: foods.first.$2);
  for (final (it, entered) in foods.skip(1)) {
    meal = await meals.add(meal.id, it, entered: entered);
  }
  await meals.setDivision(meal.id, division);
  if (finishedGrams != null) {
    await meals.setFinishedGrams(meal.id, finishedGrams);
  }
  await RecipeStore(app.store.real).save(meal.id, name);
  return meal.id;
}))!;

/// The app with the page of the rice bowl in front.
Future<CookingTester> openBowl(
  WidgetTester tester, {
  String name = 'Rice bowl',
  List<Put>? foods,
  Division division = (portions: 1, mealsPerDay: null),
  double? finishedGrams,
  Size size = pictureScreen,
  double text = 1,
  String language = 'en',
}) async {
  final app = CookingTester(tester);
  await app.start(openFoods: bowlFoods);
  await storeRecipe(
    app,
    name,
    foods ?? riceBowl,
    division: division,
    finishedGrams: finishedGrams,
  );
  await app.restart(
    openFoods: bowlFoods,
    size: size,
    text: text,
    language: language,
  );
  await app.tapTab(switch (language) {
    'de' => 'Rezepte',
    'pl' => 'Przepisy',
    _ => 'Recipes',
  });
  await app.tapText(name);
  return app;
}
