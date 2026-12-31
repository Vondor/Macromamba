// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/food_uses.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'store_helper.dart';

NewIngredient _new(String name, Nutrients food, double grams) => (
  foodSource: 'basic',
  foodKey: name.toUpperCase(),
  foodName: name,
  per100Grams: food,
  grams: grams,
);

final _beef = _new('beef', example.beef, 500);
final _onion = _new('onion', example.onion, 160);
final _oil = _new('oil', example.oil, 20);

void main() {
  late Directory folder;
  late AppDatabase db;
  late OpenMealStore meals;

  Future<void> open() async {
    db = await openStore(folder);
    meals = OpenMealStore(db);
  }

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-meal');
    await open();
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  List<String> shown(OpenMeal meal) => [
    '${meal.portions}',
    for (final it in meal.ingredients) '${it.foodName} ${it.grams}',
  ];

  /// What a new start of the app finds.
  Future<List<String>?> afterRestart() async {
    await db.close();
    await open();
    final meal = await meals.read();
    return meal == null ? null : shown(meal);
  }

  test('without a meal there is none', () async {
    expect(await meals.read(), isNull);
  });

  test('each change is there after a restart, and nothing else', () async {
    var meal = await meals.start(_beef);
    final id = meal.id;
    expect(shown(meal), ['1', 'beef 500.0']);
    expect(await afterRestart(), shown(meal));

    meal = await meals.add(id, _onion);
    meal = await meals.add(id, _oil, portions: 21);
    expect(shown(meal), ['21', 'beef 500.0', 'onion 160.0', 'oil 20.0']);
    expect(await afterRestart(), shown(meal));

    final [beef, onion, _] = meal.ingredients;
    meal = await meals.setGrams(id, onion.id, 0.125);
    expect(shown(meal), ['21', 'beef 500.0', 'onion 0.125', 'oil 20.0']);
    expect(await afterRestart(), shown(meal));

    meal = await meals.takeOut(id, beef.id);
    expect(shown(meal), ['21', 'onion 0.125', 'oil 20.0']);
    expect(await afterRestart(), shown(meal));

    // Something new comes behind all, and the old one back to its place.
    await meals.add(id, _new('rice', example.rice, 250));
    meal = await meals.putBack(id, beef.id);
    expect(shown(meal), [
      '21',
      'beef 500.0',
      'onion 0.125',
      'oil 20.0',
      'rice 250.0',
    ]);
    meal = await meals.setPortions(id, 999);
    expect(await afterRestart(), shown(meal));
  });

  test('a meal begun in a folder is in it, unless that one is gone', () async {
    final folders = FolderStore(db);
    final soups = await folders.make('Soups');
    final meal = await meals.start(_beef, folderId: soups);
    expect(meal.folderId, soups);
    // The time it was put there counts when data of two phones meet.
    final row = (await db.select(
      "SELECT folder_id, folder_set_at FROM recipe WHERE kind = 'draft'",
    )).single;
    expect(row['folder_id'], soups);
    expect(row['folder_set_at'], isNotNull);
    await meals.add(meal.id, _onion);
    await db.close();
    await open();
    expect((await meals.read())!.folderId, soups);
    await RecipeStore(db).save(meal.id, 'Soup');
    expect((await FolderStore(db).readAll()).single.recipes, 1);

    expect((await meals.start(_beef)).folderId, isNull);
    await FolderStore(db).delete(soups);
    expect((await meals.start(_beef, folderId: soups)).folderId, isNull);
    expect((await meals.start(_beef, folderId: 'x')).folderId, isNull);
  });

  group('the finished weight', () {
    Future<double?> stored() async {
      await db.close();
      await open();
      final row = (await db.select(
        'SELECT finished_weight_g FROM recipe WHERE deleted_at IS NULL',
      )).single;
      final weight = row['finished_weight_g'] as double?;
      expect((await meals.read())!.finishedGrams, weight);
      return weight;
    }

    test('stays until it is taken away', () async {
      final meal = await meals.start(_beef);
      expect(meal.finishedGrams, isNull);
      var weighed = await meals.setFinishedGrams(meal.id, 1900.5, portions: 4);
      expect(weighed.finishedGrams, 1900.5);
      expect(weighed.portions, 4);
      expect(weighed.withPortions(2).finishedGrams, 1900.5);
      expect(await stored(), 1900.5);
      weighed = await meals.setPortions(meal.id, 5);
      expect(weighed.finishedGrams, 1900.5);

      await meals.start(_onion);
      expect(await stored(), isNull);
      expect((await meals.readEarlier())!.finishedGrams, 1900.5);
      await meals.bringBack(meal.id);
      expect(await stored(), 1900.5);
      expect((await meals.setFinishedGrams(meal.id, null)).finishedGrams, null);
      expect(await stored(), isNull);
    });

    test('goes with every change of what is in the pot', () async {
      final meal = await meals.start(_beef);
      final beef = meal.ingredients.single.id;
      for (final change in [
        () => meals.add(meal.id, _onion),
        () => meals.setGrams(meal.id, beef, 400),
        () => meals.takeOut(meal.id, beef),
        () => meals.putBack(meal.id, beef),
      ]) {
        await meals.setFinishedGrams(meal.id, 1900);
        expect(await stored(), 1900);
        expect((await change()).finishedGrams, isNull);
        expect(await stored(), isNull);
      }
    });

    test('is never 0 or less', () async {
      final meal = await meals.start(_beef);
      for (final wrong in [0.0, -1.0, double.nan]) {
        await expectLater(
          meals.setFinishedGrams(meal.id, wrong),
          throwsA(anything),
        );
      }
      expect(await stored(), isNull);
    });
  });

  test('a meal whose foods were all taken out stays the open one', () async {
    final meal = await meals.start(_beef);
    final empty = await meals.takeOut(meal.id, meal.ingredients.single.id);
    expect(empty.total[Nutrient.calories], const Amount.unknown());
    expect(await afterRestart(), ['1']);
  });

  test('an unknown value and traces are read back as such', () async {
    await meals.start(
      _new(
        'tea',
        Nutrients({
          Nutrient.fat: const Amount.traces(),
          Nutrient.protein: Amount.atLeast(2),
        }),
        100,
      ),
    );
    await db.close();
    await open();
    final meal = (await meals.read())!;
    expect(meal.total[Nutrient.calories], const Amount.unknown());
    expect(meal.total[Nutrient.fat], const Amount.traces());
    expect(meal.total[Nutrient.protein], Amount.atLeast(2));
  });

  test('it is stored as docs/DATA_FORMAT.md says', () async {
    await meals.start(_onion);
    final recipe = (await db.select('SELECT * FROM recipe')).single;
    expect(recipe['kind'], 'draft');
    expect(recipe['portions'], 1);
    final row = (await db.select('SELECT * FROM recipe_ingredient')).single;
    expect(row, containsPair('recipe_id', recipe['id']));
    expect(row, containsPair('position', 0));
    expect(row, containsPair('food_source', 'basic'));
    expect(row, containsPair('food_key', 'ONION'));
    expect(row, containsPair('food_name', 'onion'));
    expect(row, containsPair('amount', 160.0));
    expect(row, containsPair('unit', 'g'));
    expect(row, containsPair('grams', 160.0));
    final nutrients = jsonDecode(row['nutrients']! as String) as Map;
    expect(nutrients['ENERCC'], 30);
  });

  test('a new meal puts the open one away, which can come back', () async {
    final first = await meals.start(_beef);
    final second = await meals.start(_onion, openPortions: 7);
    expect(await afterRestart(), ['1', 'onion 160.0']);

    expect(shown(await meals.bringBack(first.id)), ['7', 'beef 500.0']);
    expect(await afterRestart(), ['7', 'beef 500.0']);
    expect(shown(await meals.bringBack(second.id)), ['1', 'onion 160.0']);
    final open = await db.select(
      "SELECT id FROM recipe WHERE kind = 'draft' AND deleted_at IS NULL",
    );
    expect(open, hasLength(1));
  });

  test(
    'the way back leads to the newest meal put away that has foods',
    () async {
      expect(await meals.readEarlier(), isNull);
      final first = await meals.start(_beef);
      expect(await meals.readEarlier(), isNull);
      final second = await meals.start(_onion, openPortions: 7);
      expect(shown((await meals.readEarlier())!), ['7', 'beef 500.0']);

      // Emptied, and then put away as well: it hides nothing.
      await meals.takeOut(second.id, second.ingredients.single.id);
      expect((await meals.readEarlier())!.id, first.id);
      final third = await meals.start(_oil);
      expect((await meals.readEarlier())!.id, first.id);
      final fourth = await meals.start(_onion);
      expect((await meals.readEarlier())!.id, third.id);
      await db.close();
      await open();
      expect((await meals.readEarlier())!.id, third.id);

      await meals.bringBack(third.id);
      expect((await meals.readEarlier())!.id, fourth.id);
    },
  );

  test('neither a saved recipe nor an older version is a way back', () async {
    await db.write((change) async {
      for (final kind in ['saved', 'older']) {
        final id = await change.insert(SyncedTable.recipe, {
          'kind': kind,
          'portions': 4.0,
        });
        await change.insert(SyncedTable.recipeIngredient, {
          'recipe_id': id,
          'position': 0,
          'food_source': 'basic',
          'food_key': 'BEEF',
          'food_name': 'beef',
          'nutrients': '{}',
          'amount': 1.0,
          'unit': 'g',
          'grams': 1.0,
        });
        await change.delete(SyncedTable.recipe, id);
      }
    });
    expect(await meals.readEarlier(), isNull);
  });

  test('an ingredient of another meal is not changed', () async {
    final first = await meals.start(_beef);
    final second = await meals.start(_onion);
    final beef = first.ingredients.single.id;
    for (final change in [
      () => meals.setGrams(second.id, beef, 5, portions: 3),
      () => meals.takeOut(second.id, beef, portions: 3),
      () => meals.putBack(second.id, beef, portions: 3),
    ]) {
      await expectLater(change(), throwsA(isA<StoreException>()));
    }
    expect(await afterRestart(), ['1', 'onion 160.0']);
    expect(shown((await meals.readEarlier())!), ['1', 'beef 500.0']);
  });

  test('saved recipes are never opened or put away', () async {
    await db.write((change) async {
      for (final kind in ['saved', 'older']) {
        await change.insert(SyncedTable.recipe, {
          'kind': kind,
          'portions': 4.0,
        });
      }
    });
    expect(await meals.read(), isNull);
    await meals.start(_beef);
    final others = await db.select(
      "SELECT id FROM recipe WHERE kind <> 'draft' AND deleted_at IS NULL",
    );
    expect(others, hasLength(2));
  });

  test('a change that fails leaves nothing behind', () async {
    final meal = await meals.start(_beef);
    // No such ingredient: the portions before it are not stored either.
    await expectLater(
      meals.setGrams(meal.id, 'none', 5, portions: 9),
      throwsA(anything),
    );
    expect(await afterRestart(), ['1', 'beef 500.0']);
  });

  test('often used counts what is in the meal now', () async {
    Future<List<String>> uses() async =>
        [for (final use in await readFoodUses(db)) '${use.code} ${use.times}']
          ..sort();
    final meal = await meals.start(_beef);
    await meals.add(meal.id, _onion);
    expect(await uses(), ['BEEF 1', 'ONION 1']);
    await meals.takeOut(meal.id, meal.ingredients.single.id);
    expect(await uses(), ['ONION 1']);
    await meals.start(_oil);
    expect(await uses(), ['OIL 1']);
  });

  test('a meal for another number of portions: a portion stays the same, in '
      'any steps, and unknown stays unknown', () async {
    final meal = await meals.start(_beef);
    await meals.add(meal.id, (
      foodSource: 'basic',
      foodKey: 'JAM',
      foodName: 'jam',
      per100Grams: Nutrients({Nutrient.fat: Amount.known(10)}),
      grams: 33.3,
    ));
    final recipe = await meals.setFinishedGrams(meal.id, 600, portions: 4);
    OpenMeal of(int portions) =>
        recipe.scaledTo((portions: portions, mealsPerDay: null));
    for (final portions in [21, 999, 1, 3, 7]) {
      final other = of(portions);
      expect(other.portions, portions);
      expect(other.finishedGrams, isNull);
      expect(other.portion[Nutrient.calories], isA<AtLeastAmount>());
      for (final it in Nutrient.all) {
        final (before, after) = (recipe.portion[it], other.portion[it]);
        switch ((before, after)) {
          case (KnownAmount(:final value), KnownAmount(value: final now)):
            expect(now, closeTo(value, 0.01), reason: '$portions ${it.code}');
          case (AtLeastAmount(:final value), AtLeastAmount(value: final now)):
            expect(now, closeTo(value, 0.01), reason: '$portions ${it.code}');
          default:
            expect(after, before, reason: '$portions ${it.code}');
        }
      }
    }
    expect(of(4).ingredients.map((it) => it.grams), [500, 33.3]);
    expect(of(4).finishedGrams, 600);
  });
}
