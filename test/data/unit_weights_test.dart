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
import 'package:macromamba/data/loose_meal.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../screens/cook_harness.dart' show TestStore, kitchenFoods, notedFoods;
import 'data_file_test.dart' show counts, throwsFile;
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
  const rice = 'X000005';
  const butter = 'X000009';

  Entered pieces(num count) =>
      Entered(KitchenUnit.piece, KitchenCount.of(count)!);

  Entered one(KitchenUnit unit) => Entered(unit, KitchenCount.one);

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
    (double, WeightOrigin) piece() {
      final it = its()[KitchenUnit.piece]!;
      return (it.grams, it.origin);
    }

    expect(piece(), (80.0, WeightOrigin.estimate));
    for (final grams in [100.0, 95.5]) {
      await own.weights.set(food, {KitchenUnit.piece: grams});
      expect(piece(), (grams, WeightOrigin.own));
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

  test('what is weighed holds for an own weight too, our size does not, and a '
      'copy opens as its food', () async {
    final store = await openPhone();
    final foods = await notedFoods('en');
    final own = OwnFoods(store);
    await own.load();
    final melon = foods.foods[onion]!;
    final copy = await own.add('My melon', example.onion, copyOf: melon);
    List<SizeNote> sizeOf(Food food) =>
        own.weights.of(foods, food.code)[KitchenUnit.piece]!.size;
    for (final it in [copy, melon]) {
      expect(sizeOf(it), [SizeNote.whole, SizeNote.noPeel]);
      await own.weights.set(it, {KitchenUnit.piece: 700});
      expect(sizeOf(it), [SizeNote.noPeel]);
    }
    final mince = foods.foods['X000000']!;
    final burger = await own.add('My mince', example.beef, copyOf: mince);
    for (final it in [mince, burger]) {
      expect(own.weights.firstUnit(foods, it.code), KitchenUnit.pack);
    }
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
    // The second one is a copy of the first as it was.
    expect(
      [spoon(copy), spoon(second), spoon(foods.foods[oil]!)],
      [11, 12, 12],
    );
    final third = await own.add('My third oil', example.oil, copyOf: copy);
    expect(spoon(third), 11);
    // One that was typed in has none.
    final typed = await own.add('Broth', example.oil);
    expect(own.weights.of(foods, typed.code), isEmpty);
  });

  test('a copy keeps its units when what it was copied from is gone for good, '
      'here and on another phone', () async {
    final store = await openPhone();
    final foods = await kitchenFoods('en');
    final own = OwnFoods(store);
    await own.load();
    Future<OwnFood> copy(String name, Food food) =>
        own.add(name, example.oil, copyOf: food);
    final first = await copy('Oil 1', foods.foods[oil]!);
    await own.weights.set(first, {KitchenUnit.can: 500});
    final second = await copy('Oil 2', first);
    final typed = await own.add('Broth', example.oil);
    await own.weights.set(typed, {KitchenUnit.cup: 240});
    final broth = await copy('Broth 2', await copy('Broth 1', typed));
    for (final it in [first, typed, own.find('Broth 1').first]) {
      await own.delete(it);
    }
    await store.write((change) => change.emptyBin());

    const units = {
      KitchenUnit.teaspoon: 4.5,
      KitchenUnit.tablespoon: 13.5,
      KitchenUnit.can: 500.0,
    };
    Map<KitchenUnit, double> its(OwnFoods own, OwnFood food) =>
        own.weights.of(foods, food.code).map((k, v) => MapEntry(k, v.grams));
    await own.load();
    expect(its(own, second), units);
    expect(its(own, broth), {KitchenUnit.cup: 240.0});
    // So does one that is made only now.
    expect(its(own, await copy('Oil 3', second)), units);

    final phone = await openPhone();
    await DataFileStore(phone).add(
      decodeDataFile(
        encodeDataFile(
          await DataFileStore(store).readAll(today: DateTime(2026, 12, 30)),
        ),
      ),
    );
    final there = OwnFoods(phone);
    await there.load();
    expect(its(there, second), units);
    expect(its(there, broth), {KitchenUnit.cup: 240.0});
  });

  test('nothing is changed as long as the own weights can’t be read', () async {
    final store = TestStore(await openPhone());
    final food = (await kitchenFoods('en')).foods[onion]!;
    final own = OwnFoods(store);
    await own.load();
    await own.weights.set(food, {KitchenUnit.piece: 100});
    store.unreadable = 'unit_weight';
    await own.weights.load();
    await expectLater(
      own.weights.set(food, {KitchenUnit.piece: 5}),
      throwsA(isA<StoreException>()),
    );
    store.unreadable = null;
    expect(await weightsOf(store.real), ['$onion piece 100.0']);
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

  group('a page opens', () {
    /// The unit for each food after all that was entered.
    Future<List<KitchenUnit?>> opens(AppDatabase store) async {
      final foods = await kitchenFoods('en');
      final own = OwnFoods(store);
      await own.weights.loadHabits();
      return [
        for (final it in [onion, oil, butter]) own.weights.firstUnit(foods, it),
      ];
    }

    const byUnit = [
      KitchenUnit.piece,
      KitchenUnit.tablespoon,
      KitchenUnit.slice,
    ];
    final spoons = Entered(KitchenUnit.tablespoon, KitchenCount.of(2)!);

    test('with one piece or spoon, or as its food was entered last', () async {
      final store = await openPhone();
      expect(await opens(store), byUnit);
      await cook(store, 'One', [(basic(oil, 20), null)]);
      expect((await opens(store))[1], isNull);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await cook(store, 'Two', [
        (basic(oil, 9), Entered(KitchenUnit.teaspoon, KitchenCount.of(2)!)),
      ]);
      expect((await opens(store))[1], KitchenUnit.teaspoon);
    });

    test('in grams for somebody who weighs what could be counted', () async {
      final store = await openPhone();
      await cook(store, 'One', [
        (basic(oil, 20), null),
        (basic(rice, 200), null),
        (basic('X000001', 255), one(KitchenUnit.can)),
      ]);
      expect(await opens(store), [null, null, null]);
    });

    test('not in grams because of foods that have nothing else', () async {
      final store = await openPhone();
      await cook(store, 'One', [
        (basic(oil, 27), spoons),
        for (final it in [0, 2, 6, 7, 8]) (basic('X00000$it', 200), null),
      ]);
      expect(await opens(store), byUnit);
    });

    test('not in grams because of a copy or a file full of grams', () async {
      final old = await openPhone();
      final id = await cook(old, 'Long ago', [
        for (final it in [1, 4, 5, 9]) (basic('X00000$it', 200), null),
      ]);
      final phone = await openPhone();
      await DataFileStore(phone).add(
        decodeDataFile(
          encodeDataFile(
            await DataFileStore(old).readAll(today: DateTime(2026, 12, 30)),
          ),
        ),
      );
      expect(await opens(phone), byUnit);
      expect(id, isNotEmpty);
    });

    test('not in grams because of what is older than the units', () async {
      final folder = Directory.systemTemp.createTempSync('mm-older');
      addTearDown(() => folder.deleteSync(recursive: true));
      var store = await openStore(folder, now: DateTime.utc(2026, 12, 28));
      await cook(store, 'Old', [
        for (final it in [1, 4, 5, 9]) (basic('X00000$it', 200), null),
      ]);
      expect(await opens(store), byUnit);
      await store.close();
      store = await openStore(folder);
      addTearDown(store.close);
      expect(await opens(store), byUnit);
      // From now on it counts.
      await cook(store, 'New', [(basic(rice, 200), null)]);
      expect(await opens(store), [null, null, null]);
    });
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
      entered: one(KitchenUnit.can),
    );
    meal = await loose.setGrams(
      recipe.id,
      meal.ingredients.first.id,
      40,
      entered: pieces(0.5),
    );
    expect(
      [for (final it in meal.ingredients) it.entered],
      [pieces(0.5), one(KitchenUnit.can)],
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

    /// Units, grams, and weights of a basic and an own food.
    Future<(AppDatabase, OwnFood)> filled() async {
      final store = await openPhone();
      final bread = await OwnFoodStore(store).add('Bread', example.rice);
      await cook(store, 'Soup', [
        (basic(onion, 26.667), pieces(0.333)),
        (basic(oil, 35), one(KitchenUnit.pack)),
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
      expect(added.added, counts(1, 1, 2));
      expect(added.keptWeights, 0);
      expect(await rows(phone), await rows(old));
      expect(await rows(phone), [
        ['Soup', 0.333, 'piece', 26.667],
        ['Soup', 1.0, 'pack', 35.0],
        ['Soup', 250.0, 'g', 250.0],
        ['Soup', 2.0, 'slice', 90.0],
      ]);
      expect(await weightsOf(phone), [
        '$oil tablespoon 12.0',
        '${bread.code} slice 45.0',
      ]);
      expect(await save(phone), bytes);
      final again = await read(phone, bytes);
      expect(again.added, counts(0, 0));
      expect(again.known, counts(1, 1, 2));
      expect(again.keptWeights, 0);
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
      var added = await read(phone, await save(old));
      expect((added.added.weights, added.keptWeights), (1, 1));
      expect(added.known.weights, 0);
      expect(await weightsOf(phone), contains('$oil tablespoon 14.0'));

      final third = await openPhone();
      await UnitWeightStore(third).set(food, {KitchenUnit.tablespoon: 14});
      await UnitWeightStore(third).set(food, {KitchenUnit.tablespoon: null});
      added = await read(third, await save(old));
      expect((added.added.weights, added.keptWeights), (1, 1));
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
      expect((await read(phone, bytes)).added.weights, 1);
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
        for (final value in <Object?>['spoon', 'some', '', null, 1])
          ('unit: $value', (it) => part(it, 0)['unit'] = value),
        for (final value in <Object?>[0, -1, 1e9, '5', null, 0.0001])
          ('amount: $value', (it) => part(it, 0)['amount'] = value),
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
