// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/own_foods.dart';
import 'package:macromamba/app/unit_weights.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/food_uses.dart';
import 'package:macromamba/data/loose_meal.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../screens/cook_harness.dart' show kitchenFoods;
import 'data_file_test.dart' show throwsFile;
import 'store_helper.dart';

/// The user's own weights of pieces and spoons, and amounts entered in units,
/// with the real store in a real file (step M3.2).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<AppDatabase> openPhone() async {
    final folder = Directory.systemTemp.createTempSync('mm-unit-weights');
    final store = await openStore(folder);
    addTearDown(() async {
      await store.close();
      folder.deleteSync(recursive: true);
    });
    return store;
  }

  NewIngredient basic(String key, double grams) => (
    foodSource: 'basic',
    foodKey: key,
    foodName: 'Food $key',
    per100Grams: example.onion,
    grams: grams,
  );
  NewIngredient of(OwnFood food, double grams) => (
    foodSource: food.source,
    foodKey: food.key,
    foodName: food.name,
    per100Grams: food.per100Grams,
    grams: grams,
  );
  const onion = 'X000003';
  const oil = 'X000004';

  Entered pieces(num count) =>
      Entered(KitchenUnit.piece, KitchenCount.of(count)!);

  /// A saved recipe of what [its] says.
  Future<String> cook(
    AppDatabase store,
    String name,
    List<(NewIngredient, Entered?)> its,
  ) async {
    final meals = OpenMealStore(store);
    var meal = await meals.start(its.first.$1, entered: its.first.$2);
    for (final (it, entered) in its.skip(1)) {
      meal = await meals.add(meal.id, it, entered: entered);
    }
    await RecipeStore(store).save(meal.id, name);
    return meal.id;
  }

  Future<List<String>> weightsOf(AppDatabase store) async => [
    for (final it in await UnitWeightStore(store).readAll())
      '${it.code} ${it.unit.name} ${it.grams}',
  ]..sort();

  Future<List<Object?>> rows(AppDatabase store) async => [
    for (final row in await store.select(
      'SELECT name, amount, unit, i.grams FROM recipe_ingredient i '
      'JOIN recipe r ON r.id = i.recipe_id ORDER BY name, position',
    ))
      row.values.toList(),
  ];

  test('a weight is given, changed, taken away and given again', () async {
    final store = await openPhone();
    final foods = await kitchenFoods('en');
    final food = foods.foods[onion]!;
    final own = OwnFoods(store);
    await own.load();
    Map<KitchenUnit, UnitWeight> its() => own.weights.of(foods, onion);
    expect(its()[KitchenUnit.piece], (
      grams: 80.0,
      origin: WeightOrigin.estimate,
    ));
    for (final grams in [100.0, 95.5]) {
      await own.weights.set(food, {KitchenUnit.piece: grams});
      expect(its()[KitchenUnit.piece], (
        grams: grams,
        origin: WeightOrigin.own,
      ));
      expect(await weightsOf(store), ['$onion piece $grams']);
    }
    await own.weights.set(food, {KitchenUnit.piece: null, KitchenUnit.pack: 9});
    expect(its()[KitchenUnit.piece]!.grams, 80);
    expect(await weightsOf(store), ['$onion pack 9.0']);
    await own.weights.set(food, {KitchenUnit.piece: 70});
    await own.weights.load();
    expect(its()[KitchenUnit.piece]!.grams, 70);
    // No other food has it.
    expect(own.weights.ownOf(oil), isEmpty);
  });

  test('a copy, also one of a copy, is as heavy as its food, until it has a '
      'weight of its own', () async {
    final store = await openPhone();
    final foods = await kitchenFoods('en');
    final own = OwnFoods(store);
    await own.load();
    final copy = await own.add('My oil', example.oil, copyOf: foods.foods[oil]);
    final second = await own.add('My other oil', example.oil, copyOf: copy);
    double spoon(Food food) =>
        own.weights.of(foods, food.code)[KitchenUnit.tablespoon]!.grams;
    expect(spoon(second), 13.5);
    await own.weights.set(foods.foods[oil]!, {KitchenUnit.tablespoon: 12});
    expect(spoon(second), 12);
    await own.weights.set(copy, {KitchenUnit.tablespoon: 11});
    expect(
      [spoon(copy), spoon(second), spoon(foods.foods[oil]!)],
      [11, 11, 12],
    );
    // One that was typed in has none.
    final typed = await own.add('Broth', example.oil);
    expect(own.weights.of(foods, typed.code), isEmpty);
  });

  test('the weights of a food in the bin come back with it, and go with it '
      'for good', () async {
    final store = await openPhone();
    final own = OwnFoodStore(store);
    final weights = UnitWeightStore(store);
    final bread = await own.add('Bread', example.rice);
    final cake = await own.add('Cake', example.rice);
    await weights.set(bread, {KitchenUnit.slice: 45});
    await weights.set(cake, {KitchenUnit.slice: 90});
    await own.delete(bread);
    await own.restore(bread);
    expect(await weightsOf(store), hasLength(2));
    await own.delete(bread);
    await store.write((change) => change.emptyBin());
    expect(await weightsOf(store), ['${cake.code} slice 90.0']);
    expect(
      await store.select(
        "SELECT id FROM erased WHERE table_name = 'unit_weight'",
      ),
      hasLength(1),
    );
  });

  test('a page opens as its food was entered last, or as somebody enters most '
      'foods', () async {
    final store = await openPhone();
    expect((await readEntryHabits(store)).weighsMostly, isFalse);
    await cook(store, 'One', [
      (basic(onion, 160), pieces(2)),
      (basic(oil, 20), null),
      (basic('X000001', 1), null),
    ]);
    var habits = await readEntryHabits(store);
    expect(habits.weighsMostly, isTrue);
    expect(habits.last, {onion: KitchenUnit.piece, oil: null, 'X000001': null});
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await cook(store, 'Two', [
      (basic(oil, 27), Entered(KitchenUnit.tablespoon, KitchenCount.of(2)!)),
      (basic('X000001', 1), const Entered.some()),
    ]);
    habits = await readEntryHabits(store);
    expect(habits.weighsMostly, isFalse);
    expect(habits.last[oil], KitchenUnit.tablespoon);
    expect(habits.last['X000001'], KitchenUnit.some);
  });

  test('a changed recipe keeps units, and one that differs in the unit only '
      'has changed', () async {
    final store = await openPhone();
    final recipes = RecipeStore(store);
    final id = await cook(store, 'Soup', [(basic(onion, 160), pieces(2))]);
    final (recipe: _, :draft) = await recipes.change(id);
    expect(draft.ingredients.single.entered, pieces(2));
    await OpenMealStore(store)
        .setGrams(draft.id, draft.ingredients.single.id, 160);
    await recipes.keep(draft.id);
    final now = (await recipes.read(id)).meal.ingredients.single;
    expect((now.grams, now.entered), (160, null));
  });

  test('a pot changed for this once has its own units', () async {
    final store = await openPhone();
    final id = await cook(store, 'Soup', [(basic(onion, 160), pieces(2))]);
    final recipe = (await RecipeStore(store).read(id)).meal;
    final loose = LooseMealStore(recipe);
    var meal = await loose.add(
      recipe.id,
      basic(oil, 20),
      entered: const Entered.some(),
    );
    meal = await loose.setGrams(
      recipe.id,
      meal.ingredients.first.id,
      40,
      entered: pieces(0.5),
    );
    expect(
      [for (final it in meal.ingredients) it.entered],
      [pieces(0.5), const Entered.some()],
    );
    expect(
      (await RecipeStore(store).read(id)).meal.ingredients.single.grams,
      160,
    );
  });

  group('the file for moving data', () {
    Future<List<int>> save(AppDatabase store) async => encodeDataFile(
      await DataFileStore(store).readAll(today: DateTime(2026, 12, 27)),
    );
    Map<String, Object?> json(List<int> bytes) =>
        jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    Future<AddedData> read(AppDatabase store, List<int> bytes) =>
        DataFileStore(store)
            .add(decodeDataFile(utf8.encode(utf8.decode(bytes))));

    /// Units, "some", grams, and weights of a basic and an own food.
    Future<(AppDatabase, OwnFood)> filled() async {
      final store = await openPhone();
      final bread = await OwnFoodStore(store).add('Bread', example.rice);
      await cook(store, 'Soup', [
        (basic(onion, 26.667), pieces(0.333)),
        (basic(oil, 35), const Entered.some()),
        (basic('X000005', 250), null),
        (of(bread, 90), Entered(KitchenUnit.slice, KitchenCount.of(2)!)),
      ]);
      final weights = UnitWeightStore(store);
      await weights.set(bread, {KitchenUnit.slice: 45});
      await weights.set((await kitchenFoods('en')).foods[oil]!, {
        KitchenUnit.tablespoon: 12,
      });
      return (store, bread);
    }

    test('takes units and own weights along, to the last digit', () async {
      final (old, bread) = await filled();
      final bytes = await save(old);
      expect(json(bytes)['version'], 2);
      final phone = await openPhone();
      final added = await read(phone, bytes);
      expect(added.added, (recipes: 1, foods: 1));
      expect(added.weights, 2);
      expect(await rows(phone), await rows(old));
      expect(await rows(phone), [
        ['Soup', 0.333, 'piece', 26.667],
        ['Soup', null, 'some', 35.0],
        ['Soup', 250.0, 'g', 250.0],
        ['Soup', 2.0, 'slice', 90.0],
      ]);
      expect(await weightsOf(phone), [
        '$oil tablespoon 12.0',
        '${bread.code} slice 45.0',
      ]);
      expect(await save(phone), bytes);
      final again = await read(phone, bytes);
      expect(again.added, (recipes: 0, foods: 0));
      expect(again.weights, 0);
    });

    test('has the form that the first version reads as long as there are only '
        'grams', () async {
      final store = await openPhone();
      final bread = await OwnFoodStore(store).add('Bread', example.rice);
      await cook(store, 'Soup', [(basic(onion, 160), null)]);
      final file = json(await save(store));
      expect(file['version'], 1);
      expect(file.keys, isNot(contains('unit_weights')));
      // One weight, or one unit, makes the difference.
      await UnitWeightStore(store).set(bread, {KitchenUnit.slice: 45});
      expect(json(await save(store))['version'], 2);
      await UnitWeightStore(store).set(bread, {KitchenUnit.slice: null});
      expect(json(await save(store))['version'], 1);
      await cook(store, 'Two', [(basic(onion, 80), pieces(1))]);
      expect(json(await save(store))['version'], 2);
    });

    test('changes no weight of the phone, nor one that was taken away '
        'there', () async {
      final (old, _) = await filled();
      final phone = await openPhone();
      final food = (await kitchenFoods('en')).foods[oil]!;
      final weights = UnitWeightStore(phone);
      await weights.set(food, {KitchenUnit.tablespoon: 14});
      expect((await read(phone, await save(old))).weights, 1);
      expect(await weightsOf(phone), contains('$oil tablespoon 14.0'));

      final third = await openPhone();
      await UnitWeightStore(third).set(food, {KitchenUnit.tablespoon: 14});
      await UnitWeightStore(third).set(food, {KitchenUnit.tablespoon: null});
      expect((await read(third, await save(old))).weights, 1);
      expect(await weightsOf(third), isNot(contains(startsWith(oil))));
    });

    test('gives the weight to the food that was added under another '
        'id', () async {
      final (old, bread) = await filled();
      final phone = await openPhone();
      final bytes = await save(old);
      await read(phone, bytes);
      // The food with that id is another one here since.
      await OwnFoodStore(phone).change(bread, 'Bread', example.oil);
      expect((await read(phone, bytes)).weights, 1);
      final other = (await OwnFoodStore(
        phone,
      ).readAll()).singleWhere((it) => it.id != bread.id);
      expect(await weightsOf(phone), contains('${other.code} slice 45.0'));
    });

    test('leaves out the weights of foods that are not in it', () async {
      final (old, bread) = await filled();
      await OwnFoodStore(old).delete(bread);
      final file = json(await save(old));
      expect(file['unit_weights'], hasLength(1));
    });

    test('is refused with a wrong unit, amount or weight', () async {
      final (old, _) = await filled();
      final good = await save(old);
      final phone = await openPhone();
      Map<String, Object?> weight(Map<String, Object?> file) =>
          (file['unit_weights']! as List).first as Map<String, Object?>;
      Map<String, Object?> part(Map<String, Object?> file, int i) =>
          (((file['recipes']! as List).single as Map)['ingredients']!
                  as List)[i]
              as Map<String, Object?>;
      final wrong = <(String, void Function(Map<String, Object?> file))>[
        ('no weights', (it) => it.remove('unit_weights')),
        ('no list', (it) => it['unit_weights'] = <String, Object?>{}),
        ('twice', (it) => (it['unit_weights']! as List).add(weight(it))),
        for (final value in <Object?>['g', 'some', 'spoon', '', null, 1])
          ('unit of a weight: $value', (it) => weight(it)['unit'] = value),
        for (final value in <Object?>[0, -1, 1e9, '5', null])
          ('grams of a weight: $value', (it) => weight(it)['grams'] = value),
        (
          'a food that is not there',
          (it) {
            weight(it)
              ..['food_source'] = 'own'
              ..['food_key'] = 'a' * 32;
          },
        ),
        ('something else in a weight', (it) => weight(it)['id'] = 'x'),
        for (final value in <Object?>['spoon', '', null, 1])
          ('unit: $value', (it) => part(it, 0)['unit'] = value),
        for (final value in <Object?>[0, -1, 1e9, '5', null, 0.0001])
          ('amount: $value', (it) => part(it, 0)['amount'] = value),
        ('a number of some', (it) => part(it, 1)['amount'] = 2),
        (
          'units in the first form',
          (it) {
            it
              ..['version'] = 1
              ..remove('unit_weights');
          },
        ),
        (
          'weights in the first form',
          (it) {
            it
              ..['version'] = 1
              ..['recipes'] = <Object?>[];
          },
        ),
      ];
      for (final (what, spoil) in wrong) {
        final file = json(good);
        spoil(file);
        await expectLater(
          () async => read(phone, utf8.encode(jsonEncode(file))),
          throwsFile(FileProblem.damaged),
          reason: what,
        );
      }
      expect(await rows(phone), isEmpty);
      expect(await weightsOf(phone), isEmpty);
    });
  });
}
