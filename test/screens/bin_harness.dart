// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../data/store_helper.dart';
import 'cook_harness.dart';

/// Fills the bin behind the pages. The app has to be started anew then.
extension FillBin on CookingTester {
  NewIngredient _some(String key, String name, double grams) => (
    foodSource: 'basic',
    foodKey: key,
    foodName: name,
    per100Grams: Nutrients({Nutrient.calories: Amount.known(100)}),
    grams: grams,
  );

  /// Two recipes, one food and an unfinished meal, deleted so many days ago.
  Future<void> fillBin({
    String recipe = 'Tuna salad',
    String food = 'Old muesli',
  }) async {
    await tester.runAsync(() async {
      final meals = OpenMealStore(store.real);
      final recipes = RecipeStore(store.real);
      final foods = OwnFoodStore(store.real);
      Future<String> cook(String name) async {
        final meal = await meals.start(_some('X000003', 'Onion', 160));
        await meals.setFinishedGrams(meal.id, 150, portions: 2);
        await recipes.save(meal.id, name);
        return meal.id;
      }

      final gone = {await cook(recipe): 1, await cook('Cheesecake'): 16};
      for (final id in gone.keys) {
        await recipes.delete(id);
      }
      final muesli = await foods.add(food, Nutrients(const {}));
      await foods.delete(muesli);
      final meal = await meals.start(_some('X000000', 'Minced beef', 500));
      await meals.add(meal.id, _some('X000003', 'Onion', 160));
      await meals.start(_some('X000004', 'Oil', 20));
      for (final MapEntry(key: id, value: days) in {
        ...gone,
        muesli.id: 25,
        meal.id: 28,
      }.entries) {
        await _date(id, DateTime.now().subtract(Duration(days: days)));
      }
    });
  }

  Future<void> _date(String id, DateTime deleted) async {
    final db = await databaseFactoryFfi.openDatabase(
      storeFile(folder).path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    for (final table in ['recipe', 'food']) {
      await db.update(
        table,
        {'deleted_at': deleted.millisecondsSinceEpoch},
        where: 'id = ?',
        whereArgs: [id],
      );
    }
    await db.close();
  }
}
