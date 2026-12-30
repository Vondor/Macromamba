// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_meal.dart';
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
