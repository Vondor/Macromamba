// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'store_helper.dart';

Nutrients _values(double calories, {double? protein}) => Nutrients({
  Nutrient.calories: Amount.known(calories),
  if (protein != null) Nutrient.protein: Amount.known(protein),
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late AppDatabase db;
  late OwnFoodStore foods;
  late OpenMealStore meals;
  late RecipeStore recipes;

  Future<void> openAgain() async {
    db = await openStore(folder);
    foods = OwnFoodStore(db);
    meals = OpenMealStore(db);
    recipes = RecipeStore(db);
  }

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-own-foods');
    await openAgain();
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  NewIngredient of(Food food, double grams) => (
    foodSource: food.source,
    foodKey: food.key,
    foodName: switch (food) {
      OwnFood(:final name) || Product(:final name) => name,
      _ => throw UnsupportedError(food.code),
    },
    per100Grams: food.per100Grams,
    grams: grams,
  );
  const beef = (
    foodSource: 'basic',
    foodKey: 'BEEF',
    foodName: 'beef',
    grams: 500.0,
  );
  NewIngredient basic() => (
    foodSource: beef.foodSource,
    foodKey: beef.foodKey,
    foodName: beef.foodName,
    per100Grams: example.beef,
    grams: beef.grams,
  );

  /// Names and calories of what is in a meal.
  List<String> shown(OpenMeal meal) => [
    for (final it in meal.ingredients)
      '${it.foodName} ${it.grams.round()} g '
          '${it.ingredient.per100Grams[Nutrient.calories]}',
  ];

  test('a food is read as it was stored: unknown, 0 and traces', () async {
    final typed = Nutrients({
      Nutrient.calories: Amount.known(341.5),
      Nutrient.fat: Amount.known(0),
      Nutrient.protein: const Amount.unknown(),
      Nutrient.salt: const Amount.traces(),
    });
    final food = await foods.add('Example pasta', typed);
    await db.close();
    await openAgain();
    final read = (await foods.readAll()).single;
    expect(
      (read.id, read.name, read.code),
      (food.id, 'Example pasta', 'own:${food.id}'),
    );
    expect(read.copiedFromSource, isNull);
    for (final it in [food, read]) {
      expect(it.per100Grams.isSameAs(typed), isTrue);
      expect(it.per100Grams[Nutrient.fat], Amount.known(0));
      expect(it.per100Grams[Nutrient.protein], const Amount.unknown());
      expect(it.per100Grams[Nutrient.iron], const Amount.unknown());
      expect(it.per100Grams[Nutrient.salt], const Amount.traces());
    }
  });

  test('a copy keeps all values of its original, which stays', () async {
    final all = await openBasicFoods();
    final butter = all['Q611000']!;
    final before = butter.per100Grams;
    final copy = await foods.add('Butter (copy)', before, copyOf: butter);
    final changed = await foods.change(
      copy,
      'Butter, mine',
      Nutrients({
        for (final it in before.nutrients) it: before[it],
        Nutrient.fat: Amount.known(70),
      }),
    );
    final read = (await foods.readAll()).single;
    for (final it in [changed, read]) {
      expect((it.copiedFromSource, it.copiedFromKey), ('basic', 'Q611000'));
      expect(it.per100Grams[Nutrient.fat], Amount.known(70));
      for (final nutrient in Nutrient.all) {
        if (nutrient == Nutrient.fat) continue;
        expect(it.per100Grams[nutrient], before[nutrient]);
      }
    }
    expect(butter.per100Grams.isSameAs(before), isTrue);
  });

  group('a changed food', () {
    late OwnFood pasta;
    late String saved;
    late String away;
    setUp(() async {
      pasta = await foods.add('Pasta', _values(300, protein: 20));
      var meal = await meals.start(of(pasta, 200));
      meal = await meals.add(meal.id, basic());
      await meals.setFinishedGrams(meal.id, 650);
      await recipes.save(meal.id, 'Lunch', portions: 2);
      saved = meal.id;
      away = await recipes.copy(saved, 'Old lunch');
      await db.write((change) => change.delete(SyncedTable.recipe, away));
    });

    Future<Map<String, (Object?, Object?)>> editedNumbers() async => {
      for (final row in await db.select(
        'SELECT id, change_no, edited_no, edited_at FROM recipe',
      ))
        row['id']! as String: (row['edited_no'], row['edited_at']),
    };

    test('is changed in every meal, recipe and version, and only there; '
        'weights stay and no recipe counts as edited', () async {
      final other = await foods.add('Other', _values(100));
      final (recipe: _, :draft) = await recipes.change(saved);
      await meals.setGrams(draft.id, draft.ingredients.first.id, 250);
      final openMeal = await meals.start(of(pasta, 80));
      await meals.add(openMeal.id, of(other, 10));
      final edited = await editedNumbers();

      await foods.change(pasta, 'Pasta, new', _values(350));
      expect(shown((await recipes.read(saved)).meal), [
        'Pasta, new 200 g ${Amount.known(350)}',
        'beef 500 g ${example.beef[Nutrient.calories]}',
      ]);
      expect((await recipes.read(saved)).meal.finishedGrams, 650);
      expect(shown((await recipes.change(saved)).draft), [
        'Pasta, new 250 g ${Amount.known(350)}',
        'beef 500 g ${example.beef[Nutrient.calories]}',
      ]);
      expect(shown((await meals.read())!), [
        'Pasta, new 80 g ${Amount.known(350)}',
        'Other 10 g ${Amount.known(100)}',
      ]);
      expect(await editedNumbers(), edited);
      // Unknown now, although it was known.
      expect(
        (await meals.read())!.ingredients.first.ingredient.per100Grams[Nutrient
            .protein],
        const Amount.unknown(),
      );
      // What comes back from the bin has the new values too.
      await db.write((change) => change.restore(SyncedTable.recipe, away));
      expect(
        shown((await recipes.read(away)).meal).first,
        'Pasta, new 200 g ${Amount.known(350)}',
      );
    });

    test('takes the place of a product everywhere, or nowhere', () async {
      final product = await ProductStore(db)
          .keep('2900000000018', 'Biscuits', _values(452));
      await meals.start(of(product, 50));
      final users = await foods.usersOf(product);
      expect(users.recipes, isEmpty);
      expect(users.isInOpenMeal, isTrue);
      final edited = await editedNumbers();
      Future<OwnFood> correct(OwnFoodStore store) => store.add(
        'Better biscuits',
        _values(460),
        copyOf: product,
        barcode: product.barcode,
        takesPlace: true,
      );
      await expectLater(
        correct(OwnFoodStore(_FailsAtTheEnd(db))),
        throwsA(isA<StoreException>()),
      );
      expect((await foods.usersOf(product)).isInOpenMeal, isTrue);

      final own = await correct(foods);
      expect((await foods.usersOf(product)).isInOpenMeal, isFalse);
      expect((await foods.usersOf(own)).isInOpenMeal, isTrue);
      expect(shown((await meals.read())!), [
        'Better biscuits 50 g ${Amount.known(460)}',
      ]);
      // Nobody has edited the meal.
      expect(await editedNumbers(), edited);
      // Beside it, nothing changes.
      await foods.add('Third', _values(1), copyOf: own);
      expect((await foods.usersOf(own)).isInOpenMeal, isTrue);
    });

    test('is changed everywhere or nowhere', () async {
      final failing = OwnFoodStore(_FailsAtTheEnd(db));
      await expectLater(
        failing.change(pasta, 'Pasta, new', _values(350)),
        throwsA(isA<StoreException>()),
      );
      expect((await foods.readAll()).single.name, 'Pasta');
      expect(
        shown((await recipes.read(saved)).meal).first,
        'Pasta 200 g ${Amount.known(300)}',
      );
    });

    test('keeps values that only a later version knows', () async {
      await db.write(
        (change) => change.update(SyncedTable.food, pasta.id, {
          'nutrients': encodeNutrients({
            'ENERCC': const NutrientValue.exact(300),
            'NEWONE': const NutrientValue.exact(7),
          }),
        }),
      );
      await foods.change(pasta, 'Pasta', _values(350));
      for (final table in ['food', 'recipe_ingredient']) {
        final row = await db.select(
          "SELECT nutrients FROM $table WHERE nutrients LIKE '%NEWONE%'",
        );
        expect(row, isNotEmpty, reason: table);
        final nutrients = decodeNutrients(row.first['nutrients']! as String);
        expect(nutrients['NEWONE'], const NutrientValue.exact(7));
        expect(nutrients['ENERCC'], const NutrientValue.exact(350));
      }
    });

    test('was deleted meanwhile: an error, and nothing changes', () async {
      await foods.delete(pasta);
      await expectLater(
        foods.change(pasta, 'Pasta, new', _values(350)),
        throwsA(isA<StoreException>()),
      );
      expect(
        shown((await recipes.read(saved)).meal).first,
        'Pasta 200 g ${Amount.known(300)}',
      );
    });

    test('says what it is in: a recipe once, no bin', () async {
      Future<(String, bool)> users() async {
        final it = await foods.usersOf(pasta);
        return (([...it.recipes]..sort()).join(', '), it.isInOpenMeal);
      }

      expect(await users(), ('Lunch', false));
      // Changes that somebody has begun count as their recipe.
      final (recipe: _, :draft) = await recipes.change(saved);
      expect(await users(), ('Lunch', false));
      // Also when the food is only in one of the two.
      await meals.takeOut(draft.id, draft.ingredients.first.id);
      expect(await users(), ('Lunch', false));
      final open = await meals.start(of(pasta, 80));
      expect(await users(), ('Lunch', true));
      await meals.takeOut(open.id, open.ingredients.first.id);
      expect(await users(), ('Lunch', false));
      await recipes.copy(saved, 'Second');
      expect(await users(), ('Lunch, Second', false));
      await db.write((change) => change.delete(SyncedTable.recipe, saved));
      expect(await users(), ('Second', false));
    });
  });

  test('a deleted food lies in the bin, stays in its meals, and can come '
      'back', () async {
    final pasta = await foods.add('Pasta', _values(300));
    final open = await meals.start(of(pasta, 200));
    await foods.delete(pasta);
    await db.close();
    await openAgain();
    expect(await foods.readAll(), isEmpty);
    expect(shown((await meals.read())!), ['Pasta 200 g ${Amount.known(300)}']);
    final row = (await db.select('SELECT * FROM food')).single;
    expect(row['deleted_at'], isNotNull);
    await foods.restore(pasta);
    final back = (await foods.readAll()).single;
    expect((back.id, back.name), (pasta.id, 'Pasta'));
    expect(back.per100Grams.isSameAs(pasta.per100Grams), isTrue);
    expect((await meals.read())!.id, open.id);
  });

  test('of two corrections of a package only one counts, also when the deleted '
      'one comes back', () async {
    const barcode = '2900000000018';
    final product = await ProductStore(db)
        .keep(barcode, 'Biscuits', _values(452));
    Future<OwnFood> correct(String name) =>
        foods.add(name, _values(460), copyOf: product, barcode: barcode);
    Future<Map<String, String?>> barcodes() async => {
      for (final it in await foods.readAll()) it.name: it.barcode,
    };
    final first = await correct('First');
    await foods.delete(first);
    final second = await correct('Second');
    await foods.bringBack(first.id);
    expect(await barcodes(), {'First': null, 'Second': barcode});
    // Without another one it keeps its barcode.
    await foods.delete(second);
    await foods.bringBack(second.id);
    expect(await barcodes(), {'First': null, 'Second': barcode});
    expect((await foods.readAll()).first.copiedFromKey, product.key);
  });
}

/// Everything is written, and then the phone is full.
class _FailsAtTheEnd implements AppDatabase {
  _FailsAtTheEnd(this._real);

  final AppDatabase _real;

  @override
  Future<T> write<T>(Future<T> Function(Change change) action) =>
      _real.write((change) async {
        await action(change);
        throw const StoreException(StoreProblem.other);
      });

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
