// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/pot.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// A made-up dish. What is null is unknown.
Nutrients dish(num? calories, [num? carbs, num? fat, num? protein]) =>
    Nutrients({
      for (final (nutrient, value) in [
        (Nutrient.calories, calories),
        (Nutrient.carbohydrates, carbs),
        (Nutrient.fat, fat),
        (Nutrient.protein, protein),
      ])
        if (value != null) nutrient: Amount.known(value.toDouble()),
    });

/// So much of a single food was eaten.
Future<void> eatFood(
  AppDatabase db,
  String name,
  Nutrients values,
  String day,
  String time,
) => DayStore(db).add(
  Eaten.food(
    source: 'basic',
    key: name.toUpperCase(),
    name: name,
    per100Grams: values,
    grams: 100,
  ),
  (day: day, time: time),
);

/// The app on Thursday, 31 December 2026, at 13:00, with the days of the
/// pictures of steps M5.4 and M5.10: chicken with rice, 14 portions cooked on
/// Sunday, and the recipes that were eaten on the days before.
Future<CookingTester> startOnThursday(
  WidgetTester tester, {
  DateTime Function()? now,
  Size size = pictureScreen,
  double text = 1,
  String language = 'en',
  Future<void> Function(AppDatabase db)? prepare,
}) async {
  final app = CookingTester(tester)
    ..now = now ?? () => DateTime(2026, 12, 31, 13);
  await app.start();
  await tester.runAsync(() async {
    final db = app.store.real;
    Future<OpenMeal> save(String name, Nutrients portion, int portions) async {
      final meals = OpenMealStore(db);
      final meal = await meals.start((
        foodSource: 'basic',
        foodKey: name.toUpperCase(),
        foodName: name,
        per100Grams: portion,
        grams: 100.0 * portions,
      ));
      await meals.setDivision(meal.id, (portions: portions, mealsPerDay: null));
      await RecipeStore(db).save(meal.id, name);
      return (await RecipeStore(db).read(meal.id)).meal;
    }

    final skyr = await save('Skyr with banana', dish(238, 32, 1, 23), 1);
    final soup = await save('Potato soup', dish(310, 42, 12, 7), 2);
    final lasagne = await save('Lasagne', dish(640, 54, 31, 34), 4);
    final chicken = await save('Chicken with rice', dish(524, 59, 13, 43), 14);
    final chili = await save('Chili con carne', dish(628, 64, 23, 37), 4);
    Future<void> eat(String name, OpenMeal meal, num portions, DayTime at) =>
        DayStore(db).add(Eaten.recipe(name, meal).inPortions(portions), at);
    Future<void> cook(String name, OpenMeal meal, int day) =>
        PotStore(db).cook((
          recipeId: meal.id,
          name: name,
          meal: meal,
          division: (portions: meal.portions, mealsPerDay: null),
          cookedOn: DateTime(2026, 12, day),
        ));
    await cook('Chicken with rice', chicken, 27);
    await cook('Chili con carne', chili, 31);
    final [thePot, theChili] = await PotStore(db).readAll();
    await eat('Lasagne', lasagne, 1, (day: '2026-12-26', time: '19:15'));
    await eat('Skyr with banana', skyr, 1, (day: '2026-12-30', time: '08:05'));
    await PotStore(db).take(
      thePot.id,
      PotChangeKind.eaten,
      Portions.one,
      at: (day: '2026-12-30', time: '12:30'),
    );
    await eat('Potato soup', soup, 1.5, (day: '2026-12-30', time: '18:40'));
    await eat('Skyr with banana', skyr, 1, (day: '2026-12-31', time: '08:10'));
    await PotStore(db).take(
      theChili.id,
      PotChangeKind.eaten,
      Portions.one,
      at: (day: '2026-12-31', time: '12:45'),
    );
    await prepare?.call(db);
  });
  await app.restart(size: size, text: text, language: language);
  return app;
}
