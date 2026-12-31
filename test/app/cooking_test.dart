// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/cooking.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

import '../data/store_helper.dart';
import '../domain/nutrition/example_foods.dart' as example;

/// The real store, in which each change waits for a moment before it begins
/// and after it is done, and some fail at their very end.
class _SlowStore implements AppDatabase {
  _SlowStore(this.real, this.random);

  final AppDatabase real;
  final Random random;
  var failing = 0.0;
  var readsFail = false;
  var failed = 0;

  Future<void> _wait() =>
      Future.delayed(Duration(microseconds: random.nextInt(3000)));

  @override
  Future<T> write<T>(Future<T> Function(Change change) action) async {
    final fails = random.nextDouble() < failing;
    await _wait();
    final result = await real.write((change) async {
      final result = await action(change);
      if (fails) {
        failed++;
        throw const StoreException(StoreProblem.diskFull);
      }
      return result;
    });
    await _wait();
    return result;
  }

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (readsFail) throw const StoreException(StoreProblem.other);
    return real.select(sql, arguments);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

NewIngredient _new(String name, {double grams = 100}) => (
  foodSource: 'basic',
  foodKey: name.toUpperCase(),
  foodName: name,
  per100Grams: example.onion,
  grams: grams,
);

List<String>? _shown(OpenMeal? meal) => meal == null
    ? null
    : [
        meal.id,
        '${meal.portions} portions, ${meal.mealsPerDay} a day',
        '${meal.finishedGrams} finished',
        for (final it in meal.ingredients)
          '${it.id} ${it.foodName} ${it.grams}',
      ];

void main() {
  late Directory folder;
  late AppDatabase db;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-cooking');
    db = await openStore(folder);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Future<Cooking> begin(AppDatabase store) async {
    final cooking = Cooking(store);
    addTearDown(cooking.dispose);
    await cooking.load();
    return cooking;
  }

  /// What the pages show is what a new start would read.
  Future<void> expectAsStored(Cooking cooking, String reason) async {
    final meals = OpenMealStore(db);
    expect(_shown(cooking.meal), _shown(await meals.read()), reason: reason);
    expect(
      _shown(cooking.earlier),
      _shown(await meals.readEarlier()),
      reason: reason,
    );
    final open = await db.select(
      "SELECT id FROM recipe WHERE kind = 'draft' AND deleted_at IS NULL",
    );
    expect(open.length, lessThanOrEqualTo(1), reason: reason);
  }

  for (final failing in [0.0, 0.25]) {
    test('random changes that overlap leave the screen as the store is, '
        '${(failing * 100).round()} % of them fail', () async {
      var failed = 0;
      for (var seed = 0; seed < 25; seed++) {
        final random = Random(seed);
        final store = _SlowStore(db, Random(seed + 1000));
        final cooking = await begin(store);
        store.failing = failing;
        final log = <String>[];
        final running = <Future<void>>[];
        var added = 0;
        if (cooking.meal == null) {
          running.add(cooking.start(_new('first')).catchError((_) {}));
        }

        for (var i = 0; i < 40; i++) {
          final inPot = cooking.meal?.ingredients ?? const <OpenIngredient>[];
          final out = cooking.takenOut;
          final (name, change) = switch (random.nextInt(16)) {
            0 => ('start', () => cooking.start(_new('new$i'))),
            1 => ('earlier', cooking.goToEarlier),
            2 || 3 || 4 => (
              'add',
              () {
                added++;
                return cooking.add(_new('food$i'));
              },
            ),
            5 || 6 when inPot.isNotEmpty => (
              'grams',
              () => cooking.setGrams(
                inPot[random.nextInt(inPot.length)],
                i + 1.0,
              ),
            ),
            7 || 8 when inPot.isNotEmpty => (
              'out',
              () => cooking.takeOut(inPot[random.nextInt(inPot.length)]),
            ),
            9 when out.isNotEmpty => (
              'back',
              () => cooking.putBack(out[random.nextInt(out.length)]),
            ),
            12 => ('weight', () => cooking.setFinishedGrams(i + 100.0)),
            13 => ('no weight', () => cooking.setFinishedGrams(null)),
            14 || 15 => (
              'days',
              () => cooking.setDivision((portions: 6, mealsPerDay: 3)),
            ),
            _ => ('portions', () => cooking.setPortions(random.nextInt(9) + 1)),
          };
          log.add(name);
          // A change that fails says so to whoever asked for it.
          running.add(
            change().catchError((Object error) => expect(error, isNotNull)),
          );
          if (random.nextBool()) {
            await Future<void>.delayed(
              Duration(microseconds: random.nextInt(4000)),
            );
          }
        }
        await Future.wait(running);
        failed += store.failed;
        // What could not be stored of the portions goes with the next change.
        store.failing = 0;
        if (cooking.meal == null) await cooking.start(_new('last'));
        await cooking.add(_new('last'));
        expect(cooking.portionsProblem, isNull);
        final reason = 'seed $seed: ${log.join(' ')}';
        await expectAsStored(cooking, reason);
        for (final it in cooking.takenOut) {
          expect(
            cooking.meal!.ingredients.map((it) => it.id),
            isNot(contains(it.id)),
            reason: reason,
          );
          final row = await db.select(
            'SELECT recipe_id FROM recipe_ingredient WHERE id = ?',
            [it.id],
          );
          expect(row.single['recipe_id'], cooking.meal!.id, reason: reason);
        }
        if (failing == 0) {
          final rows = await db.select(
            "SELECT COUNT(*) AS n FROM recipe_ingredient WHERE food_name LIKE 'food%'",
          );
          expect(rows.single['n'], greaterThanOrEqualTo(added));
        }
      }
      expect(failed, failing == 0 ? 0 : greaterThan(50));
    });
  }

  test('a food added while a new meal is being stored goes into the new one, '
      'and one after a failure too', () async {
    final store = _SlowStore(db, Random(1));
    final cooking = await begin(store);
    await cooking.start(_new('rice'));
    final old = cooking.meal!;
    final started = cooking.start(_new('onion'));
    final added = cooking.add(_new('oil'));
    final wrong = expectLater(
      // It belongs to the meal that has gone to the bin by then.
      cooking.takeOut(old.ingredients.single),
      throwsA(isA<StoreException>()),
    );
    final after = cooking.add(_new('salt'));
    await Future.wait([started, added, wrong, after]);
    expect(cooking.meal!.ingredients.map((it) => it.foodName), [
      'onion',
      'oil',
      'salt',
    ]);
    expect(cooking.takenOut, isEmpty);
    expect(cooking.earlier!.ingredients.single.foodName, 'rice');
    await expectAsStored(cooking, 'after all');
  });

  test('a weight that no longer counts is remembered for its own meal, until '
      'there is a new one', () async {
    final cooking = await begin(_SlowStore(db, Random(1)));
    await cooking.start(_new('rice'));
    await cooking.setFinishedGrams(300);
    expect(cooking.meal!.finishedGrams, 300);
    expect(cooking.outdatedGrams, isNull);
    // Two changes at once: the second begins without a weight.
    await Future.wait([cooking.add(_new('oil')), cooking.add(_new('salt'))]);
    expect(cooking.meal!.finishedGrams, isNull);
    expect(cooking.outdatedGrams, 300);
    await cooking.setPortions(3);
    expect(cooking.outdatedGrams, 300);
    await cooking.setFinishedGrams(310);
    expect(cooking.outdatedGrams, isNull);
    await cooking.setFinishedGrams(null);
    expect(cooking.outdatedGrams, isNull);

    await cooking.setFinishedGrams(320);
    await cooking.add(_new('onion'));
    expect(cooking.outdatedGrams, 320);
    await cooking.start(_new('beef'));
    expect(cooking.outdatedGrams, isNull);
    await expectAsStored(cooking, 'after all');
  });

  group('a weight counts again', () {
    late Cooking cooking;
    setUp(() async {
      cooking = await begin(_SlowStore(db, Random(1)));
      await cooking.start(_new('rice'));
      await cooking.add(_new('oil', grams: 20));
      await cooking.setFinishedGrams(300);
    });

    Future<void> expectWeight(double? grams, {double? outdated}) async {
      expect(cooking.meal!.finishedGrams, grams);
      expect(cooking.outdatedGrams, outdated);
      await expectAsStored(cooking, 'the weight');
    }

    test('if the same is in the pot as at the weighing', () async {
      final [rice, oil] = cooking.meal!.ingredients;
      await cooking.setGrams(rice, 150);
      await expectWeight(null, outdated: 300);
      await cooking.takeOut(oil);
      await cooking.setGrams(rice, 100);
      await expectWeight(null, outdated: 300);
      await cooking.putBack(oil);
      await expectWeight(300);

      // Searched for and put in once more, it is the same food.
      await cooking.takeOut(rice);
      await cooking.add(_new('rice', grams: 100.5));
      await expectWeight(null, outdated: 300);
      await cooking.setGrams(cooking.meal!.ingredients.last, 100);
      await expectWeight(300);
    });

    test('of the last weighing only', () async {
      final [rice, _] = cooking.meal!.ingredients;
      await cooking.setGrams(rice, 150);
      await cooking.setFinishedGrams(300);
      await cooking.setGrams(rice, 100);
      await expectWeight(null, outdated: 300);
      await cooking.setGrams(rice, 150);
      await expectWeight(300);
      await cooking.setFinishedGrams(null);
      await cooking.setGrams(rice, 100);
      await cooking.setGrams(rice, 150);
      await expectWeight(null);
    });

    test('and is not offered for what goes into an emptied pot', () async {
      final [rice, oil] = cooking.meal!.ingredients;
      await cooking.takeOut(rice);
      await cooking.takeOut(oil);
      await expectWeight(null);
      await cooking.add(_new('onion'));
      await expectWeight(null);
      await cooking.takeOut(cooking.meal!.ingredients.single);
      // Emptied by mistake.
      await cooking.putBack(oil);
      await expectWeight(null);
      await cooking.putBack(rice);
      await expectWeight(300);
      // From here on as with any other.
      await cooking.takeOut(rice);
      await expectWeight(null, outdated: 300);
    });

    test(
      'and an emptied pot does not hide the offer of the meal before',
      () async {
        await cooking.start(_new('beef'));
        await cooking.setFinishedGrams(80);
        await cooking.takeOut(cooking.meal!.ingredients.single);
        await cooking.goToEarlier();
        await expectWeight(300);
        await cooking.add(_new('salt'));
        await expectWeight(null, outdated: 300);
      },
    );
  });

  test('portions that could not be stored do not come back over the days that '
      'were chosen afterwards', () async {
    final store = _SlowStore(db, Random(1));
    final cooking = await begin(store);
    await cooking.start(_new('rice'));
    store.failing = 1;
    await cooking.setPortions(6);
    expect(cooking.portionsProblem, StoreProblem.diskFull);
    await expectLater(
      cooking.setDivision((portions: 21, mealsPerDay: 3)),
      throwsA(isA<StoreException>()),
    );
    expect(cooking.meal!.portions, 6);
    expect(cooking.meal!.mealsPerDay, isNull);

    store.failing = 0;
    await cooking.setDivision((portions: 21, mealsPerDay: 3));
    await cooking.add(_new('onion'));
    expect(cooking.portionsProblem, isNull);
    expect(cooking.meal!.portions, 21);
    expect(cooking.meal!.days, 7);
    await expectAsStored(cooking, 'with days');

    // Portions without days are chosen without days.
    await cooking.setPortions(20);
    expect(cooking.meal!.mealsPerDay, isNull);
    await expectAsStored(cooking, 'without days');
  });

  test('portions typed but not stored yet stay with their meal', () async {
    final store = _SlowStore(db, Random(1));
    final cooking = await begin(store);
    await cooking.start(_new('rice'));
    unawaited(cooking.setPortions(4));
    await cooking.start(_new('onion'));
    expect(cooking.meal!.portions, 1);
    expect(cooking.earlier!.portions, 4);

    unawaited(cooking.setPortions(3));
    await cooking.goToEarlier();
    expect(cooking.meal!.portions, 4);
    expect(cooking.earlier!.portions, 3);

    // The same if the number could not be stored at first.
    store.failing = 1;
    await cooking.setPortions(6);
    expect(cooking.portionsProblem, StoreProblem.diskFull);
    store.failing = 0;
    await cooking.goToEarlier();
    expect(cooking.portionsProblem, isNull);
    expect(cooking.meal!.portions, 3);
    expect(cooking.earlier!.portions, 6);
    await expectAsStored(cooking, 'after all');
  });

  test('what was taken out keeps its unit when its own food changes', () async {
    final foods = OwnFoodStore(db);
    final broth = await foods.add('Broth', example.oil);
    final cooking = await begin(db);
    final entered = Entered(KitchenUnit.tablespoon, KitchenCount.of(2)!);
    await cooking.start((
      foodSource: broth.source,
      foodKey: broth.key,
      foodName: broth.name,
      per100Grams: broth.per100Grams,
      grams: 30,
    ), entered: entered);
    await cooking.takeOut(cooking.meal!.ingredients.single);
    await cooking.foodChanged(await foods.change(broth, 'Soup', example.onion));
    final out = cooking.takenOut.single;
    expect((out.foodName, out.grams, out.entered), ('Soup', 30, entered));
  });

  test('an own food that takes the place of a product is the same in the pot, '
      'also for a weighing that a change has made useless', () async {
    final product = await ProductStore(db)
        .keep('2900000000018', 'Biscuits', example.rice);
    final cooking = await begin(db);
    await cooking.start(_new('rice'));
    final loose = Cooking.loose(cooking.meal!);
    for (final it in [cooking, loose]) {
      await it.add((
        foodSource: product.source,
        foodKey: product.key,
        foodName: product.name,
        per100Grams: product.per100Grams,
        grams: 30,
      ));
      await it.setFinishedGrams(700);
      await it.takeOut(it.meal!.ingredients.last);
      expect(it.outdatedGrams, 700);
    }
    final own = await OwnFoodStore(db).add(
      'My biscuits',
      example.onion,
      copyOf: product,
      barcode: product.barcode,
      takesPlace: true,
    );
    for (final it in [cooking, loose]) {
      await it.foodChanged(own, before: product);
      final out = it.takenOut.single;
      expect(
        (out.foodSource, out.foodKey, out.foodName),
        ('own', own.id, 'My biscuits'),
      );
    }
    await cooking.putBack(cooking.takenOut.single);
    expect(cooking.meal!.ingredients.last.foodKey, own.id);
    expect(cooking.meal!.finishedGrams, 700);
    await expectAsStored(cooking, 'back in the pot');
  });

  test('a new meal is there even if the way back cannot be read', () async {
    final store = _SlowStore(db, Random(1));
    final cooking = await begin(store);
    await cooking.start(_new('rice'));
    store.readsFail = true;
    await cooking.start(_new('onion'));
    expect(cooking.meal!.ingredients.single.foodName, 'onion');
    expect(cooking.earlier!.ingredients.single.foodName, 'rice');
    await cooking.goToEarlier();
    expect(cooking.earlier!.ingredients.single.foodName, 'onion');
    store.readsFail = false;
    await expectAsStored(cooking, 'after all');
  });

  group('cooking for more', () {
    late Cooking cooking;
    late _SlowStore store;
    List<double> grams() => [
      for (final it in cooking.meal!.ingredients) it.grams,
    ];
    Future<void> cookFor(int portions) =>
        cooking.cookFor((portions: portions, mealsPerDay: null));
    setUp(() async {
      cooking = await begin(store = _SlowStore(db, Random(1)));
      await cooking.start(_new('rice'));
      await cooking.add(
        _new('egg', grams: 26),
        entered: const Entered(KitchenUnit.piece, KitchenCount.half),
      );
      await cooking.setPortions(3);
      await cooking.setFinishedGrams(300);
    });

    test('one number after the other leads back to the first amounts, and to '
        'the weight', () async {
      await cookFor(21);
      expect(grams(), [700, 182]);
      expect('${cooking.meal!.ingredients.last.entered!.count.number}', '3.5');
      expect(cooking.meal!.finishedGrams, isNull);
      // It was the weight of another amount, so nobody is asked about it.
      expect(cooking.outdatedGrams, isNull);
      await expectAsStored(cooking, 'more');
      for (final portions in [1, 7, 999, 2, 3]) {
        await cookFor(portions);
        await expectAsStored(cooking, '$portions');
      }
      expect(grams(), [100, 26]);
      expect(
        cooking.meal!.ingredients.last.entered,
        const Entered(KitchenUnit.piece, KitchenCount.half),
      );
      expect(cooking.meal!.finishedGrams, 300);
    });

    test('what was changed in between is what counts', () async {
      await cookFor(6);
      await cooking.setGrams(cooking.meal!.ingredients.first, 300);
      await cookFor(3);
      expect(grams(), [150, 26]);
      // Dividing does not change the amounts.
      await cooking.setDivision((portions: 6, mealsPerDay: null));
      await cookFor(12);
      expect(grams(), [300, 52]);
    });

    test('what was taken out does not come back with its old amount', () async {
      await cooking.takeOut(cooking.meal!.ingredients.last);
      expect(cooking.takenOut, isNotEmpty);
      await cookFor(6);
      expect(cooking.takenOut, isEmpty);
      expect(grams(), [200]);
    });

    test('a store that fails leaves everything as it was', () async {
      store.failing = 1;
      await expectLater(cookFor(6), throwsA(isA<StoreException>()));
      expect(grams(), [100, 26]);
      expect(cooking.meal!.portions, 3);
      store.failing = 0;
      await cookFor(6);
      expect(grams(), [200, 52]);
      await expectAsStored(cooking, 'after all');
    });
  });
}
