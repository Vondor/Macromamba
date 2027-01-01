// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/bin_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/pot.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'store_helper.dart';

NewIngredient _basic(String name, Nutrients values, double grams) => (
  foodSource: 'basic',
  foodKey: name.toUpperCase(),
  foodName: name,
  per100Grams: values,
  grams: grams,
);

/// Notes what is read.
class _Counting implements AppDatabase {
  _Counting(this._real);

  final AppDatabase _real;
  final asked = <String>[];

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? values,
  ]) {
    asked.add(sql);
    return _real.select(sql, values);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// The pots with the real store in a real file.
void main() {
  late Directory folder;
  late AppDatabase db;
  late DateTime clock;

  RecipeStore recipes() => RecipeStore(db);
  OpenMealStore meals() => OpenMealStore(db);
  PotStore pots() => PotStore(db, now: () => clock);

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-pot');
    clock = DateTime(2027, 3, 3, 18, 5);
    db = await openStore(folder);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Future<void> restart() async {
    await db.close();
    db = await openStore(folder);
  }

  /// The chicken with rice of docs/BUILD_PLAN.md section 6.
  Future<String> prep({int portions = 14, int? mealsPerDay}) async {
    final its = [
      _basic('Chicken', example.chicken, 2000),
      _basic('Rice', example.rice, 1200),
      _basic('Broccoli', example.broccoli, 1500),
      _basic('Oil', example.oil, 60),
    ];
    var meal = await meals().start(its.first);
    for (final it in its.skip(1)) {
      meal = await meals().add(meal.id, it);
    }
    await meals().setDivision(meal.id, (
      portions: portions,
      mealsPerDay: mealsPerDay,
    ));
    await recipes().save(meal.id, 'Chicken with rice');
    return meal.id;
  }

  Future<String> cook(String recipeId, {OpenMeal? meal}) async {
    final recipe = await recipes().read(recipeId);
    final cooked = meal ?? recipe.meal;
    return pots().cook((
      recipeId: recipeId,
      name: recipe.name,
      meal: cooked,
      division: (portions: cooked.portions, mealsPerDay: cooked.mealsPerDay),
      cookedOn: DateTime(2027, 3),
    ));
  }

  Future<num> left(String id) async => (await pots().read(id)).left.number;

  Future<List<Map<String, Object?>>> rows(String table) =>
      db.select('SELECT * FROM $table ORDER BY change_no, id');

  (int, int) perPortion(Pot pot) {
    double of(Nutrient nutrient) =>
        (pot.meal!.portion[nutrient] as KnownAmount).value;
    return (of(Nutrient.calories).round(), of(Nutrient.protein).round());
  }

  /// What was eaten, computed as docs/DATA_FORMAT.md says.
  double eatenCalories(Map<String, Object?> entry) {
    final whole =
        decodeAmounts(entry['nutrients']! as String)[Nutrient.calories]
            as KnownAmount;
    return whole.value *
        (entry['amount']! as num) /
        (entry['whole_portions']! as num);
  }

  test('14 portions, 5 taken: 9; half a portion more: 8.5; two: 6.5', () async {
    final id = await cook(await prep());
    for (var i = 0; i < 5; i++) {
      await pots().take(id, PotChangeKind.eaten, Portions.one);
    }
    expect(await left(id), 9);
    await pots().take(id, PotChangeKind.eaten, Portions.half);
    expect(await left(id), 8.5);
    await pots().take(id, PotChangeKind.eaten, Portions.two);
    expect(await left(id), 6.5);
    await restart();
    expect(await left(id), 6.5);
    expect(await rows('pot_change'), hasLength(7));
  });

  test('a portion has 524 kcal and 44 g protein, whatever becomes of the '
      'recipe', () async {
    final recipe = await prep();
    final id = await cook(recipe);
    await pots().take(id, PotChangeKind.eaten, Portions.one);
    final before = [await rows('pot'), await rows('day_entry')];
    expect(perPortion(await pots().read(id)), (524, 44));

    final draft = (await recipes().change(recipe)).draft;
    await meals().setGrams(draft.id, draft.ingredients.first.id, 100);
    await meals().setPortions(draft.id, 3);
    await recipes().keep(draft.id);
    await recipes().rename(recipe, 'Something else');
    await recipes().delete(recipe);

    expect([await rows('pot'), await rows('day_entry')], before);
    final pot = await pots().read(id);
    expect(perPortion(pot), (524, 44));
    expect(pot.name, 'Chicken with rice');
    expect(eatenCalories((await rows('day_entry')).single).round(), 524);
  });

  test('all pots at once are what they are one by one, and that other devices '
      'are there is asked once', () async {
    final recipe = await prep();
    for (var i = 0; i < 4; i++) {
      await cook(recipe);
      clock = clock.add(const Duration(minutes: 1));
    }
    final counting = _Counting(db);
    final all = await PotStore(counting, now: () => clock).readAll();
    expect(all, hasLength(4));
    for (final pot in all) {
      final one = await pots().read(pot.id);
      expect(pot.left, one.left);
      expect(perPortion(pot), perPortion(one));
      expect(perPortion(pot), (524, 44));
    }
    expect(counting.asked.where((it) => it.contains('sync_state')), [anything]);
  });

  test('a changed own food changes no pot', () async {
    final foods = OwnFoodStore(db);
    final sauce = await foods.add(
      'Sauce',
      Nutrients({Nutrient.calories: Amount.known(100)}),
    );
    final meal = await meals().start((
      foodSource: sauce.source,
      foodKey: sauce.key,
      foodName: sauce.name,
      per100Grams: sauce.per100Grams,
      grams: 200,
    ));
    await recipes().save(meal.id, 'Sauce');
    final id = await cook(meal.id);
    await foods.change(
      sauce,
      'Other sauce',
      Nutrients({Nutrient.calories: Amount.known(900)}),
    );
    final it = (await pots().read(id)).meal!.ingredients.single;
    expect(it.foodName, 'Sauce');
    expect(it.ingredient.per100Grams[Nutrient.calories], Amount.known(100));
    // Unknown stays unknown.
    expect(
      (await pots().read(id)).meal!.portion[Nutrient.protein],
      const Amount.unknown(),
    );
  });

  test('what is eaten is noted for its day, once, and nothing else', () async {
    final id = await cook(await prep());
    final change = await pots().take(id, PotChangeKind.eaten, Portions.half);
    await pots().take(id, PotChangeKind.given, Portions.one);
    await pots().throwRest(id);
    await pots().count(id, Portions.two);
    final entry = (await rows('day_entry')).single;
    expect(entry, containsPair('pot_change_id', change));
    expect(entry, containsPair('source_key', id));
    expect(entry, containsPair('kind', 'pot'));
    expect(entry, containsPair('name', 'Chicken with rice'));
    expect(entry, containsPair('day', '2027-03-03'));
    expect(entry, containsPair('time', '18:05'));
    expect(entry, containsPair('amount', 0.5));
    expect(entry, containsPair('unit', 'portion'));
    expect(entry, containsPair('grams', null));
    expect(eatenCalories(entry).round(), 262);

    await pots().undo(change);
    expect((await rows('day_entry')).single['deleted_at'], isNotNull);
    expect(
      (await rows('pot_change')).where((it) => it['deleted_at'] != null),
      hasLength(1),
    );
  });

  test('somebody else ate one: one less, and nothing is noted', () async {
    final id = await cook(await prep());
    await pots().take(id, PotChangeKind.given, Portions.one);
    expect(await left(id), 13);
    expect(await rows('day_entry'), isEmpty);
  });

  test('throwing the rest away leaves 0 and can be undone', () async {
    final id = await cook(await prep());
    await pots().take(id, PotChangeKind.eaten, Portions.half);
    final change = await pots().throwRest(id);
    expect(await left(id), 0);
    // Nothing more to throw away.
    expect(await pots().throwRest(id), isNull);
    await restart();
    await pots().undo(change!);
    expect(await left(id), 13.5);
  });

  test('more than is left is taken, but never shown below 0', () async {
    final id = await cook(await prep(portions: 1));
    await pots().take(id, PotChangeKind.eaten, Portions.two);
    final pot = await pots().read(id);
    expect(pot.left, Portions.none);
    expect(pot.isEmpty, isTrue);
    expect((await rows('day_entry')).single['amount'], 2);
    // A count then is what counts.
    await pots().count(id, Portions.one);
    expect(await left(id), 1);
  });

  test(
    'a count is a row of its own and changes nothing that was eaten',
    () async {
      final id = await cook(await prep());
      for (var i = 0; i < 5; i++) {
        await pots().take(id, PotChangeKind.eaten, Portions.one);
      }
      final before = await rows('pot_change');
      final entries = await rows('day_entry');
      await pots().count(id, const Portions.whole(8));
      expect(await left(id), 8);
      // By a clock that is behind by now.
      clock = clock.subtract(const Duration(days: 1));
      await pots().count(id, const Portions.whole(7));
      expect(await left(id), 7);
      await pots().take(id, PotChangeKind.eaten, Portions.one);
      expect(await left(id), 6);

      final after = await rows('pot_change');
      expect(after.take(5), before);
      expect(
        [for (final it in after.skip(5).take(2)) it['kind']],
        ['corrected', 'corrected'],
      );
      expect([for (final it in after.skip(5).take(2)) it['portions']], [1, 2]);
      expect((await rows('day_entry')).take(5), entries);
    },
  );

  test(
    'the last change is the one made last, whatever the clock says',
    () async {
      Future<void> phone(DateTime now, {String? other}) async {
        await db.close();
        db = await openStore(
          folder,
          now: now,
          idFolder: other == null ? null : Directory('${folder.path}/$other'),
        );
      }

      Future<List<String>> lastFirst(String id) async {
        final pot = await pots().read(id);
        final again = (await pots().readAll()).single;
        final ids = [for (final it in pot.changes) it.id];
        expect([for (final it in again.changes) it.id], ids);
        return ids;
      }

      await phone(DateTime(2027, 3, 10));
      final id = await cook(await prep());
      final eaten = await pots().take(id, PotChangeKind.eaten, Portions.one);
      // Set back, as when a wrong date is corrected.
      await phone(DateTime(2027, 3, 5));
      final given = await pots().take(id, PotChangeKind.given, Portions.two);
      final counted = await pots().count(id, const Portions.whole(5));
      expect(await lastFirst(id), [counted, given, eaten]);
      expect((await pots().read(id)).changes.first.counted?.number, 5);

      // Between two devices the moment decides, as everywhere.
      await phone(DateTime(2027, 3, 9), other: 'tablet');
      final before = await pots().take(id, PotChangeKind.eaten, Portions.half);
      expect(await lastFirst(id), [counted, given, eaten, before]);
      await phone(DateTime(2027, 3, 11), other: 'tablet');
      final after = await pots().take(id, PotChangeKind.eaten, Portions.half);
      expect(await lastFirst(id), [after, counted, given, eaten, before]);
    },
  );

  test('of a food with unknown values nothing is noted as 0', () async {
    final meal = await meals().start(
      _basic(
        'Mystery jam',
        Nutrients({
          Nutrient.calories: Amount.atLeast(100),
          Nutrient.fat: Amount.known(10),
        }),
        200,
      ),
    );
    await meals().add(meal.id, _basic('Oil', example.oil, 10));
    await recipes().save(meal.id, 'Jam');
    final id = await cook(meal.id);
    await pots().take(id, PotChangeKind.eaten, Portions.one);
    final text = (await rows('day_entry')).single['nutrients']! as String;
    final values = decodeAmounts(text);
    expect(values[Nutrient.calories], isA<AtLeastAmount>());
    expect(values[Nutrient.fat], isA<KnownAmount>());
    // One of the two foods has it, the other doesn't say.
    expect(values[Nutrient.protein], isNot(isA<KnownAmount>()));
    // Neither food says it.
    expect(values[Nutrient.iron], const Amount.unknown());
    final json = jsonDecode(text) as Map<String, Object?>;
    expect(json[Nutrient.iron.code], isNull);
    expect(json.values, isNot(contains(0)));
  });

  test('0 can be counted, and undone', () async {
    final id = await cook(await prep());
    final change = await pots().count(id, Portions.none);
    expect(await left(id), 0);
    await pots().undo(change);
    expect(await left(id), 14);
  });

  test('other amounts in the pot leave the recipe alone', () async {
    final recipe = await prep();
    final before = [await rows('recipe'), await rows('recipe_ingredient')];
    final meal = (await recipes().read(recipe)).meal;
    final other = OpenMeal(
      id: meal.id,
      portions: 7,
      ingredients: [
        OpenIngredient(
          id: 'new',
          position: 9,
          foodSource: 'basic',
          foodKey: 'BUTTER',
          foodName: 'Butter',
          ingredient: example.ingredient(example.butter, 100),
        ),
        ...meal.ingredients.skip(1),
      ],
    );
    final id = await cook(recipe, meal: other);
    final pot = await pots().read(id);
    expect(
      [for (final it in pot.meal!.ingredients) '${it.foodName} ${it.grams}'],
      ['Butter 100.0', 'Rice 1200.0', 'Broccoli 1500.0', 'Oil 60.0'],
    );
    expect(pot.portions.number, 7);
    expect([await rows('recipe'), await rows('recipe_ingredient')], before);
  });

  test('a nutrient that this version does not know comes along', () async {
    final recipe = await prep();
    final row = (await rows('recipe_ingredient')).first;
    final nutrients = {
      ...jsonDecode(row['nutrients']! as String) as Map<String, Object?>,
      'NEWONE': 5,
    };
    await db.write(
      (change) => change.update(
        SyncedTable.recipeIngredient,
        row['id']! as String,
        {'nutrients': jsonEncode(nutrients)},
      ),
    );
    await cook(recipe);
    expect((await rows('pot')).single['ingredients'], contains('NEWONE'));
  });

  test('saving a meal that was cooked makes both or neither', () async {
    final meal = await meals().start(_basic('Oil', example.oil, 10));
    await db.write((change) async {
      await change.delete(
        SyncedTable.recipeIngredient,
        meal.ingredients.single.id,
      );
    });
    // Nothing can be said about a pot without foods.
    await expectLater(
      recipes().save(meal.id, 'Oil', cookedOn: clock),
      throwsA(isA<StoreException>()),
    );
    expect(await recipes().readAll(), isEmpty);
    expect(await pots().readAll(), isEmpty);

    await meals().putBack(meal.id, meal.ingredients.single.id);
    await recipes().save(meal.id, 'Oil', portions: 3, cookedOn: clock);
    final pot = (await pots().readAll()).single;
    expect((pot.name, pot.left.number), ('Oil', 3));
    expect(pot.cookedOn, DateTime(2027, 3, 3));
    expect((await rows('pot')).single['recipe_id'], meal.id);
  });

  test('all pots, the oldest first, with the days that they last', () async {
    final recipe = await prep(portions: 21, mealsPerDay: 3);
    final young = await cook(recipe);
    final read = await recipes().read(recipe);
    final old = await pots().cook((
      recipeId: recipe,
      name: 'Old',
      meal: read.meal,
      division: (portions: 2, mealsPerDay: null),
      cookedOn: DateTime(2027, 2, 20),
    ));
    await pots().count(young, const Portions.whole(9));
    await pots().throwRest(old);
    final all = await pots().readAll();
    expect([for (final it in all) it.id], [old, young]);
    expect([for (final it in all) it.daysLeft], [null, 3]);
    expect(all.first.isEmpty, isTrue);
    expect(all.first.changes, hasLength(1));
    expect(all.last.changes.single.kind, PotChangeKind.corrected);
  });

  test('the bin has deleted pots, and brings them back as they were', () async {
    final id = await cook(await prep());
    await pots().take(id, PotChangeKind.eaten, Portions.one);
    final undone = await pots().take(id, PotChangeKind.eaten, Portions.two);
    await pots().undo(undone);
    await pots().delete(id);
    expect(await pots().readAll(), isEmpty);
    await expectLater(pots().read(id), throwsA(isA<StoreException>()));
    final inBin = await BinStore(db).readAll();
    // What was undone is no thing to bring back.
    expect(
      [for (final it in inBin) (it.kind, it.name)],
      [(BinKind.pot, 'Chicken with rice')],
    );
    await pots().bringBack(id);
    expect(await left(id), 13);
  });

  test('emptying the bin erases a pot with its changes, but not what still '
      'stands on a day', () async {
    final recipe = await prep();
    final kept = await cook(recipe);
    await pots().take(kept, PotChangeKind.eaten, Portions.one);
    final id = await cook(recipe);
    await pots().take(id, PotChangeKind.eaten, Portions.one);
    final undone = await pots().take(id, PotChangeKind.eaten, Portions.two);
    await pots().undo(undone);
    await pots().take(id, PotChangeKind.given, Portions.one);
    await pots().count(id, Portions.half);
    await pots().delete(id);
    await BinStore(db).empty();

    expect((await rows('pot')).single['id'], kept);
    expect([
      for (final it in await rows('pot_change')) (it['pot_id'], it['kind']),
    ], unorderedEquals([(kept, 'eaten'), (id, 'eaten')]));
    final entries = await rows('day_entry');
    expect([for (final it in entries) it['source_key']], [kept, id]);
    expect(eatenCalories(entries.last).round(), 524);
    expect(await left(kept), 13);
    // The entry of the day that was taken back, and the pot. Its changes go
    // without one, as the ingredients of a recipe.
    final erased = await rows('erased');
    expect({for (final it in erased) it['table_name']}, {'pot', 'day_entry'});
    expect(erased, hasLength(2));
  });

  test('nothing of a change is there if it fails', () async {
    final id = await cook(await prep());
    await expectLater(
      db.write((change) async {
        await change.insert(SyncedTable.potChange, {
          'pot_id': id,
          'kind': 'eaten',
          'portions': 1,
          'day': '2027-03-01',
          'time': '12:00',
        });
        throw const StoreException(StoreProblem.other);
      }),
      throwsA(isA<StoreException>()),
    );
    await expectLater(
      pots().take(id, PotChangeKind.eaten, Portions.none),
      throwsArgumentError,
    );
    expect(await rows('pot_change'), isEmpty);
    expect(await left(id), 14);
  });
}
