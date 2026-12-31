// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import 'cook_harness.dart';
import 'folder_harness.dart';

Nutrients ofCalories(double calories) =>
    Nutrients({Nutrient.calories: Amount.known(calories)});

/// Fills the store behind the pages. The app has to be started anew then.
extension FillSending on CookingTester {
  /// The recipes of the approved pictures, with the own foods in them.
  Future<void> fillPictured() async {
    await fillFolders({
      for (final MapEntry(:key, :value) in pictured.entries)
        key: {
          for (final it in value.entries)
            if (it.key != 'Overnight oats') it.key: it.value,
        },
    });
    final id = (await tester.runAsync(() async {
      final foods = OwnFoodStore(store.real);
      final powder = await foods.add('Protein powder', ofCalories(380));
      await UnitWeightStore(store.real)
          .set(powder, {KitchenUnit.tablespoon: 10});
      final basics = (await exampleFoods('en')).foods;
      final skyr = await foods.add(
        'Vanilla skyr',
        ofCalories(72),
        copyOf: basics['X000000'],
      );
      return _cook('Overnight oats', [(powder, 30), (skyr, 150)], 243);
    }))!;
    await tester.runAsync(() async {
      final folders = FolderStore(store.real);
      final all = await folders.readAll();
      await folders.move([
        id,
      ], all.singleWhere((it) => it.name == 'Meal prep').id);
    });
  }

  /// A recipe with a package and a corrected one, in no folder.
  Future<void> fillScanned() => tester.runAsync(() async {
    final products = ProductStore(store.real);
    final bar = await products.keep(
      '2900000000018',
      'Oat bar',
      ofCalories(400),
      isPer100Millilitres: false,
    );
    final drink = await products.keep(
      '2900000000025',
      'Oat drink',
      ofCalories(45),
      isPer100Millilitres: true,
    );
    final corrected = await OwnFoodStore(store.real).add(
      'Oat drink, mine',
      ofCalories(48),
      copyOf: drink,
      barcode: drink.barcode,
    );
    await _cook('Trifle', [(bar, 40), (corrected, 200)], 10);
  });

  /// One recipe of 100 g onion and 100 g of [food].
  Future<void> fillWith(String name, Food food, {double? finished}) async {
    final id = await _cook(name, [(food, 100)], 10);
    if (finished == null) return;
    await store.real.write(
      (change) => change.update(SyncedTable.recipe, id, {
        'finished_weight_g': finished,
        'meals_per_day': 2,
      }),
    );
  }

  /// One recipe for each of [names], each with an own food of its own.
  Future<void> fillMany(List<String> names, String folder) =>
      tester.runAsync(() async {
        final ids = <String>[];
        for (final name in names) {
          final food = await OwnFoodStore(store.real)
              .add('Food of $name', ofCalories(100));
          ids.add(await _cook(name, [(food, 100)], 10));
        }
        await FolderStore(store.real).make(folder, recipes: ids);
      });

  Future<String> _cook(
    String name,
    List<(Food, double)> its,
    double onion,
  ) async {
    final meals = OpenMealStore(store.real);
    final meal = await meals.start((
      foodSource: 'basic',
      foodKey: 'X000003',
      foodName: 'Onion',
      per100Grams: ofCalories(onion),
      grams: 100,
    ));
    for (final (food, grams) in its) {
      await meals.add(meal.id, (
        foodSource: food.source,
        foodKey: food.key,
        foodName: switch (food) {
          OwnFood(:final name) || Product(:final name) => name,
          _ => '',
        },
        per100Grams: food.per100Grams,
        grams: grams,
      ));
    }
    await RecipeStore(store.real).save(meal.id, name);
    return meal.id;
  }
}
