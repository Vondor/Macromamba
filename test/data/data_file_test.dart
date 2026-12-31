// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'open_helper.dart';
import 'store_helper.dart';

/// A phone with the real store in a real file.
class Phone {
  Phone(this.folder, this.store);

  static Future<Phone> open() async {
    final folder = Directory.systemTemp.createTempSync('mm-data-file');
    final phone = Phone(folder, await openStore(folder));
    addTearDown(() async {
      await phone.store.close();
      folder.deleteSync(recursive: true);
    });
    return phone;
  }

  final Directory folder;
  AppDatabase store;

  DataFileStore get data => DataFileStore(store);
  OwnFoodStore get foods => OwnFoodStore(store);
  RecipeStore get recipes => RecipeStore(store);

  /// What the app writes, as bytes.
  Future<Uint8List> save() async =>
      encodeDataFile(await data.readAll(today: DateTime(2026, 12, 27, 23, 59)));

  Future<AddedData> read(Uint8List bytes) => data.add(decodeDataFile(bytes));

  /// Made as the pages make it.
  Future<String> cook(
    String name,
    List<NewIngredient> its, {
    Division division = (portions: 4, mealsPerDay: null),
    double? finished,
  }) async {
    final meals = OpenMealStore(store);
    var meal = await meals.start(its.first);
    for (final it in its.skip(1)) {
      meal = await meals.add(meal.id, it);
    }
    await meals.setDivision(meal.id, division);
    if (finished != null) await meals.setFinishedGrams(meal.id, finished);
    await recipes.save(meal.id, name);
    return meal.id;
  }

  /// Everything about recipes and foods that lies in the tables, also in the
  /// bin, so that nobody can change something unnoticed.
  Future<List<String>> everything() async => [
    for (final table in [
      'food',
      'recipe',
      'recipe_ingredient',
      'folder',
      'product',
      'unit_weight',
      'pot',
      'pot_change',
      'day_entry',
      'device',
      'own_device',
    ])
      for (final row in await store.select('SELECT * FROM $table ORDER BY 1'))
        '$table $row',
  ];

  /// The recipes with their ingredients, as somebody sees them.
  Future<List<String>> menu() async {
    final own = {for (final it in await foods.readAll()) it.id: it.name};
    final lines = <String>[];
    for (final it in await recipes.readAll()) {
      final meal = (await recipes.read(it.id)).meal;
      lines.add(
        [
          '${it.name}: ${meal.portions}/${meal.mealsPerDay}/'
              '${meal.finishedGrams}',
          for (final it in meal.ingredients)
            '${it.foodName} ${it.grams}'
                '${it.foodSource == 'own' ? ' -> ${own[it.foodKey]}' : ''}',
        ].join(', '),
      );
    }
    return lines..sort();
  }
}

NewIngredient basic(String name, Nutrients values, double grams) => (
  foodSource: 'basic',
  foodKey: 'X000000',
  foodName: name,
  per100Grams: values,
  grams: grams,
);

NewIngredient of(Food food, String name, double grams) => (
  foodSource: food.source,
  foodKey: food.key,
  foodName: name,
  per100Grams: food.per100Grams,
  grams: grams,
);

final _skyr = Nutrients({
  Nutrient.calories: Amount.known(63.1),
  Nutrient.protein: Amount.known(11),
  Nutrient.fat: const Amount.traces(),
  Nutrient.iron: const Amount.unknown(),
  Nutrient.salt: Amount.atLeast(0.1),
});

DataCounts counts(
  int recipes,
  int foods, [
  int weights = 0,
  int products = 0,
  int folders = 0,
]) => (
  recipes: recipes,
  foods: foods,
  products: products,
  weights: weights,
  folders: folders,
  pots: 0,
  eaten: 0,
);

/// Skyr, and a chili and a bowl of it.
Future<({OwnFood skyr, String chili, String bowl})> fill(Phone phone) async {
  final skyr = await phone.foods.add('Skyr', _skyr);
  final chili = await phone.cook(
    'Chili',
    [
      basic('Minced beef', example.beef, 500),
      basic('Onion', example.onion, 0.1 + 0.2),
    ],
    division: (portions: 14, mealsPerDay: 2),
    finished: 1900.7,
  );
  final bowl = await phone.cook('Bowl', [
    of(skyr, skyr.name, 200),
    basic('Banana', example.onion, 120),
  ]);
  return (skyr: skyr, chili: chili, bowl: bowl);
}

