// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// `dart run` compiles the native code of the packages anew whenever the PATH or
// the like is another one than last time, and waits while another process does.
// That takes 40 seconds and more, and a test has 30 without this.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/own_foods.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/bin_store.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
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

final _skyr = [
  _basic('Skyr', example.skyr, 200),
  _basic('Banana', example.banana, 120),
];
final _prep = [
  _basic('Chicken', example.chicken, 2000),
  _basic('Rice', example.rice, 1200),
  _basic('Broccoli', example.broccoli, 1500),
  _basic('Oil', example.oil, 60),
];
List<NewIngredient> _chili({double beef = 500}) => [
  _basic('Beef', example.beef, beef),
  _basic('Beans', example.beans, 255),
  _basic('Tomatoes', example.tomatoes, 400),
  _basic('Onion', example.onion, 160),
  _basic('Oil', example.oil, 20),
  _basic('Rice', example.rice, 250),
];

Future<Eaten> _one(RecipeStore recipes, String id) async {
  final (:name, :meal, isChanged: _) = await recipes.read(id);
  return Eaten.recipe(name, meal);
}

/// A day with the real store in a real file. What is eaten is written as the
/// app does it.
void main() {
  late Directory folder;
  late AppDatabase db;
  late DateTime clock;

  RecipeStore recipes() => RecipeStore(db);
  OpenMealStore meals() => OpenMealStore(db);
  PotStore pots() => PotStore(db, now: () => clock);
  Future<Day> today() => DayStore(db).read(storedDay(clock));

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-day');
    clock = DateTime(2027, 3, 3, 8, 10);
    db = await openStore(folder);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Future<String> recipe(
    String name,
    List<NewIngredient> its,
    int portions,
  ) async {
    var meal = await meals().start(its.first);
    for (final it in its.skip(1)) {
      meal = await meals().add(meal.id, it);
    }
    await meals().setDivision(meal.id, (portions: portions, mealsPerDay: null));
    await recipes().save(meal.id, name);
    return meal.id;
  }

  Future<String> cook(String recipeId) async {
    final it = await recipes().read(recipeId);
    return pots().cook((
      recipeId: recipeId,
      name: it.name,
      meal: it.meal,
      division: (portions: it.meal.portions, mealsPerDay: null),
      cookedOn: clock,
    ));
  }

  Future<String> eat(String potId, [Portions portions = Portions.one]) =>
      pots().take(potId, PotChangeKind.eaten, portions);

  double exact(Nutrients of, Nutrient nutrient) =>
      (of[nutrient] as KnownAmount).value;

  List<String> shown(Day day) => [
    for (final it in day.entries)
      '${it.time} ${it.name} '
          '${exact(it.nutrients, Nutrient.calories).round()}',
  ];

  /// The day of docs/BUILD_PLAN.md section 6: ids of recipes and pots.
  Future<(List<String>, List<String>)> exampleDay() async {
    final cooked = [
      await recipe('Skyr with banana', _skyr, 1),
      await recipe('Chicken with rice', _prep, 14),
      await recipe('Chili', _chili(), 4),
    ];
    final ids = <String>[];
    for (final (i, at) in const [(8, 10), (12, 30), (18, 45)].indexed) {
      clock = DateTime(2027, 3, 3, at.$1, at.$2);
      ids.add(await cook(cooked[i]));
      await eat(ids.last);
    }
    return (cooked, ids);
  }

  const wholeDay = [
    '08:10 Skyr with banana 238',
    '12:30 Chicken with rice 524',
    '18:45 Chili 628',
  ];

  test('skyr, chicken with rice and chili make 1,390 kcal', () async {
    await exampleDay();
    final day = await today();
    expect(shown(day), wholeDay);
    for (final (nutrient, value) in const [
      (Nutrient.calories, 1389.8),
      (Nutrient.protein, 103.86),
      (Nutrient.fat, 31.2),
      (Nutrient.carbohydrates, 165.56),
      (Nutrient.sugar, 37.27),
      (Nutrient.fibre, 13.55),
      (Nutrient.salt, 1.33),
    ]) {
      expect(exact(day.total, nutrient), closeTo(value, 0.05));
    }
  });

  test('a changed recipe changes no day; what is cooked after it has the new '
      'values', () async {
    final (cooked, _) = await exampleDay();
    final draft = (await recipes().change(cooked.last)).draft;
    final beef = draft.ingredients.first;
    expect(beef.foodName, 'Beef');
    await meals().setGrams(draft.id, beef.id, 400);
    await recipes().keep(draft.id);
    expect(shown(await today()), wholeDay);
    clock = DateTime(2027, 3, 3, 20);
    await eat(await cook(cooked.last));
    expect(shown(await today()), [...wholeDay, '20:00 Chili 575']);
  });

  test('a deleted recipe, food or pot changes no day, also when the bin is '
      'emptied', () async {
    final foods = OwnFoodStore(db);
    final own = await foods.add('Own muesli', example.rice);
    final breakfast = await recipe('Muesli', [
      (
        foodSource: 'own',
        foodKey: own.id,
        foodName: own.name,
        per100Grams: own.per100Grams,
        grams: 100,
      ),
    ], 1);
    final (cooked, ids) = await exampleDay();
    clock = DateTime(2027, 3, 3, 21);
    final muesli = await cook(breakfast);
    await eat(muesli);
    final whole = [...wholeDay, '21:00 Muesli 350'];
    await foods.change(own, 'Other muesli', example.oil);
    expect(shown(await today()), whole);
    await foods.delete(own);
    for (final id in [...cooked, breakfast]) {
      await recipes().delete(id);
    }
    for (final id in [...ids, muesli]) {
      await pots().delete(id);
    }
    expect(shown(await today()), whole);
    await BinStore(db).empty();
    expect(await db.select('SELECT 1 FROM pot'), isEmpty);
    expect(shown(await today()), whole);
  });

  test('half a portion counts half, and one taken back not at all', () async {
    final id = await cook(await recipe('Chili', _chili(), 4));
    await eat(id, Portions.half);
    final change = await eat(id);
    expect(shown(await today()), ['08:10 Chili 314', '08:10 Chili 628']);
    await pots().undo(change);
    expect(shown(await today()), ['08:10 Chili 314']);
  });

  test('what somebody else ate or what was thrown away is in no day', () async {
    final id = await cook(await recipe('Chili', _chili(), 4));
    await pots().take(id, PotChangeKind.given, Portions.one);
    await pots().count(id, Portions.two);
    await pots().throwRest(id);
    final day = await today();
    expect(day.entries, isEmpty);
    expect(day.hasOthers, isFalse);
  });

  test('23:59 and 00:01 are two days', () async {
    final id = await cook(await recipe('Chili', _chili(), 4));
    clock = DateTime(2027, 3, 3, 23, 59);
    await eat(id);
    final before = await today();
    expect(shown(before), ['23:59 Chili 628']);
    expect(before.hasOthers, isFalse);
    clock = DateTime(2027, 3, 4, 0, 1);
    final after = await today();
    expect(after.entries, isEmpty);
    // Nothing is known of a day without entries, which is not 0.
    expect(after.total[Nutrient.calories], const Amount.unknown());
    expect(after.hasOthers, isTrue);
    await eat(id);
    expect(shown(await today()), ['00:01 Chili 628']);
  });

  test('something without calories makes the day "at least"', () async {
    await exampleDay();
    final jam = _basic('Jam', Nutrients({Nutrient.fat: Amount.known(10)}), 100);
    await eat(await cook(await recipe('Jam', [jam], 1)));
    final day = await today();
    expect(day.total[Nutrient.calories], isA<AtLeastAmount>());
    expect(
      (day.total[Nutrient.calories] as AtLeastAmount).value,
      closeTo(1389.8, 0.05),
    );
    expect(
      day.entries.last.nutrients[Nutrient.calories],
      const Amount.unknown(),
    );
    expect(exact(day.total, Nutrient.fat), closeTo(41.2, 0.05));
  });

  DayStore days() => DayStore(db);
  Eaten banana(double grams, {Entered? entered}) => Eaten.food(
    source: 'basic',
    key: 'X000001',
    name: 'Banana',
    per100Grams: example.banana,
    grams: grams,
    entered: entered,
  );
  const evening = (day: '2027-03-03', time: '19:30');

  group('logged without a pot', () {
    test('the restaurant meal of 700 kcal is in the calories only', () async {
      await exampleDay();
      await days().add(Eaten.number('Restaurant', 700), evening);
      final day = await today();
      expect(shown(day).last, '19:30 Restaurant 700');
      expect(exact(day.total, Nutrient.calories), closeTo(2089.8, 0.05));
      for (final (nutrient, value) in const [
        (Nutrient.protein, 103.86),
        (Nutrient.fat, 31.2),
        (Nutrient.carbohydrates, 165.56),
      ]) {
        // Not "at least": the page says what is missing.
        expect(exact(day.total, nutrient), closeTo(value, 0.05));
      }
      expect(day.numbers.single.name, 'Restaurant');
      expect(
        day.entries.last.nutrients[Nutrient.protein],
        const Amount.unknown(),
      );
    });

    test('alone it leaves everything else unknown, never 0', () async {
      await days().add(Eaten.number('Restaurant', 700), evening);
      final total = (await today()).total;
      expect(exact(total, Nutrient.calories), 700);
      expect(total[Nutrient.fat], const Amount.unknown());
    });

    test('120 g of banana have 112 kcal', () async {
      await days().add(banana(120), evening);
      expect(shown(await today()), ['19:30 Banana 112']);
    });

    test('1½ portions of a soup with 310 kcal have 465', () async {
      final soup = _basic(
        'Soup',
        Nutrients({Nutrient.calories: Amount.known(310)}),
        200,
      );
      final id = await recipe('Soup', [soup], 2);
      final eaten = Eaten.recipe('Soup', (await recipes().read(id)).meal);
      await days().add(eaten.inPortions(1.5), evening);
      expect(shown(await today()), ['19:30 Soup 465']);
    });

    test('400 g of a chili of 1,900 g have 529 kcal', () async {
      final id = await recipe('Chili', _chili(), 4);
      final eaten = Eaten.recipe('Chili', (await recipes().read(id)).meal);
      expect(eaten.wholeGrams, isNull);
      await days().add(eaten.weighed(400, wholeGrams: 1900), evening);
      expect(shown(await today()), ['19:30 Chili 529']);
      // The recipe knows as little about its weight as before.
      expect((await recipes().read(id)).meal.finishedGrams, isNull);
    });

    test('a pot is only for PotStore', () async {
      await exampleDay();
      final entry = (await today()).entries.first;
      expect(() => days().add(entry.eaten, evening), throwsArgumentError);
    });
  });

  group('corrected', () {
    test('in amount and time, from the stored whole', () async {
      await days().add(banana(120), evening);
      final entry = (await today()).entries.single;
      await days().change(entry, entry.eaten.inGrams(60), (
        day: '2027-03-03',
        time: '07:05',
      ));
      final after = (await today()).entries.single;
      expect(after.id, entry.id);
      expect(after.time, '07:05');
      expect(exact(after.nutrients, Nutrient.calories), closeTo(55.8, 1e-9));
    });

    test('a portion from a pot is counted anew there', () async {
      final pot = await cook(await recipe('Chili', _chili(), 4));
      await eat(pot);
      final entry = (await today()).entries.single;
      expect(await days().isFromPot(entry), isTrue);
      await days().change(entry, entry.eaten.inPortions(2), entry.at);
      expect((await pots().readAll()).single.left.number, 2);
      final after = (await today()).entries.single;
      expect(exact(after.nutrients, Nutrient.calories).round(), 1256);
      // It can be corrected once more, and taken back on the pot's own page.
      await days().change(after, after.eaten.inPortions(0.5), after.at);
      expect((await pots().readAll()).single.left.number, 3.5);
      await pots().undo((await today()).entries.single.potChangeId!);
      expect((await today()).entries, isEmpty);
      expect((await pots().readAll()).single.left.number, 4);
    });

    test('of a pot that is gone, only the day changes', () async {
      final pot = await cook(await recipe('Chili', _chili(), 4));
      await eat(pot);
      await pots().delete(pot);
      final entry = (await today()).entries.single;
      expect(await days().isFromPot(entry), isFalse);
      await days().change(entry, entry.eaten.inPortions(2), entry.at);
      expect(shown(await today()), ['08:10 Chili 1256']);
      await days().remove(entry);
      expect((await today()).entries, isEmpty);
    });

    for (final backInPot in [true, false]) {
      test('removed and brought back, back in the pot: $backInPot', () async {
        final pot = await cook(await recipe('Chili', _chili(), 4));
        await eat(pot);
        Future<num> left() async => (await pots().readAll()).single.left.number;
        final entry = (await today()).entries.single;
        final removed = await days().remove(entry, backInPot: backInPot);
        expect((await today()).entries, isEmpty);
        expect(await left(), backInPot ? 4 : 3);
        await days().putBack(entry, removed);
        expect(shown(await today()), ['08:10 Chili 628']);
        expect(await left(), 3);
      });
    }
  });

  // Tester round 4 of docs/BUILD_PLAN.md: 14 portions cooked on Monday, one
  // eaten at noon each day, and the pot counted by hand on Thursday evening.
  group('a week with a pot that was counted by hand:', () {
    late String pot;
    Future<num> left() async => (await pots().readAll()).single.left.number;
    Future<Day> day(int of) => days().read('2027-03-0$of');
    DayTime at(int day, [String time = '12:00']) =>
        (day: '2027-03-0$day', time: time);
    Future<String> late(int day, [Portions portions = Portions.one]) =>
        pots().take(pot, PotChangeKind.eaten, portions, at: at(day));
    void now(int day, int hour) => clock = DateTime(2027, 3, day, hour);

    setUp(() async {
      now(1, 11);
      pot = await cook(await recipe('Chili', _chili(), 14));
      // Tuesday was forgotten.
      for (final it in [1, 3, 4]) {
        now(it, 12);
        await eat(pot);
      }
      expect(await left(), 11);
      now(4, 18);
      await pots().count(pot, const Portions.whole(9));
      expect(await left(), 9);
      now(5, 9);
    });

    test('what is added late for a day before it stays off the pot', () async {
      await late(2);
      expect(await left(), 9);
      expect((await day(2)).entries.single.at, at(2));
      expect((await day(5)).entries, isEmpty);
      // After the count it is one less, whether it is noted at once or later.
      await eat(pot);
      expect(await left(), 8);
      now(6, 9);
      await pots().take(
        pot,
        PotChangeKind.eaten,
        Portions.one,
        at: at(4, '19:00'),
      );
      expect(await left(), 7);
    });

    test('added late and taken back', () async {
      final id = await late(2);
      await pots().undo(id);
      expect(await left(), 9);
      expect((await day(2)).entries, isEmpty);
    });

    test('another amount', () async {
      await late(2);
      for (final of in [2, 3]) {
        final entry = (await day(of)).entries.single;
        await days().change(entry, entry.eaten.inPortions(3), entry.at);
        expect(await left(), 9, reason: 'day $of');
        expect((await day(of)).entries.single.amount, 3);
      }
    });

    test('moved over the count and back', () async {
      final entry = (await day(4)).entries.single;
      expect(await days().isFromPot(entry), isFalse);
      await days().change(entry, entry.eaten, at(5, '08:00'));
      expect(await left(), 8);
      final moved = (await day(5)).entries.single;
      expect((await day(4)).entries, isEmpty);
      expect(await days().isFromPot(moved), isTrue);
      await days().change(moved, moved.eaten, entry.at);
      expect(await left(), 9);
    });

    test('moved from one day before it to another', () async {
      final entry = (await day(3)).entries.single;
      await days().change(entry, entry.eaten, at(2));
      expect(await left(), 9);
      expect((await day(3)).entries, isEmpty);
      expect((await day(2)).entries, hasLength(1));
    });

    test('removed, and put back', () async {
      await late(2);
      for (final of in [1, 2]) {
        final entry = (await day(of)).entries.single;
        final removed = await days().remove(entry);
        expect(await left(), 9);
        expect((await day(of)).entries, isEmpty);
        await days().putBack(entry, removed);
        expect(await left(), 9);
        expect((await day(of)).entries, hasLength(1));
      }
    });

    test('without the count all of it counts again', () async {
      await late(2);
      final entry = (await day(1)).entries.single;
      await days().remove(entry);
      final count = (await pots().read(pot)).changes
          .firstWhere((it) => it.kind == PotChangeKind.corrected);
      await pots().undo(count.id);
      // Tuesday, Wednesday and Thursday.
      expect(await left(), 11);
    });

    test('counted again, only the newest one matters', () async {
      await late(2);
      await eat(pot);
      now(5, 18);
      await pots().count(pot, const Portions.whole(4));
      await late(5);
      expect(await left(), 4);
    });

    test('day and pot agree after a trip over the count', () async {
      // The count was at 18:00 of a place seven hours ahead: 11:00 here.
      await db.write((change) async {
        final row = (await change.select(
          "SELECT id FROM pot_change WHERE kind = 'corrected'",
        )).single;
        await change.update(SyncedTable.potChange, row['id']! as String, {
          'counted_at': DateTime(2027, 3, 4, 11).millisecondsSinceEpoch,
        });
      });
      Future<void> eatenAt(String time) =>
          pots().take(pot, PotChangeKind.eaten, Portions.one, at: at(4, time));
      await eatenAt('12:30');
      expect(await left(), 8, reason: 'after the count');
      await eatenAt('10:30');
      expect(await left(), 8, reason: 'before it');
      expect((await day(4)).entries.map((it) => it.time), [
        '10:30',
        '12:00',
        '12:30',
      ]);
    });
  });

  test('the days on which something is logged', () async {
    for (final it in ['2027-02-28', '2027-03-01', '2027-03-31', '2027-04-01']) {
      await days().add(banana(100), (day: it, time: '12:00'));
      await days().add(banana(100), (day: it, time: '13:00'));
    }
    final gone = await days().add(banana(100), (
      day: '2027-03-05',
      time: '12:00',
    ));
    await days().takeBack(gone);
    expect(await days().readLogged('2027-03-01', '2027-03-31'), {
      '2027-03-01',
      '2027-03-31',
    });
  });

  group('eaten before', () {
    Future<List<String>> again() async => [
      for (final it in await days().readAgain('2027-03-03'))
        '${it.name} ${it.amount} ${it.unit} '
            '${exact(it.nutrients, Nutrient.calories).round()}',
    ];

    test('is each thing once, with its last amount', () async {
      expect(await again(), isEmpty);
      await days().add(banana(120), (day: '2027-03-01', time: '08:00'));
      await days().add(
        banana(110, entered: Entered(KitchenUnit.piece, KitchenCount.one)),
        (day: '2027-03-02', time: '08:00'),
      );
      await days().add(Eaten.number('Meal', 700), evening);
      await days().add(Eaten.number('Meal', 900), evening);
      expect(await again(), [
        'Banana 1.0 piece 102',
        'Meal 900.0 kcal 900',
        'Meal 700.0 kcal 700',
      ]);
    });

    test('a removed entry is none', () async {
      final id = await days().add(banana(120), evening);
      await days().takeBack(id);
      expect(await again(), isEmpty);
    });

    test(
      'a dish counts as one, from its pot or its recipe, and needs neither',
      () async {
        final chili = await recipe('Chili', _chili(), 4);
        final pot = await cook(chili);
        await eat(pot);
        await days().add(
          Eaten.recipe(
            'Chili',
            (await recipes().read(chili)).meal,
          ).inPortions(1.5),
          (day: '2027-03-03', time: '07:00'),
        );
        expect(await again(), ['Chili 1.0 portion 628']);
        final offered = (await days().readAgain('2027-03-03')).single;
        expect(offered.kind, DayEntryKind.recipe);
        expect(offered.sourceKey, chili);
        await recipes().delete(chili);
        await pots().delete(pot);
        await BinStore(db).empty();
        expect(await again(), ['Chili 1.0 portion 628']);
        await days().add(
          (await days().readAgain('2027-03-03')).single,
          evening,
        );
        expect(shown(await today()).last, '19:30 Chili 628');
      },
    );

    test('two recipes with the same name are two dishes', () async {
      final first = await recipe('Chili', _chili(), 4);
      final second = await recipe('Chili', _chili(beef: 1000), 4);
      for (final (i, id) in [first, second, first].indexed) {
        await days().add(
          Eaten.recipe('Chili', (await recipes().read(id)).meal),
          (day: '2027-03-03', time: '1$i:00'),
        );
      }
      final both = await days().readAgain('2027-03-03');
      expect([for (final it in both) it.sourceKey], [first, second]);
      expect({for (final it in both) it.name}, {'Chili'});
      // Also where one of them came from a pot.
      await eat(await cook(second));
      expect(await days().readAgain('2027-03-03'), hasLength(2));
    });

    group('a recipe that is there comes as it is now,', () {
      Future<void> log(String id, Eaten Function(Eaten one) amount) async =>
          days().add(amount(await _one(recipes(), id)), evening);

      Future<void> change(
        String id,
        Future<void> Function(OpenMealStore meals, OpenMeal draft) action,
      ) async {
        final draft = (await recipes().change(id)).draft;
        await action(OpenMealStore(db), draft);
        await recipes().keep(draft.id);
      }

      Future<void> moreOil(String id) => change(
        id,
        (meals, draft) =>
            meals.add(draft.id, _basic('Oil 2', example.oil, 100)),
      );

      test('with its name, values and portions', () async {
        final chili = await recipe('Chili', _chili(), 4);
        await log(chili, (one) => one.inPortions(2));
        expect(await again(), ['Chili 2.0 portion 1256']);
        await recipes().rename(chili, 'Better chili');
        await change(
          chili,
          (meals, draft) =>
              meals.setDivision(draft.id, (portions: 2, mealsPerDay: null)),
        );
        expect(await again(), ['Better chili 2.0 portion 2512']);
        expect(shown(await today()), ['19:30 Chili 1256']);
        await recipes().delete(chili);
        expect(await again(), ['Chili 2.0 portion 1256']);
        await recipes().bringBack(chili);
        expect(await again(), ['Better chili 2.0 portion 2512']);
      });

      test('weighed, with the weight of its pot or the one that was typed as '
          'long as that fits', () async {
        final chili = await recipe('Chili', _chili(), 4);
        await log(chili, (one) => one.weighed(400, wholeGrams: 2000));
        expect(await again(), ['Chili 400.0 g 502']);
        await moreOil(chili);
        final it = (await days().readAgain('2027-03-03')).single;
        expect(it.grams, 400);
        expect(it.asksForWeight, isTrue);
        expect(it.nutrients[Nutrient.calories], const Amount.unknown());
        await change(
          chili,
          (meals, draft) => meals.setFinishedGrams(draft.id, 1000),
        );
        final weighed = (await days().readAgain('2027-03-03')).single;
        expect(weighed.wholeGrams, 1000);
        expect(weighed.asksForWeight, isFalse);
      });
    });

    test(
      'an own food comes as it is now, and stays when it is deleted',
      () async {
        final foods = OwnFoodStore(db);
        final own = await foods.add('Muesli', example.rice);
        await days().add(
          Eaten.food(
            source: 'own',
            key: own.id,
            name: own.name,
            per100Grams: own.per100Grams,
            grams: 100,
          ),
          evening,
        );
        expect(await again(), ['Muesli 100.0 g 350']);
        await foods.change(own, 'Better muesli', example.banana);
        expect(await again(), ['Better muesli 100.0 g 93']);
        expect(shown(await today()), ['19:30 Muesli 350']);
        await foods.delete(own);
        expect(await again(), ['Muesli 100.0 g 350']);
      },
    );

    test('a product that was corrected is the own food that came of it, one '
        'thing with it, and itself again without it', () async {
      const barcode = '2900000000018';
      final foods = OwnFoodStore(db);
      final product = await ProductStore(db)
          .keep(barcode, 'Muesli', example.rice);
      Future<void> eat(Food food, String name, String day) => days().add(
        Eaten.food(
          source: food.source,
          key: food.key,
          name: name,
          per100Grams: food.per100Grams,
          grams: 100,
        ),
        (day: day, time: '08:00'),
      );
      await eat(product, 'Muesli', '2027-03-01');
      expect(await again(), ['Muesli 100.0 g 350']);
      // Another food beside it, without the barcode.
      await foods.add('Muesli (copy)', example.oil, copyOf: product);
      expect(await again(), ['Muesli 100.0 g 350']);

      final first = await foods.add(
        'Better muesli',
        example.banana,
        copyOf: product,
        barcode: barcode,
        takesPlace: true,
      );
      expect(await again(), ['Better muesli 100.0 g 93']);
      final offered = (await days().readAgain('2027-03-03')).single;
      expect((offered.kind, offered.sourceKey), (DayEntryKind.own, first.id));
      await eat(first, first.name, '2027-03-02');
      expect(await again(), ['Better muesli 100.0 g 93']);

      // Two for one package, as after one came back from the bin: the one that
      // a scan finds too.
      await foods.add('Älteres Müsli', example.skyr, barcode: barcode);
      final own = OwnFoods(db);
      await own.load();
      final names = [
        for (final it in await days().readAgain('2027-03-03'))
          if (it.kind == DayEntryKind.own) it.sourceKey,
      ];
      expect(names, contains(own.withBarcode(barcode)!.key));
      expect(own.withBarcode(barcode)!.key, isNot(first.id));
      await foods.delete(own.withBarcode(barcode)! as OwnFood);

      // Also what was logged with the correction is the product again.
      await foods.delete(first);
      expect(await again(), ['Muesli 100.0 g 350']);
      final itself = (await days().readAgain('2027-03-03')).single;
      expect(
        (itself.kind, itself.sourceKey),
        (DayEntryKind.product, product.key),
      );
      // Or the next correction.
      final next = await foods.add(
        'Best muesli',
        example.skyr,
        copyOf: product,
        barcode: barcode,
        takesPlace: true,
      );
      final corrected = (await days().readAgain('2027-03-03')).single;
      expect(
        (corrected.kind, corrected.sourceKey),
        (DayEntryKind.own, next.id),
      );
      // No day changes by that.
      expect(
        [
          for (final day in ['2027-03-01', '2027-03-02'])
            for (final it in await db.select(
              'SELECT name FROM day_entry WHERE day = ?',
              [day],
            ))
              it['name'],
        ],
        ['Muesli', 'Better muesli'],
      );
    });
  });

  group('rows of docs/DATA_FORMAT.md, "A day entry"', () {
    Future<void> row(Map<String, Object?> values) => db.write(
      (change) => change.insert(SyncedTable.dayEntry, {
        'day': '2027-03-03',
        'time': '12:00',
        'name': 'Something',
        'unit': 'g',
        'nutrients': encodeAmounts(example.banana),
        ...values,
      }),
    );

    test('of every kind are read', () async {
      for (final kind in ['basic', 'own', 'product']) {
        await row({
          'kind': kind,
          'amount': 120.0,
          'grams': 120.0,
          'whole_grams': 100.0,
        });
      }
      await row({
        'kind': 'recipe',
        'amount': 1.5,
        'unit': 'portion',
        'whole_portions': 3.0,
      });
      await row({'kind': 'number'});
      final entries = (await today()).entries;
      expect(entries.map((it) => it.kind), [
        DayEntryKind.basic,
        DayEntryKind.own,
        DayEntryKind.product,
        DayEntryKind.recipe,
        DayEntryKind.number,
      ]);
      expect(
        [for (final it in entries) exact(it.nutrients, Nutrient.calories)],
        [111.6, 111.6, 111.6, 46.5, 93],
      );
    });

    test('a value that can’t be read is an error, not a smaller day', () async {
      await row({'kind': 'number'});
      final damaged = _Damaged(db);
      await expectLater(
        DayStore(damaged).read('2027-03-03'),
        throwsFormatException,
      );
      expect(
        asStoreException(const FormatException()).problem,
        StoreProblem.other,
      );
    });
  });

  group('the phone’s own clock', () {
    final dart =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';

    /// Eats a portion at each of these [moments], in UTC, with a phone in
    /// [zone], and returns all days with their times.
    Future<List<String>> eatIn(String zone, List<String> moments) async {
      final own = Directory('${folder.path}/own')..createSync();
      final result = await Process.run(
        dart,
        ['run', 'test/data/store_process.dart', 'eat', own.path, ...moments],
        environment: {'TZ': zone},
      );
      expect(result.exitCode, 0, reason: '${result.stderr}');
      return (result.stdout as String).trim().split('\n');
    }

    test('23:59 and 00:01 are two days where the clock changes', () async {
      expect(
        await eatIn('Europe/Berlin', [
          // One hour ahead on March 28 at 2:00.
          '2027-03-27T22:59:00Z',
          '2027-03-27T23:01:00Z',
          '2027-03-28T21:59:00Z',
          '2027-03-28T22:01:00Z',
          // One hour back on October 31 at 3:00: 2:30 is there twice.
          '2027-10-30T21:59:00Z',
          '2027-10-30T22:01:00Z',
          '2027-10-31T00:30:00Z',
          '2027-10-31T01:30:00Z',
          '2027-10-31T22:59:00Z',
          '2027-10-31T23:01:00Z',
        ]),
        [
          '2027-03-27 23:59',
          '2027-03-28 00:01 23:59',
          '2027-03-29 00:01',
          '2027-10-30 23:59',
          '2027-10-31 00:01 02:30 02:30 23:59',
          '2027-11-01 00:01',
        ],
      );
    });

    test('a trip moves nothing to another day', () async {
      expect(
        await eatIn('Asia/Tokyo', [
          '2027-05-01T14:59:00Z',
          '2027-05-01T15:01:00Z',
        ]),
        ['2027-05-01 23:59', '2027-05-02 00:01'],
      );
      // An hour later, 13 hours behind.
      expect(await eatIn('America/New_York', ['2027-05-01T16:01:00Z']), [
        '2027-05-01 12:01 23:59',
        '2027-05-02 00:01',
      ]);
    });
  });
}

/// Hands out what no version of the app has written.
class _Damaged implements AppDatabase {
  _Damaged(this.real);

  final AppDatabase real;

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async => [
    for (final row in await real.select(sql, arguments))
      {...row, if (row.containsKey('nutrients')) 'nutrients': '[]'},
  ];

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
