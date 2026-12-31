// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food_uses.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late AppDatabase db;
  late OpenMealStore meals;
  late RecipeStore recipes;

  Future<void> open() async {
    db = await openStore(folder);
    meals = OpenMealStore(db);
    recipes = RecipeStore(db);
  }

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-recipes');
    await open();
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });
  Future<void> restart() async {
    await db.close();
    await open();
  }

  List<Object?> shown(OpenMeal meal) => [
    meal.portions,
    meal.finishedGrams,
    for (final it in meal.ingredients) '${it.foodName} ${it.grams}',
  ];
  Future<List<Object?>> recipe(String id) async {
    final (:name, :meal, :isChanged) = await recipes.read(id);
    return [name, ...shown(meal), if (isChanged) 'changed'];
  }

  /// Beef and onion in 4 portions, weighed.
  Future<String> chili() async {
    final meal = await meals.start(_beef);
    await meals.add(meal.id, _onion);
    await meals.setFinishedGrams(meal.id, 600);
    await recipes.save(meal.id, 'Chili', portions: 4);
    return meal.id;
  }

  const saved = ['Chili', 4, 600.0, 'beef 500.0', 'onion 160.0'];

  test('a recipe of real foods has the same numbers after a restart, to the '
      'last digit', () async {
    final foods = (await openBasicFoods()).all.toList();
    OpenMeal? meal;
    // Amounts that no binary number holds exactly.
    for (var i = 0; i < 40; i++) {
      final food = foods[i * 173];
      final ingredient = _new(food.code, food.per100Grams, 33.3 + i / 7);
      meal = meal == null
          ? await meals.start(ingredient)
          : await meals.add(meal.id, ingredient);
    }
    meal = await meals.setFinishedGrams(meal!.id, 1234.567, portions: 7);
    await recipes.save(meal.id, 'Everything');
    await restart();
    final read = (await recipes.read(meal.id)).meal;
    // An unknown value would be equal too.
    expect(meal.portion[Nutrient.calories], isNot(const Amount.unknown()));
    for (final nutrient in Nutrient.all) {
      expect(read.total[nutrient], meal.total[nutrient]);
      expect(read.portion[nutrient], meal.portion[nutrient]);
      expect(
        read.per100GramsIf(read.finishedGrams)[nutrient],
        meal.per100GramsIf(1234.567)[nutrient],
      );
    }
    final listed = await recipes.readAll();
    expect(
      (await recipes.readValues(listed)).values.single[Nutrient.calories],
      meal.portion[Nutrient.calories],
    );
  });

  test('the saved meal is the recipe, and no meal is open', () async {
    final before = await meals.start(_oil);
    final id = await chili();
    expect(await recipe(id), saved);
    expect(await meals.read(), isNull);
    // The one before it is still there to go back to.
    expect((await meals.readEarlier())!.id, before.id);
    final rows = await db.select('SELECT kind, origin_id, name FROM recipe');
    expect(rows, [
      {'kind': 'draft', 'origin_id': null, 'name': null},
      {'kind': 'saved', 'origin_id': null, 'name': 'Chili'},
    ]);
  });

  test('a copy and its original know nothing of each other', () async {
    final id = await chili();
    final copy = await recipes.copy(id, 'Chili (copy)');
    expect(await recipe(copy), ['Chili (copy)', ...saved.skip(1)]);

    Future<void> change(String id, NewIngredient more) async {
      final (recipe: _, :draft) = await recipes.change(id);
      await meals.setGrams(draft.id, draft.ingredients.first.id, 400);
      await meals.add(draft.id, more, portions: 5);
      await recipes.keep(draft.id);
    }

    await change(copy, _oil);
    const changed = [5, null, 'beef 400.0', 'onion 160.0', 'oil 20.0'];
    expect(await recipe(id), saved);
    expect(await recipe(copy), ['Chili (copy)', ...changed]);

    await recipes.rename(id, 'Stew');
    await change(id, _onion);
    expect(await recipe(copy), ['Chili (copy)', ...changed]);
    expect(await recipe(id), [
      'Stew',
      5,
      null,
      'beef 400.0',
      'onion 160.0',
      'onion 160.0',
    ]);
    final origin = await db.select(
      'SELECT origin_id FROM recipe WHERE id = ?',
      [copy],
    );
    expect(origin.single.values.single, id);
  });

  group('changes', () {
    test('are apart from the recipe until they are kept, also after a '
        'restart', () async {
      final id = await chili();
      final (recipe: _, :draft) = await recipes.change(id);
      expect(draft.id, isNot(id));
      expect(shown(draft), saved.skip(1));
      await meals.takeOut(draft.id, draft.ingredients.first.id);
      await meals.add(draft.id, _oil, portions: 2);

      await restart();
      expect(await recipe(id), [...saved, 'changed']);
      expect((await recipes.readAll()).single.isChanged, isTrue);
      // Neither the open meal nor the one before.
      expect(await meals.read(), isNull);
      expect(await meals.readEarlier(), isNull);

      final again = await recipes.change(id);
      expect(again.draft.id, draft.id);
      expect(shown(again.draft), [2, null, 'onion 160.0', 'oil 20.0']);
      expect(shown(again.recipe.meal), saved.skip(1));
      await recipes.keep(draft.id, portions: 3);
      expect(await recipe(id), ['Chili', 3, null, 'onion 160.0', 'oil 20.0']);
      expect((await recipes.readAll()).single.isChanged, isFalse);
    });

    test(
      'that are forgotten are gone, and the open meal never had them',
      () async {
        final id = await chili();
        final open = await meals.start(_oil);
        final (recipe: _, :draft) = await recipes.change(id);
        await meals.setPortions(draft.id, 9);
        expect((await meals.read())!.id, open.id);
        await recipes.forget(draft.id);
        expect(await recipe(id), saved);
        expect((await meals.read())!.id, open.id);
        expect(await meals.readEarlier(), isNull);
        // The next time begins anew.
        expect(shown((await recipes.change(id)).draft), saved.skip(1));
      },
    );

    test('that nobody made yet are none', () async {
      final id = await chili();
      await recipes.change(id);
      expect(await recipe(id), saved);
      expect((await recipes.readAll()).single.isChanged, isFalse);
    });

    test('write only the ingredients that differ, all in one step', () async {
      final id = await chili();
      Future<Map<Object?, Object?>> numbers() async => {
        for (final row in await db.select(
          'SELECT id, change_no FROM recipe_ingredient WHERE recipe_id = ?',
          [id],
        ))
          row['id']: row['change_no'],
      };
      final before = await numbers();
      final beef = (await recipes.read(id)).meal.ingredients.first.id;
      final (recipe: _, :draft) = await recipes.change(id);
      await meals.setGrams(draft.id, draft.ingredients.first.id, 400);
      await recipes.keep(draft.id);
      final after = await numbers();
      expect(after.keys, before.keys);
      final edited = await db.select(
        'SELECT change_no, edited_no FROM recipe WHERE id = ?',
        [id],
      );
      for (final MapEntry(key: row, value: number) in after.entries) {
        expect(number, row == beef ? edited.single['change_no'] : before[row]);
      }
      expect(edited.single['edited_no'], edited.single['change_no']);
    });

    test('that cannot be kept leave recipe and changes as they are', () async {
      final id = await chili();
      final (recipe: _, :draft) = await recipes.change(id);
      await meals.add(draft.id, _oil);
      await expectLater(
        // Refused by the table, after the ingredients were written.
        recipes.keep(draft.id, portions: 0),
        throwsA(isA<StoreException>()),
      );
      expect(await recipe(id), [...saved, 'changed']);
      expect(shown((await recipes.change(id)).draft).last, 'oil 20.0');
      // An open meal is no change of a recipe.
      final open = await meals.start(_oil);
      await expectLater(recipes.keep(open.id), throwsA(isA<StoreException>()));
    });

    test('do not count as another use of a food', () async {
      final id = await chili();
      Future<Map<String, int>> times() async => {
        for (final it in await readFoodUses(db)) it.code: it.times,
      };
      expect(await times(), {'BEEF': 1, 'ONION': 1});
      await recipes.change(id);
      expect(await times(), {'BEEF': 1, 'ONION': 1});
      await recipes.copy(id, 'Chili');
      expect(await times(), {'BEEF': 2, 'ONION': 2});
    });

    test('are told food by food, and none if all is as it was', () {
      OpenIngredient of(NewIngredient it, double grams, int position) =>
          OpenIngredient(
            id: '$position',
            position: position,
            foodSource: it.foodSource,
            foodKey: it.foodKey,
            foodName: it.foodName,
            ingredient: Ingredient(per100Grams: it.per100Grams, grams: grams),
          );
      OpenMeal meal(
        List<OpenIngredient> its, {
        int portions = 4,
        double? finishedGrams,
      }) => OpenMeal(
        id: 'm',
        portions: portions,
        ingredients: its,
        finishedGrams: finishedGrams,
      );
      final before = meal([
        of(_beef, 500, 0),
        of(_onion, 100, 1),
        of(_onion, 50, 2),
      ], finishedGrams: 600);

      var changes = RecipeChanges(
        from: before,
        to: meal([
          of(_onion, 50, 3),
          of(_beef, 500, 0),
          of(_onion, 100, 1),
        ], finishedGrams: 600),
      );
      expect(changes.isEmpty, isTrue);

      changes = RecipeChanges(
        from: before,
        // As much onion as before, but once.
        to: meal([of(_onion, 150, 1), of(_oil, 20, 3)], portions: 5),
      );
      String names(List<OpenIngredient> its) =>
          its.map((it) => it.foodName).join(' ');
      expect(changes.isEmpty, isFalse);
      expect(names(changes.added), 'oil');
      expect(names(changes.takenOut), 'beef');
      expect(names(changes.otherAmounts), 'onion');
      expect(changes.portions, (before: 4, now: 5));
      expect(changes.finishedGrams, (now: null));
      expect(changes.otherValues, isEmpty);

      final corrected = _new('onion', example.oil, 0);
      changes = RecipeChanges(
        from: before,
        to: meal([
          of(_beef, 500, 0),
          of(_onion, 100, 1),
          of(corrected, 50, 3),
        ], finishedGrams: 600),
      );
      expect(changes.isEmpty, isFalse);
      expect(names(changes.otherValues), 'onion');
      expect(changes.otherAmounts, isEmpty);

      // The same amounts and the same values, but the other way round.
      changes = RecipeChanges(
        from: meal([of(_onion, 100, 1), of(corrected, 50, 2)]),
        to: meal([of(_onion, 50, 1), of(corrected, 100, 2)]),
      );
      expect(changes.isEmpty, isFalse);
      expect(names(changes.otherValues), 'onion');
    });
  });

  test('calories of the list: unknown and at least are never a number of '
      'their own', () async {
    Future<void> put(String name, Map<Nutrient, Amount> second) async {
      final meal = await meals.start(_new('a', example.onion, 100));
      await meals.add(meal.id, _new('b', Nutrients(second), 100));
      await recipes.save(meal.id, name, portions: 2);
    }

    await put('at least', {Nutrient.fat: Amount.known(1)});
    await put('known', {Nutrient.calories: Amount.known(10)});
    await db.write(
      (change) => change.insert(SyncedTable.recipe, {
        'kind': 'saved',
        'name': 'empty',
        'portions': 4.0,
      }),
    );
    final all = await recipes.readAll();
    final values = await recipes.readValues(all);
    expect(
      {for (final it in all) it.name: values[it.id]![Nutrient.calories]},
      {
        'at least': Amount.atLeast(15),
        'known': Amount.known(20),
        'empty': const Amount.unknown(),
      },
    );
  });

  test('what is in the bin is in no list', () async {
    final id = await chili();
    await recipes.copy(id, 'Chili');
    await db.write((change) => change.delete(SyncedTable.recipe, id));
    expect(await recipes.readAll(), hasLength(1));
  });

  group('several days', () {
    const week = (portions: 21, mealsPerDay: 3);
    List<Object?> days(OpenMeal meal) => [
      meal.portions,
      meal.mealsPerDay,
      meal.days,
    ];

    test('go with the meal into the bin and back, into the recipe and its '
        'copies, and are there after a restart', () async {
      var meal = await meals.start(_beef);
      expect(days(meal), [1, null, null]);
      expect(meal.perDay, isNull);
      meal = await meals.setDivision(meal.id, week);
      meal = await meals.add(meal.id, _onion);
      expect(days(meal), [21, 3, 7]);
      await restart();
      expect(days((await meals.read())!), [21, 3, 7]);

      await meals.start(_oil);
      await meals.bringBack(meal.id);
      await recipes.save(meal.id, 'Prep');
      final copy = await recipes.copy(meal.id, 'Prep (copy)');
      await restart();
      for (final id in [meal.id, copy]) {
        expect(days((await recipes.read(id)).meal), [21, 3, 7]);
        expect(days((await recipes.change(id)).draft), [21, 3, 7]);
      }
    });

    test('are a change of a recipe like any other', () async {
      final id = await chili();
      final (:recipe, :draft) = await recipes.change(id);
      // The same number of portions, now for 2 days.
      final changed = await meals.setDivision(draft.id, (
        portions: 4,
        mealsPerDay: 2,
      ));
      final changes = RecipeChanges(from: recipe.meal, to: changed);
      expect(changes.isEmpty, isFalse);
      expect(changes.portions, isNull);
      expect(changes.mealsPerDay, (now: 2, days: 2));
      await restart();
      expect((await recipes.readAll()).single.isChanged, isTrue);
      expect(days((await recipes.read(id)).meal), [4, null, null]);
      await recipes.keep(draft.id);
      expect(days((await recipes.read(id)).meal), [4, 2, 2]);

      // Ended again, and kept with a number that was not stored yet.
      final again = await recipes.change(id);
      await meals.setPortions(again.draft.id, 4);
      await recipes.keep(again.draft.id, portions: 6);
      expect(days((await recipes.read(id)).meal), [6, null, null]);
    });

    test('are never a wrong number of days', () async {
      final meal = await meals.start(_beef);
      Future<OpenMeal> stored(num portions, int mealsPerDay) async {
        await db.write(
          (change) => change.update(SyncedTable.recipe, meal.id, {
            'portions': portions,
            'meals_per_day': mealsPerDay,
          }),
        );
        return (await meals.read())!;
      }

      // 7 days and one portion more. A day still has 3 of them.
      final uneven = await stored(22, 3);
      expect(days(uneven), [22, 3, null]);
      expect(
        (uneven.perDay![Nutrient.calories] as KnownAmount).value,
        closeTo(1060 * 3 / 22, 1e-9),
      );
      // Not even one day.
      expect(days(await stored(2, 3)), [2, null, null]);
      expect(days(await stored(999, 999)), [999, 999, 1]);
      // 1,500 portions from elsewhere count as 999.
      expect(days(await stored(1500, 500)), [999, 500, null]);
      // The number of meals a day does not come back with more portions.
      await stored(2, 3);
      await meals.setPortions(meal.id, 3);
      expect(days((await meals.read())!), [3, null, null]);
    });
  });

  group('for another number of portions', () {
    OpenMeal scaled(OpenMeal meal, int portions) =>
        meal.scaledTo((portions: portions, mealsPerDay: null));
    Future<List<String>> bin() async => [
      for (final row in await db.select(
        "SELECT name FROM recipe WHERE deleted_at IS NOT NULL AND kind = 'saved'",
      ))
        '${row['name']}',
    ];

    test('a new recipe has the amounts, and the old one stays', () async {
      final id = await chili();
      final seen = (await recipes.read(id)).meal;
      final other = await recipes.saveScaled(seen, scaled(seen, 6), 'For six');
      await restart();
      expect(await recipe(id), saved);
      expect(await recipe(other), [
        'For six',
        6,
        null,
        'beef 750.0',
        'onion 240.0',
      ]);
      expect(await recipes.readAll(), hasLength(2));
      expect(await bin(), isEmpty);
    });

    test('instead of the old one, which can be brought back', () async {
      final id = await chili();
      final seen = (await recipes.read(id)).meal;
      await recipes.replace(seen, scaled(seen, 6));
      await restart();
      expect(await recipe(id), ['Chili', 6, null, 'beef 750.0', 'onion 240.0']);
      expect(await recipes.readAll(), hasLength(1));
      expect(await bin(), ['Chili']);
      final before =
          (await db.select(
                'SELECT id FROM recipe WHERE deleted_at IS NOT NULL',
              )).single['id']!
              as String;
      await db.write((change) => change.restore(SyncedTable.recipe, before));
      expect(await recipe(before), saved);
      expect(await recipe(id), ['Chili', 6, null, 'beef 750.0', 'onion 240.0']);
    });

    test('nothing is stored if the recipe is no longer as it was seen, is '
        'gone, or has changes that somebody began', () async {
      final id = await chili();
      final seen = (await recipes.read(id)).meal;
      Future<void> expectRefused({bool isNewToo = true}) async {
        final before = await db.select('SELECT * FROM recipe_ingredient');
        await expectLater(
          recipes.replace(seen, scaled(seen, 6)),
          throwsA(isA<StoreException>()),
        );
        if (isNewToo) {
          await expectLater(
            recipes.saveScaled(seen, scaled(seen, 6), 'For six'),
            throwsA(isA<StoreException>()),
          );
        }
        expect(await db.select('SELECT * FROM recipe_ingredient'), before);
      }

      final (recipe: _, :draft) = await recipes.change(id);
      await meals.setGrams(draft.id, draft.ingredients.last.id, 200);
      await expectRefused(isNewToo: false);
      await recipes.keep(draft.id);
      await expectRefused();
      await recipes.delete(id);
      await expectRefused();
    });

    test('changes that are none yet do not come back with the old '
        'amounts', () async {
      final id = await chili();
      await recipes.change(id);
      final seen = (await recipes.read(id)).meal;
      await recipes.replace(seen, scaled(seen, 6));
      final (recipe: _, :draft) = await recipes.change(id);
      expect(shown(draft), [6, null, 'beef 750.0', 'onion 240.0']);
    });
  });
}
