// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/recipes.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';

import '../data/store_helper.dart';
import '../domain/nutrition/example_foods.dart' as example;
import '../screens/cook_harness.dart';

/// Lets the list and the calories be read slowly or not at all.
class _Store extends TestStore {
  _Store(super.real);

  Completer<void>? listSlowly;
  var hasCalories = true;
  var caloriesAsked = 0;

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (sql.contains('r.name, r.portions, f.id')) await listSlowly?.future;
    if (sql.contains('nutrients') && sql.contains(' IN (')) {
      caloriesAsked++;
      if (!hasCalories) throw const StoreException(StoreProblem.other);
    }
    return super.select(sql, arguments);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory folder;
  late _Store store;
  late Recipes recipes;
  late String id;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-recipes');
    store = _Store(await openStore(folder));
    final meal = await OpenMealStore(store).start((
      foodSource: 'basic',
      foodKey: 'ONION',
      foodName: 'onion',
      per100Grams: example.onion,
      grams: 500,
    ));
    id = meal.id;
    await RecipeStore(store).save(id, 'Onions');
    recipes = Recipes(store);
  });
  tearDown(() async {
    recipes.dispose();
    await store.real.close();
    folder.deleteSync(recursive: true);
  });

  Amount? calories() =>
      recipes.valuesAt(recipes.find(''), 0)?[Nutrient.calories];
  Future<void> wait() =>
      Future<void>.delayed(const Duration(milliseconds: 100));

  test('calories asked for while the list is read are those of the new number '
      'of portions', () async {
    await recipes.load();
    calories();
    await wait();
    expect(calories(), Amount.known(150));

    final (recipe: _, :changing) = await recipes.change(id);
    addTearDown(changing.dispose);
    await changing.setPortions(5);
    store.listSlowly = Completer();
    final kept = recipes.keep(id, changing);
    await wait();
    // The page is drawn again while the old list is still there.
    expect(recipes.find('').single.portions, 1);
    calories();
    await wait();
    store.listSlowly!.complete();
    await kept;
    calories();
    await wait();
    expect(recipes.find('').single.portions, 5);
    expect(calories(), Amount.known(30));
  });

  test('calories that cannot be read are told, not asked for without end, and '
      'come with the next try', () async {
    store.hasCalories = false;
    await recipes.load();
    // As the page does, which asks whenever it is drawn.
    recipes.addListener(calories);
    calories();
    await wait();
    expect(recipes.problem, StoreProblem.other);
    expect(calories(), isNull);
    expect(store.caloriesAsked, 1);

    await recipes.load();
    await wait();
    expect(recipes.problem, StoreProblem.other);
    expect(store.caloriesAsked, 2);

    store.hasCalories = true;
    await recipes.load();
    await wait();
    expect(recipes.problem, isNull);
    expect(calories(), Amount.known(150));
  });
}