void main() {
  group('from one phone to another', () {
    test('an empty app has everything afterwards, to the last digit', () async {
      final old = await Phone.open();
      final (:skyr, :chili, :bowl) = await fill(old);
      final bytes = await old.save();
      final phone = await Phone.open();

      expect(await phone.read(bytes), (
        added: counts(2, 1),
        known: counts(0, 0),
        hasNumbered: false,
        keptWeights: 0,
        keptProducts: 0,
        keptEaten: 0,
        removed: 0,
        filledPots: 0,
      ));
      expect(await phone.menu(), await old.menu());
      expect(await phone.menu(), [
        'Bowl: 4/null/null, Skyr 200.0 -> Skyr, Banana 120.0',
        'Chili: 14/2/1900.7, Minced beef 500.0, Onion ${0.1 + 0.2}',
      ]);
      const columns =
          'i.recipe_id, i.position, i.food_source, i.food_key, i.food_name, '
          'i.nutrients, i.amount, i.unit, i.grams, r.kind, r.name, r.portions, '
          'r.meals_per_day, r.finished_weight_g, r.is_shared, r.origin_id, '
          'r.note';
      Future<Object?> rows(Phone phone) => phone.store.select('''
SELECT $columns FROM recipe r JOIN recipe_ingredient i ON i.recipe_id = r.id
  ORDER BY r.id, i.position''');
      expect(await rows(phone), await rows(old));

      final food = (await phone.foods.readAll()).single;
      expect(food.id, skyr.id);
      expect(food.per100Grams.isSameAs(_skyr), isTrue);
      expect(food.per100Grams[Nutrient.iron], isA<UnknownAmount>());
      expect(food.per100Grams[Nutrient.fibre], isA<UnknownAmount>());
      expect(food.per100Grams[Nutrient.salt], Amount.atLeast(0.1));
      expect(
        {for (final it in await phone.recipes.readAll()) it.id},
        {chili, bowl},
      );

      // The link is alive: a change of the food reaches the recipe.
      await phone.foods.change(food, 'Skyr, plain', example.skyr);
      expect(
        await phone.menu(),
        contains(
          'Bowl: 4/null/null, Skyr, plain 200.0 -> Skyr, plain, Banana 120.0',
        ),
      );
    });

    test('the same file twice, and once more, doubles nothing', () async {
      final old = await Phone.open();
      await fill(old);
      final bytes = await old.save();
      final phone = await Phone.open();
      await phone.read(bytes);
      final before = await phone.everything();
      for (var i = 0; i < 2; i++) {
        expect(await phone.read(bytes), (
          added: counts(0, 0),
          known: counts(2, 1),
          hasNumbered: false,
          keptWeights: 0,
          keptProducts: 0,
          keptEaten: 0,
          removed: 0,
          filledPots: 0,
        ));
        expect(
          (await phone.everything()).where((it) => !it.startsWith('own_dev')),
          before.where((it) => !it.startsWith('own_dev')),
        );
      }
      // Nor on the phone it comes from.
      expect((await old.read(bytes)).added, counts(0, 0));
    });

    test('no row that was there is touched, whatever is added', () async {
      final old = await Phone.open();
      final (:skyr, :chili, :bowl) = await fill(old);
      final phone = await Phone.open();
      await phone.read(await old.save());
      await phone.foods.add('Bread', example.rice);
      await phone.recipes.rename(chili, 'My chili');
      await phone.recipes.change(bowl);
      await OpenMealStore(phone.store)
          .start(basic('Onion', example.onion, 160));
      await phone.foods.delete(skyr);
      final before = (await phone.everything())
          .where((it) => !it.startsWith('own_device'))
          .toList();

      await old.foods.add('Quark', example.skyr);
      final result = await phone.read(await old.save());
      expect(result.added, counts(1, 2));
      expect(await phone.everything(), containsAll(before));
      expect((await OpenMealStore(phone.store).read())!.ingredients, [
        isA<OpenIngredient>().having((it) => it.grams, 'grams', 160),
      ]);
    });

    test('neither the meal in Cook, nor what lies in the bin, nor changes '
        'that nobody kept are in the file', () async {
      final phone = await Phone.open();
      final (:skyr, :chili, :bowl) = await fill(phone);
      final (:recipe, :draft) = await phone.recipes.change(chili);
      expect(recipe.name, 'Chili');
      await OpenMealStore(phone.store)
          .setGrams(draft.id, draft.ingredients.first.id, 777);
      await OpenMealStore(phone.store)
          .start(basic('Open onion', example.onion, 1));
      final other = await phone.foods.add('Deleted food', example.oil);
      await phone.foods.delete(other);
      final text = utf8.decode(await phone.save());
      expect(text, isNot(contains('777')));
      expect(text, isNot(contains('Open onion')));
      expect(text, isNot(contains('Deleted food')));
      final file = await phone.data.readAll(today: DateTime(2026));
      expect(
        await phone.data.count(),
        counts(file.recipes.length, file.foods.length),
      );
      expect(await phone.data.count(), counts(2, 1));
      expect(bowl, isNot(chili));
      expect(skyr.name, 'Skyr');
    });

    test('no id of a device leaves the phone or comes to one', () async {
      final old = await Phone.open();
      await fill(old);
      final bytes = await old.save();
      expect(utf8.decode(bytes), isNot(contains(old.store.deviceId)));
      final phone = await Phone.open();
      final id = phone.store.deviceId;
      await phone.read(bytes);
      for (final table in ['food', 'recipe', 'recipe_ingredient']) {
        for (final row in await phone.store.select(
          'SELECT changed_by FROM $table',
        )) {
          expect(row['changed_by'], id);
        }
      }
      expect(await phone.store.select('SELECT id FROM device'), [
        {'id': id},
      ]);
      await phone.store.close();
      phone.store = await openStore(phone.folder);
      expect(phone.store.deviceId, id);
    });
  });

  group('the same id with something else in it', () {
    test('both stay, and the recipes of the file have the food of the '
        'file', () async {
      final old = await Phone.open();
      final (:skyr, chili: _, :bowl) = await fill(old);
      final bytes = await old.save();
      final phone = await Phone.open();
      await phone.read(bytes);
      // On the new phone somebody has corrected the food since.
      final mine = (await phone.foods.readAll()).single;
      await phone.foods.change(mine, 'Skyr', example.rice);

      expect(await phone.read(bytes), (
        added: counts(1, 1),
        known: counts(1, 0),
        hasNumbered: true,
        keptWeights: 0,
        keptProducts: 0,
        keptEaten: 0,
        removed: 0,
        filledPots: 0,
      ));
      expect((await phone.menu()).where((it) => it.startsWith('Bowl')), [
        'Bowl (2): 4/null/null, Skyr (2) 200.0 -> Skyr (2), Banana 120.0',
        'Bowl: 4/null/null, Skyr 200.0 -> Skyr, Banana 120.0',
      ]);
      Future<double> calories(String name) async {
        final id = (await phone.recipes.readAll())
            .singleWhere((it) => it.name == name)
            .id;
        final it = (await phone.recipes.read(id)).meal.ingredients.first;
        return (it.ingredient.per100Grams[Nutrient.calories] as KnownAmount)
            .value;
      }

      expect(await calories('Bowl'), 350);
      expect(await calories('Bowl (2)'), 63.1);
      expect((await phone.recipes.read(bowl)).name, 'Bowl');
      expect(
        (await phone.foods.readAll())
            .singleWhere((it) => it.id == skyr.id)
            .name,
        'Skyr',
      );

      // Each food changes its own recipe only.
      final theirs = (await phone.foods.readAll()).singleWhere(
        (it) => it.name == 'Skyr (2)',
      );
      expect((await phone.foods.usersOf(theirs)).recipes, ['Bowl (2)']);
      expect((await phone.foods.usersOf(mine)).recipes, ['Bowl']);

      final before = await phone.menu();
      for (var i = 0; i < 2; i++) {
        final again = await phone.read(bytes);
        expect(again.added, counts(0, 0));
        expect(again.known, counts(2, 1));
        expect(again.hasNumbered, isFalse);
      }
      expect(await phone.menu(), before);
      expect(await phone.foods.readAll(), hasLength(2));
    });

    test('back and forth between two phones, it does not grow', () async {
      final a = await Phone.open();
      final (skyr: _, :chili, bowl: _) = await fill(a);
      final b = await Phone.open();
      await b.read(await a.save());
      final (recipe: _, :draft) = await b.recipes.change(chili);
      await OpenMealStore(b.store).setPortions(draft.id, 3);
      await b.recipes.keep(draft.id);
      // a: 14 portions. b: 3 portions.
      expect((await b.read(await a.save())).added, counts(1, 0));
      expect((await a.read(await b.save())).added, counts(1, 0));
      expect((await b.read(await a.save())).added, counts(0, 0));
      expect((await a.read(await b.save())).added, counts(0, 0));
      expect(await a.recipes.readAll(), hasLength(3));
      expect(await b.recipes.readAll(), hasLength(3));
    });

    test('what lies in the bin stays there, and comes from the file as '
        'something new', () async {
      final old = await Phone.open();
      final (:skyr, chili: _, :bowl) = await fill(old);
      final bytes = await old.save();
      await old.foods.delete(skyr);
      await old.store.write(
        (change) => change.delete(SyncedTable.recipe, bowl),
      );
      expect((await old.read(bytes)).added, counts(1, 1));
      expect((await old.read(bytes)).added, counts(0, 0));
      expect(
        await old.menu(),
        contains('Bowl: 4/null/null, Skyr 200.0 -> Skyr, Banana 120.0'),
      );
      expect((await old.foods.readAll()).single.id, isNot(skyr.id));
      expect(
        await old.store.select(
          'SELECT 1 FROM food WHERE id = ? AND deleted_at IS NOT NULL',
          [skyr.id],
        ),
        hasLength(1),
      );
    });

    test('a recipe that is the same, with a food that was deleted here, is '
        'no other one', () async {
      final old = await Phone.open();
      final (:skyr, chili: _, bowl: _) = await fill(old);
      final bytes = await old.save();
      await old.foods.delete(skyr);
      expect((await old.read(bytes)).added, counts(0, 1));
    });

    test('something else with the same name gets a number, two of the file '
        'with one name keep it', () async {
      final old = await Phone.open();
      final onion = [basic('Onion', example.onion, 1)];
      final rice = [basic('Rice', example.rice, 1)];
      await old.cook('Soup', onion);
      await old.cook('Soup', rice);
      await old.cook('Soup (2)', [...rice, ...onion]);
      // Two that are the same in all, as the user made them.
      await old.cook('Twin', onion);
      await old.cook('Twin', onion);
      final bytes = await old.save();

      final empty = await Phone.open();
      expect((await empty.read(bytes)).added, counts(5, 0));
      expect(await empty.menu(), await old.menu());
      expect((await empty.read(bytes)).added, counts(0, 0));

      final phone = await Phone.open();
      await phone.cook('soup', [basic('Oil', example.oil, 1)]);
      final result = await phone.read(bytes);
      expect(result.added, counts(5, 0));
      expect(result.hasNumbered, isTrue);
      expect(
        {for (final it in await phone.recipes.readAll()) it.name},
        {'soup', 'Soup (2)', 'Soup (3)', 'Soup (4)', 'Twin'},
      );
      expect((await phone.read(bytes)).added, counts(0, 0));
    });
  });

  group('a number in brackets that the user typed', () {
    final cola = Nutrients({Nutrient.calories: Amount.known(42)});

    test('is part of the name', () async {
      final old = await Phone.open();
      final small = await old.foods.add('Cola (330)', cola);
      await old.cook('Long drink', [of(small, small.name, 100)]);
      await old.cook('Bread (1)', [basic('Rice', example.rice, 1)]);
      final bytes = await old.save();
      final phone = await Phone.open();
      final large = await phone.foods.add('Cola (500)', cola);
      await phone.cook('Long drink', [of(large, large.name, 100)]);
      await phone.cook('Bread (3)', [basic('Rice', example.rice, 1)]);

      expect((await phone.read(bytes)).added, counts(2, 1));
      expect(
        {for (final it in await phone.foods.readAll()) it.name},
        {'Cola (330)', 'Cola (500)'},
      );
      expect(await phone.menu(), [
        'Bread (1): 4/null/null, Rice 1.0',
        'Bread (3): 4/null/null, Rice 1.0',
        'Long drink (2): 4/null/null, Cola (330) 100.0 -> Cola (330)',
        'Long drink: 4/null/null, Cola (500) 100.0 -> Cola (500)',
      ]);
      expect((await phone.read(bytes)).added, counts(0, 0));
    });

    test('is part of it under the same id too', () async {
      final old = await Phone.open();
      final small = await old.foods.add('Cola (330)', cola);
      final bytes = await old.save();
      await old.foods.change(small, 'Cola (500)', cola);
      expect((await old.read(bytes)).added, counts(0, 1));
      expect(
        {for (final it in await old.foods.readAll()) it.name},
        {'Cola (330)', 'Cola (500)'},
      );
      expect((await old.read(bytes)).added, counts(0, 0));
    });

    test('stays when the name is taken, and the file adds nothing the second '
        'time', () async {
      final old = await Phone.open();
      await old.foods.add('Cola (330)', cola);
      await old.foods.add('Skyr', _skyr);
      final bytes = await old.save();
      final phone = await Phone.open();
      await phone.foods.add('Cola (330)', example.oil);
      final mine = await phone.foods.add('Skyr', example.rice);
      expect((await phone.read(bytes)).added, counts(0, 2));
      expect(
        {for (final it in await phone.foods.readAll()) it.name},
        {'Cola (330)', 'Cola (330) (2)', 'Skyr', 'Skyr (2)'},
      );
      expect((await phone.read(bytes)).added, counts(0, 0));
      // Nor when what had the name first is gone or has another one.
      await phone.foods.change(mine, 'My skyr', example.rice);
      expect((await phone.read(bytes)).added, counts(0, 0));
    });
  });

  test('thousands with one name take little longer than with many', () async {
    DataFile file(int from, String Function(int i) nameOf) => DataFile(
      savedOn: DateTime.utc(2026),
      foods: [
        for (var i = 0; i < 4000; i++)
          FileFood(
            id: (from + i).toRadixString(16).padLeft(32, '0'),
            name: nameOf(i),
            nutrients: '{"ENERCC":${from + i}.0}',
          ),
      ],
      recipes: const [],
    );
    Future<int> time(String Function(int i) nameOf) async {
      final phone = await Phone.open();
      await phone.data.add(file(0, nameOf));
      final watch = Stopwatch()..start();
      final result = await phone.data.add(file(10000, nameOf));
      expect(result.added, counts(0, 4000));
      return watch.elapsedMilliseconds;
    }

    final many = await time((i) => 'Food $i');
    // Comparing each with each takes far longer than storing them.
    expect(await time((_) => 'Food'), lessThan(5 * many + 2000));
  }, timeout: const Timeout(Duration(minutes: 5)));

  group('a name of thousands of characters', () {
    // One letter for the user, as the app counts.
    final long = 'e${'\u0301' * (longestName - 1)}';

    test('can be saved and comes back, however long it is', () async {
      final old = await Phone.open();
      for (final name in [
        long,
        '$long\u0301',
        '${'x' * (longestName - 1)}\u{1F40D}',
        // Nothing to see in what is left of it.
        '${'\u0301' * longestName}y',
      ]) {
        final food = await old.foods.add(name, _skyr);
        await old.cook(name, [of(food, name, 1)]);
      }
      final bytes = await old.save();
      expect((await old.read(bytes)).added, counts(0, 0));
      final phone = await Phone.open();
      expect((await phone.read(bytes)).added, counts(4, 4));
      expect((await phone.read(bytes)).added, counts(0, 0));
      expect(await phone.save(), bytes);
      final names = {for (final it in await phone.foods.readAll()) it.name};
      expect(names, {long, 'x' * (longestName - 1), 'y'});
    });

    test('has room for a number', () async {
      final old = await Phone.open();
      await old.foods.add(long, _skyr);
      await old.cook(long, [basic(long, _skyr, 1)]);
      final bytes = await old.save();
      final phone = await Phone.open();
      await phone.foods.add(long, example.rice);
      await phone.cook(long, [basic(long, example.rice, 1)]);
      expect((await phone.read(bytes)).added, counts(1, 1));
      expect((await phone.read(bytes)).added, counts(0, 0));
      expect([
        for (final it in await phone.foods.readAll()) it.name,
      ], contains(allOf(startsWith('e\u0301'), endsWith('\u0301 (2)'))));
      decodeDataFile(await phone.save());
    });
  });

  group('a food that the file does not have', () {
    Future<(Phone, String, Uint8List)> withoutFood() async {
      final old = await Phone.open();
      final (:skyr, chili: _, bowl: _) = await fill(old);
      await old.foods.delete(skyr);
      return (old, skyr.id, await old.save());
    }

    test('the recipe has its own copy of name and values', () async {
      final (_, id, bytes) = await withoutFood();
      final phone = await Phone.open();
      expect((await phone.read(bytes)).added, counts(2, 0));
      expect(
        await phone.menu(),
        contains('Bowl: 4/null/null, Skyr 200.0 -> null, Banana 120.0'),
      );
      expect((await phone.read(bytes)).added, counts(0, 0));
      expect(id, hasLength(32));
    });

    test('another food with its id here has nothing to do with the '
        'recipe', () async {
      final (_, id, bytes) = await withoutFood();
      final phone = await Phone.open();
      await phone.store.write(
        (change) => change.insertWhole(SyncedTable.food, id, {
          'name': 'Something else',
          'nutrients': '{"ENERCC":1.0}',
        }),
      );
      expect((await phone.read(bytes)).added, counts(2, 0));
      final other = (await phone.foods.readAll()).single;
      expect((await phone.foods.usersOf(other)).recipes, isEmpty);
      await phone.foods.change(other, 'Changed', example.oil);
      expect(
        await phone.menu(),
        contains('Bowl: 4/null/null, Skyr 200.0 -> null, Banana 120.0'),
      );
      expect((await phone.read(bytes)).added, counts(0, 0));
    });
  });

  test('a food from an older file does not take over a recipe that had the '
      'one of that time', () async {
    final old = await Phone.open();
    final skyr = await old.foods.add('Skyr', _skyr);
    final older = await old.save();
    final changed = await old.foods.change(skyr, 'Skyr', example.skyr);
    await old.cook('Bowl', [of(changed, 'Skyr', 200)]);
    await old.foods.delete(changed);
    final newer = await old.save();

    final phone = await Phone.open();
    await phone.read(newer);
    expect((await phone.read(older)).added, counts(0, 1));
    final food = (await phone.foods.readAll()).single;
    expect((await phone.foods.usersOf(food)).recipes, isEmpty);
    await phone.foods.change(food, 'Other', example.oil);
    expect(await phone.menu(), ['Bowl: 4/null/null, Skyr 200.0 -> null']);

    await phone.foods.change(food, 'Skyr', _skyr);
    for (final file in [older, newer]) {
      expect((await phone.read(file)).added, counts(0, 0));
    }
  });

  test('a food from an older file finds its recipe again', () async {
    final old = await Phone.open();
    final (:skyr, chili: _, bowl: _) = await fill(old);
    final older = await old.save();
    await old.foods.delete(skyr);
    final phone = await Phone.open();
    await phone.read(await old.save());
    expect((await phone.read(older)).added, counts(0, 1));
    final food = (await phone.foods.readAll()).single;
    expect((await phone.foods.usersOf(food)).recipes, ['Bowl']);
  });

  test('copies keep where they come from, also under another id', () async {
    final old = await Phone.open();
    final skyr = await old.foods.add('Skyr', _skyr);
    final copy = await old.foods.add('Skyr (copy)', example.skyr, copyOf: skyr);
    final phone = await Phone.open();
    await phone.store.write(
      (change) => change.insertWhole(SyncedTable.food, skyr.id, {
        'name': 'Something else',
        'nutrients': '{}',
      }),
    );
    await phone.read(await old.save());
    final all = await phone.foods.readAll();
    final its = all.singleWhere((it) => it.id == copy.id);
    expect(its.copiedFromSource, 'own');
    expect(its.copiedFromKey, isNot(skyr.id));
    expect(its.copiedFromKey, all.singleWhere((it) => it.name == 'Skyr').id);
  });

  test('a scanned product, its correction and a recipe with it come to the '
      'other phone, and the same file twice doubles nothing', () async {
    final old = await Phone.open();
    final biscuits = await ProductStore(old.store)
        .keep('2900000000018', 'Oat biscuits', example.rice);
    await UnitWeightStore(old.store).set(biscuits, {KitchenUnit.piece: 12});
    await old.cook('Trifle', [
      (
        foodSource: biscuits.source,
        foodKey: biscuits.key,
        foodName: biscuits.name,
        per100Grams: biscuits.per100Grams,
        grams: 150,
      ),
      basic('Onion', example.onion, 20),
    ]);
    await old.foods.add(
      'My biscuits',
      example.onion,
      copyOf: biscuits,
      barcode: biscuits.barcode,
    );
    final file = await old.save();
    final before = await old.everything();
    expect((await old.read(file)).added, counts(0, 0));
    expect(await old.everything(), before);

    final phone = await Phone.open();
    expect((await phone.read(file)).added, counts(1, 1, 1, 1));
    final once = await phone.everything();
    final again = await phone.read(file);
    expect(again.added, counts(0, 0));
    expect(again.known, counts(1, 1, 1, 1));
    expect((again.keptWeights, again.keptProducts), (0, 0));
    expect(
      (await phone.everything()).where((it) => !it.startsWith('own_device')),
      once.where((it) => !it.startsWith('own_device')),
    );
    const product =
        'SELECT id, barcode, name, source, fetched_at, nutrients '
        'FROM product';
    expect(await phone.store.select(product), await old.store.select(product));
    expect((await UnitWeightStore(phone.store).readAll()).single, (
      code: biscuits.code,
      unit: KitchenUnit.piece,
      grams: 12,
    ));
    final id = (await phone.recipes.readAll()).single.id;
    final it = (await phone.recipes.read(id)).meal.ingredients.first;
    expect((it.foodName, it.grams), ('Oat biscuits', 150));
    expect((it.foodSource, it.foodKey), (biscuits.source, biscuits.key));
    expect(it.ingredient.per100Grams.isSameAs(example.rice), isTrue);
    final own = (await phone.foods.readAll()).single;
    expect((own.name, own.barcode), ('My biscuits', '2900000000018'));
    expect(
      (own.copiedFromSource, own.copiedFromKey),
      (biscuits.source, biscuits.key),
    );
    // And back again.
    expect((await old.read(await phone.save())).added, counts(0, 0));
  });

  test('all or nothing', () async {
    final old = await Phone.open();
    await fill(old);
    final file = decodeDataFile(await old.save());
    final phone = await Phone.open();
    final before = await phone.everything();
    final broken = DataFile(
      savedOn: file.savedOn,
      foods: file.foods,
      recipes: [
        ...file.recipes,
        // Cannot come from decodeDataFile, so the tables refuse it, at the end.
        FileRecipe(
          id: newId(),
          name: 'Broken',
          portions: -1,
          ingredients: const [],
        ),
      ],
    );
    await expectLater(
      phone.data.add(broken),
      throwsProblem(StoreProblem.other),
    );
    expect(await phone.everything(), before);
    expect((await phone.data.add(file)).added, counts(2, 1));
  });

  group('the form of the file', () {
    test('is the one of docs/DATA_FORMAT.md', () async {
      final text = RegExp(r'```json\n(\{\s*"format"[\s\S]*?)```')
          .firstMatch(File('docs/DATA_FORMAT.md').readAsStringSync())![1]!;
      final file = decodeDataFile(utf8.encode(text));
      expect(file.savedOn, DateTime.utc(2026, 12, 27));
      expect(jsonDecode(utf8.decode(encodeDataFile(file))), jsonDecode(text));
      final phone = await Phone.open();
      expect((await phone.data.add(file)).added, (
        recipes: 1,
        foods: 1,
        weights: 1,
        products: 1,
        folders: 1,
        pots: 1,
        eaten: 2,
      ));
    });

    test('a file from a later version is told from a damaged one', () {
      DataFile read(Object? json) =>
          decodeDataFile(utf8.encode(jsonEncode(json)));
      const format = 'macromamba-data';
      for (final newer in [
        {'format': format, 'version': 6},
        {'format': format, 'version': 99, 'foods': 'other', 'secret': true},
      ]) {
        expect(() => read(newer), throwsFile(FileProblem.newerApp));
      }
      for (final other in <Object?>[
        null,
        1,
        'text',
        <Object?>[],
        <String, Object?>{},
        {'version': 2},
        {'format': 'something', 'version': 2},
        {'format': format},
        {'format': format, 'version': '2'},
        {'format': format, 'version': 1.5},
        {'format': format, 'version': 1.0},
        {'format': format, 'version': 0},
        {'format': format, 'version': 1},
        {'format': format, 'version': 3},
        {'format': format, 'version': 4},
        {'format': format, 'version': 5},
      ]) {
        expect(
          () => read(other),
          throwsFile(FileProblem.damaged),
          reason: '$other',
        );
      }
    });

    test(
      'every field that is wrong is refused, whatever stands in it',
      () async {
        final old = await Phone.open();
        await fill(old);
        final good = utf8.decode(await old.save());
        Map<String, Object?> json() => jsonDecode(good) as Map<String, Object?>;
        Map<String, Object?> food(Map<String, Object?> file) =>
            (file['foods']! as List).first as Map<String, Object?>;
        // The one with an own food in it.
        Map<String, Object?> recipe(Map<String, Object?> file) =>
            (file['recipes']! as List).cast<Map<String, Object?>>().singleWhere(
              (it) => it['name'] == 'Bowl',
            );
        Map<String, Object?> part(Map<String, Object?> file) =>
            (recipe(file)['ingredients']! as List).first
                as Map<String, Object?>;
        expect(decodeDataFile(utf8.encode(good)).recipes, hasLength(2));

        const texts = <Object?>[1, true, <Object?>[], <String, Object?>{}];
        const names = <Object?>[
          ...texts, null, '', '  ', '\u200b', 'a\nb', 'a\u0000b', '\ud83d', //
          'x\udf63y',
        ];
        const ids = <Object?>[
          ...texts, null, '', 'abc', 'ABCDEFABCDEFABCDEFABCDEFABCDEFAB', //
          "0123456789abcdef0123456789abcde'",
        ];
        const amounts = <Object?>[
          '1', true, <Object?>[], -1, -0.001, 1e17, //
        ];
        const values = <Object?>[
          null, 'x', 1, <Object?>[], {'ENERCC': -1}, {'ENERCC': '5'}, //
          {'ENERCC': 'Traces'}, {'ENERCC': true}, {'ENERCC': <Object?>[]},
          {'ENERCC': <String, Object?>{}},
          {
            'ENERCC': {'at_least': null},
          },
          {
            'ENERCC': {'at_least': 1, 'x': 1},
          },
          {'ENERCC': 1e300},
          {'': 1},
          {'a b': 1}, {'<script>': 1},
        ];
        final wrong =
            <
              (
                Map<String, Object?> Function(Map<String, Object?>),
                String,
                List<Object?>,
              )
            >[
              (
                (it) => it,
                'saved_on',
                [
                  ...texts, null, '', '2026-02-30', '2026-1-1', '27.12.2026', //
                  '2026-12-27T00:00:00Z', '0000-00-00',
                ],
              ),
              (
                (it) => it,
                'foods',
                [
                  null,
                  1,
                  'x',
                  <String, Object?>{},
                  [null],
                ],
              ),
              (
                (it) => it,
                'recipes',
                [
                  null,
                  1,
                  'x',
                  <String, Object?>{},
                  [1],
                ],
              ),
              ((it) => it, 'device_id', [1, null, 'a' * 32]),
              (food, 'id', ids),
              (food, 'name', [...names, 'x' * 5000]),
              (food, 'nutrients', values),
              (food, 'barcode', [...texts, '', 'abc', '1' * 60]),
              (food, 'copied_from_source', ['basic', 'own', 'x', 1]),
              (food, 'copied_from_key', ['X000000', 1]),
              (food, 'deleted_at', [1, null]),
              (recipe, 'id', ids),
              (recipe, 'name', names),
              (recipe, 'origin_id', [...texts, '', 'abc']),
              (recipe, 'portions', [...amounts, null, 0, 1000]),
              (recipe, 'meals_per_day', ['1', 0, -1, 1.5, 1000, true]),
              (recipe, 'finished_weight_g', [...amounts, 0]),
              (
                recipe,
                'ingredients',
                [
                  null,
                  1,
                  'x',
                  [null],
                  [1],
                ],
              ),
              // Below version 5 no note at all, however good it is.
              (recipe, 'note', [...texts, null, '', 'Stir well']),
              (recipe, 'kind', ['draft']),
              (recipe, 'changed_by', ['a' * 32]),
              (part, 'food_source', [...texts, null, 'product', 'Own']),
              (part, 'food_key', [...texts, null, '', 'X000000', '../x']),
              (part, 'food_name', names),
              (part, 'amount', amounts),
              (part, 'unit', [...texts, null, 'kg', 'tablespoon']),
              (part, 'grams', [...amounts, null]),
              (part, 'nutrients', values),
              (part, 'id', ['a' * 32]),
            ];
        final phone = await Phone.open();
        final before = await phone.everything();
        for (final (where, field, those) in wrong) {
          for (final value in those) {
            final file = json();
            where(file)[field] = value;
            final bytes = utf8.encode(jsonEncode(file));
            await expectLater(
              () async => phone.read(bytes),
              throwsFile(FileProblem.damaged),
              reason: '$field: $value',
            );
          }
        }
        // Two with one id.
        for (final list in ['foods', 'recipes']) {
          final file = json();
          (file[list]! as List).add((file[list]! as List).first);
          expect(
            () => decodeDataFile(utf8.encode(jsonEncode(file))),
            throwsFile(FileProblem.damaged),
          );
        }
        expect(await phone.everything(), before);
      },
    );

    test('a file that was cut off or is none is refused', () async {
      final old = await Phone.open();
      await fill(old);
      final bytes = await old.save();
      for (final broken in [
        Uint8List(0),
        for (var i = 1; i < bytes.length; i += 37)
          Uint8List.sublistView(bytes, 0, i),
        Uint8List.sublistView(bytes, 0, bytes.length - 1),
        Uint8List.fromList([...bytes, 0x7b]),
        Uint8List.fromList([0xff, 0xfe, ...bytes]),
        Uint8List.fromList([0x50, 0x4b, 3, 4, 0, 0, 0xff]),
      ]) {
        expect(
          () => decodeDataFile(broken),
          throwsFile(FileProblem.damaged),
          reason: '${broken.length} bytes',
        );
      }
    });

    test('huge and deep files are refused and do no harm', () {
      expect(
        () => decodeDataFile(Uint8List(mostBytes + 1)),
        throwsFile(FileProblem.damaged),
      );
      const deep = 2000000;
      final open = '[' * deep;
      final close = ']' * deep;
      String around(String value) =>
          '{"format":"macromamba-data","version":1,"saved_on":"2026-12-27",'
          '"foods":[{"id":"${'a' * 32}","name":"x","nutrients":{"FE":$value}}],'
          '"recipes":[]}';
      for (final text in [open, '$open$close', around('$open$close')]) {
        expect(
          () => decodeDataFile(utf8.encode(text)),
          throwsFile(FileProblem.damaged),
        );
      }
      final many = [
        for (var i = 0; i <= mostRows; i++)
          FileFood(id: newId(), name: 'x', nutrients: '{}'),
      ];
      final file = DataFile(
        savedOn: DateTime.utc(2026),
        foods: many,
        recipes: const [],
      );
      expect(() => encodeDataFile(file), throwsFile(FileProblem.tooLarge));
    });

    test('names are only text, wherever they go', () async {
      const names = [
        "'; DROP TABLE recipe; --",
        '<b onclick="x">bold</b> {name} %s \$x',
        'Zażółć 辣椒 👩‍🍳 \u202eevil',
        r'back\slash "quoted"',
        'tab\there',
      ];
      final old = await Phone.open();
      for (final name in names) {
        await old.cook(name, [basic(name, example.onion, 1)]);
        await old.foods.add(name, example.onion);
      }
      final phone = await Phone.open();
      final bytes = await old.save();
      expect((await phone.read(bytes)).added, counts(5, 5));
      expect(
        {for (final it in await phone.recipes.readAll()) it.name},
        {
          ...names.take(2),
          // Without what turns the text around or can't be seen.
          'Zażółć 辣椒 👩‍🍳 evil',
          names[3],
          'tab here',
        },
      );
      expect((await phone.read(bytes)).added, counts(0, 0));
    });

    test('a barcode is stored in the one form for all', () async {
      final file = decodeDataFile(
        utf8.encode(
          jsonEncode({
            'format': 'macromamba-data',
            'version': 1,
            'saved_on': '2026-12-27',
            'foods': [
              {
                'id': 'a' * 32,
                'name': 'Bar',
                'barcode': '290000000001',
                'nutrients': <String, Object?>{},
              },
            ],
            'recipes': <Object?>[],
          }),
        ),
      );
      final phone = await Phone.open();
      expect((await phone.data.add(file)).added, counts(0, 1));
      expect((await phone.data.add(file)).added, counts(0, 0));
      expect(await phone.store.select('SELECT barcode FROM food'), [
        {'barcode': '0290000000001'},
      ]);
    });
  });
}

Matcher throwsFile(FileProblem problem) => throwsA(
  isA<DataFileException>().having((it) => it.problem, 'problem', problem),
);
