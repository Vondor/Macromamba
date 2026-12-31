// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';

/// The app with the chicken with rice of docs/BUILD_PLAN.md section 6 as a
/// recipe called [name], for [days] days and [mealsPerDay] meals a day.
Future<CookingTester> startWithPrep(
  WidgetTester tester, {
  String name = 'Chicken with rice',
  int days = 7,
  int mealsPerDay = 3,
  Size size = pictureScreen,
  double text = 1,
  String language = 'en',
}) async {
  final app = CookingTester(tester);
  await app.start();
  await tester.runAsync(() async {
    final meals = OpenMealStore(app.store.real);
    NewIngredient basic(int code, String name, Nutrients food, double grams) =>
        (
          foodSource: 'basic',
          foodKey: 'X${'$code'.padLeft(6, '0')}',
          foodName: name,
          per100Grams: food,
          grams: grams,
        );
    var meal = await meals.start(basic(9, 'Chicken', example.chicken, 2000));
    for (final it in [
      basic(5, 'Rice, dry', example.rice, 1200),
      basic(10, 'Broccoli', example.broccoli, 1500),
      basic(4, 'Oil', example.oil, 60),
    ]) {
      meal = await meals.add(meal.id, it);
    }
    await meals.setDivision(meal.id, (
      portions: days * mealsPerDay,
      mealsPerDay: mealsPerDay,
    ));
    await RecipeStore(app.store.real).save(meal.id, name);
  });
  await app.restart(size: size, text: text, language: language);
  return app;
}

/// The app with the chicken with rice of [startWithPrep] cooked as [pots]: how
/// many portions each name had, the oldest first.
Future<CookingTester> startWithPots(
  WidgetTester tester,
  Map<String, int> pots, {
  Size size = pictureScreen,
  double text = 1,
  String language = 'en',
}) async {
  final app = await startWithPrep(tester);
  await tester.runAsync(() async {
    final db = app.store.real;
    final recipe = (await RecipeStore(db).readAll()).single.id;
    final meal = (await RecipeStore(db).read(recipe)).meal;
    final today = DateTime.now();
    for (final (i, MapEntry(key: name, value: portions))
        in pots.entries.indexed) {
      await PotStore(db).cook((
        recipeId: recipe,
        name: name,
        meal: meal,
        division: (portions: portions, mealsPerDay: null),
        cookedOn: DateTime(
          today.year,
          today.month,
          today.day - pots.length + i,
        ),
      ));
    }
  });
  await app.restart(size: size, text: text, language: language);
  return app;
}
