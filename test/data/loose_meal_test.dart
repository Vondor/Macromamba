// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/cooking.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'store_helper.dart';

/// The loose meal must follow the same rules as the stored one, so everything
/// is done to both, through [Cooking] as the pages do it.
void main() {
  late Directory folder;
  late AppDatabase db;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-loose');
    db = await openStore(folder);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  NewIngredient basic(String name, Nutrients values, double grams) => (
    foodSource: 'basic',
    foodKey: name,
    foodName: name,
    per100Grams: values,
    grams: grams,
  );

  test(
    'a loose meal does what a stored one does, and stores nothing',
    () async {
      final foods = OwnFoodStore(db);
      final sauce = await foods.add(
        'Sauce',
        Nutrients({Nutrient.calories: Amount.known(100)}),
      );
      final stored = Cooking(db);
      await stored.load();
      await stored.start(basic('Beef', example.beef, 500));
      await stored.add(basic('Rice', example.rice, 250));
      await stored.add((
        foodSource: sauce.source,
        foodKey: sauce.key,
        foodName: sauce.name,
        per100Grams: sauce.per100Grams,
        grams: 80,
      ));
      await stored.setFinishedGrams(700);
      final both = [stored, Cooking.loose(stored.meal!)];

      List<Object?> shown(Cooking cooking) => [
        cooking.meal!.portions,
        cooking.meal!.mealsPerDay,
        cooking.meal!.finishedGrams,
        cooking.outdatedGrams,
        for (final it in cooking.meal!.ingredients)
          '${it.foodName} ${it.grams} '
              '${it.ingredient.per100Grams[Nutrient.calories]}',
        'out',
        for (final it in cooking.takenOut) it.foodName,
      ];
      Future<void> inBoth(
        String what,
        Future<void> Function(Cooking cooking) change,
      ) async {
        for (final cooking in both) {
          await change(cooking);
        }
        expect(shown(both.last), shown(both.first), reason: what);
      }

      OpenIngredient first(Cooking it) => it.meal!.ingredients.first;

      await inBoth(
        'division',
        (it) => it.setDivision((portions: 6, mealsPerDay: 2)),
      );
      await inBoth('grams', (it) => it.setGrams(first(it), 450));
      expect(both.last.outdatedGrams, 700);
      await inBoth('the same again', (it) => it.setGrams(first(it), 500));
      expect(both.last.meal!.finishedGrams, 700);
      await inBoth('more', (it) => it.cookFor((portions: 21, mealsPerDay: 3)));
      expect(both.last.meal!.ingredients.first.grams, 1750);
      expect(both.last.meal!.finishedGrams, isNull);
      await inBoth(
        'as before',
        (it) => it.cookFor((portions: 6, mealsPerDay: 2)),
      );
      expect(both.last.meal!.ingredients.first.grams, 500);
      expect(both.last.meal!.finishedGrams, 700);
      await inBoth('out', (it) => it.takeOut(first(it)));
      await inBoth('add', (it) => it.add(basic('Oil', example.oil, 20)));
      await inBoth('back', (it) => it.putBack(it.takenOut.single));
      expect(both.last.meal!.ingredients.first.foodName, 'Beef');
      await inBoth('weigh', (it) => it.setFinishedGrams(650));
      await inBoth('portions', (it) => it.setPortions(5));
      await inBoth('no weight', (it) => it.setFinishedGrams(null));
      await inBoth(
        'another food',
        (it) => it.setFood(first(it), sauce, 'My sauce'),
      );
      final changed = await foods.change(
        sauce,
        'Hot sauce',
        Nutrients({Nutrient.calories: Amount.known(120)}),
      );
      await inBoth('a changed food', (it) => it.foodChanged(changed));
      expect(shown(both.last).toString(), contains('Hot sauce 80'));
      await inBoth('all out', (it) async {
        for (final one in it.meal!.ingredients) {
          await it.takeOut(one);
        }
      });
      expect(both.last.meal!.ingredients, isEmpty);

      // Only what was done to the stored one is stored.
      expect(await db.select('SELECT id FROM recipe'), hasLength(1));
    },
  );
}
