// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// `dart run` compiles the native code of the packages anew whenever the PATH or
// the like is another one than last time, and waits while another process does.
// That takes 40 seconds and more, and a test has 30 without this.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/bin_store.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/food_uses.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'open_helper.dart';
import 'store_helper.dart';

Nutrients _values(double calories) =>
    Nutrients({Nutrient.calories: Amount.known(calories)});

NewIngredient _basic(String name, double grams) => (
  foodSource: 'basic',
  foodKey: name.toUpperCase(),
  foodName: name,
  per100Grams: example.onion,
  grams: grams,
);

NewIngredient _own(OwnFood food, double grams) => (
  foodSource: food.source,
  foodKey: food.key,
  foodName: food.name,
  per100Grams: food.per100Grams,
  grams: grams,
);

/// The bin with the real store in a real file, on a phone whose clock the tests
/// set.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final begin = DateTime.utc(2027, 3, 1, 12);
  late Directory folder;
  late AppDatabase db;
  late DateTime clock;
  late DateTime startedAt;

  RecipeStore recipes() => RecipeStore(db);
  OwnFoodStore foods() => OwnFoodStore(db);
  OpenMealStore meals() => OpenMealStore(db);
  BinStore bin() => BinStore(db, now: () => clock);

  Future<void> open() async {
    startedAt = clock;
    db = await AppDatabase.open(
      factory: databaseFactoryFfi,
      path: storeFile(folder).path,
      idFile: DeviceIdFile(Directory('${folder.path}/no_backup')),
      now: () => clock,
    );
  }

  /// The app is closed and opened again when the clock shows [later] after the
  /// beginning. With [daily] it is also opened every day until then: a time
  /// without a start makes things stay longer.
  Future<void> startAt(Duration later, {bool daily = true}) async {
    await db.close();
    while (daily &&
        begin.add(later).difference(startedAt) > const Duration(days: 1)) {
      clock = startedAt.add(const Duration(days: 1));
      await open();
      await db.close();
    }
    clock = begin.add(later);
    await open();
  }

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-bin');
    clock = begin;
    await open();
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Future<T> plainly<T>(Future<T> Function(Database db) action) async {
    final plain = await databaseFactoryFfi.openDatabase(
      storeFile(folder).path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      return await action(plain);
    } finally {
      await plain.close();
    }
  }

  Future<String> cook(String name, List<NewIngredient> its) async {
    var meal = await meals().start(its.first);
    for (final it in its.skip(1)) {
      meal = await meals().add(meal.id, it);
    }
    await meals().setFinishedGrams(meal.id, 1234.5, portions: 5);
    await recipes().save(meal.id, name);
    return meal.id;
  }

  Future<List<Object?>> shown(String id) async {
    final (:name, :meal, :isChanged) = await recipes().read(id);
    return [
      name,
      meal.portions,
      meal.finishedGrams,
      for (final it in meal.ingredients)
        '${it.foodName} ${it.grams} ${it.ingredient.per100Grams[Nutrient.calories]}',
      if (isChanged) 'changed',
    ];
  }

  Future<List<String>> inBin() async => [
    for (final it in await bin().readAll())
      '${it.kind.name} ${it.name}${it.others == 0 ? '' : ' +${it.others}'}'
          ' ${it.daysLeft}',
  ];

  /// All rows of recipes and foods, with every column.
  Future<List<String>> rows({bool? isOut}) async => [
    for (final table in ['recipe', 'recipe_ingredient', 'food', 'erased'])
      for (final row in await db.select('SELECT * FROM $table ORDER BY id'))
        if (isOut == null || isOut == (row['deleted_at'] != null))
          '$table $row',
  ];

  test('a deleted folder is there without its recipes, until it is back or '
      'erased', () async {
    final folders = FolderStore(db);
    final soup = await cook('Soup', [_basic('Onion', 100)]);
    final soups = await folders.make('Soups', recipes: [soup]);
    await folders.make('Cakes');
    expect(await inBin(), isEmpty);
    await folders.delete(soups);
    expect(await inBin(), ['folder Soups 28']);
    await folders.bringBack(soups);
    expect(await inBin(), isEmpty);
    await folders.delete(soups);
    await bin().empty();
    expect(await inBin(), isEmpty);
    expect(await shown(soup), contains('Soup'));
  });

  group('something deleted', () {
    test('is there after 27 days and 23 hours, and gone after 28 days and a '
        'minute, though the clock is changed in between', () async {
      final dart =
          '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
      for (final (deleted, changed) in [
        // One hour ahead on March 28, one hour back on October 31.
        ('2027-03-10T12:00:00', 60),
        ('2027-10-10T12:00:00', -60),
      ]) {
        final own = Directory('${folder.path}/$changed')..createSync();
        final result = await Process.run(
          dart,
          ['run', 'test/data/store_process.dart', 'bin', own.path, deleted],
          environment: {'TZ': 'Europe/Berlin'},
        );
        expect((result.stdout as String).trim().split('\n'), [
          '${(27 * 24 + 23) * 60} 1 $changed',
          '${28 * 24 * 60 + 1} 0 $changed',
        ], reason: '$deleted ${result.stderr}');
      }
    });

    test('says how many days are left, the last one as a whole', () async {
      final id = await cook('Chili', [_basic('beef', 500)]);
      await recipes().delete(id);
      for (final (later, left) in const [
        (Duration.zero, 28),
        (Duration(minutes: 1), 28),
        (Duration(days: 1), 27),
        (Duration(days: 27), 1),
        (Duration(days: 27, hours: 23), 1),
        (Duration(days: 28), 0),
        (Duration(days: 40), 0),
        // The clock went back.
        (Duration(days: -300), 28),
      ]) {
        clock = begin.add(later);
        expect((await bin().readAll()).single.daysLeft, left, reason: '$later');
      }
    });
  });

  group('the clock', () {
    late String recipe;
    late OwnFood food;

    setUp(() async {
      food = await foods().add('Pasta', _values(341));
      recipe = await cook('Chili', [_own(food, 200), _basic('beef', 500)]);
    });

    Future<void> deleteBoth() async {
      await recipes().delete(recipe);
      await foods().delete(food);
    }

    Future<bool> isKept() async {
      final kept = (await bin().readAll()).length;
      expect(kept, anyOf(0, 2));
      return kept == 2;
    }

    /// Opens the app at each of [days] after the beginning, or [daily].
    Future<void> expectKept(
      Map<double, bool> days, {
      bool daily = false,
    }) async {
      for (final MapEntry(key: day, value: kept) in days.entries) {
        await startAt(Duration(minutes: (day * 24 * 60).round()), daily: daily);
        expect(await isKept(), kept, reason: 'day $day');
      }
    }

    test('a year ahead and back again empties nothing', () async {
      await deleteBoth();
      await expectKept({365: true, 365.2: true, 366: true, 0.5: true});
      // The 28 days are those from the deletion on, no fewer and no more.
      await expectKept({20: true, 27.9: true, 28.1: false}, daily: true);
    });

    test('a year back and right again empties nothing', () async {
      await deleteBoth();
      await expectKept({-365: true, -364: true, 0.5: true});
      await expectKept({27.9: true, 28.1: false}, daily: true);
    });

    test('at 1970 with an empty battery empties nothing', () async {
      await deleteBoth();
      final empty = DateTime.utc(1970).difference(begin).inDays.toDouble();
      await expectKept({5: true}, daily: true);
      await expectKept({empty: true, 6: true});
      await expectKept({27.9: true, 28.1: false}, daily: true);
    });

    for (final (name, wrong) in [
      ('ahead', 365),
      ('behind', -365),
      ('at 1970', DateTime.utc(1970).difference(DateTime.utc(2027, 3)).inDays),
    ]) {
      test('$name while something is deleted: it stays 28 days from the first '
          'start with the right time on', () async {
        await startAt(Duration(days: wrong), daily: false);
        await deleteBoth();
        expect((await bin().readAll()).first.daysLeft, 28);
        await expectKept({wrong + 1: true, 2: true});
        await expectKept({29.9: true, 30.1: false}, daily: true);
      });

      test('$name since the app was opened: the same', () async {
        // Nobody closes an app before changing the clock.
        clock = begin.add(Duration(days: wrong));
        await deleteBoth();
        expect((await bin().readAll()).first.daysLeft, 28);
        await expectKept({2: true});
        await expectKept({29.9: true, 30.1: false}, daily: true);
      });
    }

    test('a little behind the last start: no day is lost', () async {
      await startAt(const Duration(days: 20));
      clock = begin;
      await deleteBoth();
      await expectKept({28.1: true});
      await expectKept({56: true, 56.2: false}, daily: true);
    });

    test('an app that is never closed erases nothing before the next start, '
        'and what it deleted late has its 28 days', () async {
      clock = begin.add(const Duration(days: 100));
      await deleteBoth();
      // The long step is doubted for a week, then the time counts.
      await expectKept({100: true, 107: true});
      await expectKept({134.9: true, 135.1: false}, daily: true);
    });

    for (final behind in [1.5, 10.0, 20.0, 27.9]) {
      test('$behind days behind for one start after something was deleted: '
          'it has its 28 days', () async {
        await deleteBoth();
        await expectKept({0.1 - behind: true, 0.2: true, 0.3: true});
        await expectKept({27.9: true}, daily: true);
        // It goes too, later by no more than the clock was behind.
        await expectKept({28.3 + behind: false}, daily: true);
      });

      test('$behind days behind while something is deleted, and put right: '
          'it has its 28 days', () async {
        // The last start was so long ago that nothing looks wrong.
        clock = begin.add(Duration(minutes: (behind * 24 * 60).round()));
        final deleted = behind;
        clock = begin;
        await deleteBoth();
        await expectKept({deleted + 0.1: true, deleted + 0.2: true});
        await expectKept({deleted + 27.9: true}, daily: true);
        await expectKept({deleted + 28.3: false}, daily: true);
      });

      test('$behind days behind for some starts, with something deleted at the '
          'first: it has its 28 days', () async {
        await startAt(
          Duration(minutes: ((0.1 - behind) * 24 * 60).round()),
          daily: false,
        );
        // What is deleted before the last start would only be dated later.
        await startAt(
          Duration(minutes: ((0.2 - behind) * 24 * 60).round()),
          daily: false,
        );
        await deleteBoth();
        await expectKept({0.3 - behind: true, 0.4: true, 0.5: true});
        await expectKept({28.2: true}, daily: true);
        await expectKept({28.6 + behind: false}, daily: true);
      });
    }

    test('a little behind for one start: the date of the deletion '
        'stays', () async {
      await deleteBoth();
      await expectKept({-0.8: true, 0.1: true});
      await expectKept({27.9: true, 28.1: false}, daily: true);
    });

    test('the app starts although the breaks cannot be read', () async {
      await db.writeSetting(SettingKey.breaks, '[[1');
      await startAt(const Duration(days: 3), daily: false);
      expect(
        await db.readSetting(SettingKey.breaks),
        '[[${startedAt.millisecondsSinceEpoch},'
        '${const Duration(days: 3).inMilliseconds}]]',
      );
    });

    test('of a holiday the days do not count, but only the longest one, so '
        'nothing stays for ever', () async {
      await deleteBoth();
      await startAt(const Duration(days: 21), daily: false);
      expect((await bin().readAll()).first.daysLeft, 28);
      await startAt(const Duration(days: 42), daily: false);
      expect((await bin().readAll()).first.daysLeft, 7);
      await expectKept({63: false});
    });

    test('somebody who opens the app once a week has things for five '
        'weeks', () async {
      await deleteBoth();
      await expectKept({7: true, 14: true, 21: true, 28: true});
      await expectKept({34.9: true, 35.1: false}, daily: true);
      // What is deleted later than the holiday is not kept for it.
      await startAt(const Duration(days: 60), daily: false);
      final late = await cook('Stew', [_basic('beef', 1)]);
      clock = clock.add(const Duration(hours: 1));
      await recipes().delete(late);
      await startAt(const Duration(days: 87, hours: 22));
      expect(await inBin(), hasLength(1));
      await startAt(const Duration(days: 88, hours: 2));
      expect(await inBin(), isEmpty);
    });

    test('ahead while an ingredient is taken out: it goes 28 days after the '
        'first start with the right time', () async {
      final meal = await meals().start(_basic('beef', 500));
      final two = await meals().add(meal.id, _basic('onion', 160));
      await startAt(const Duration(days: 365), daily: false);
      await meals().takeOut(meal.id, two.ingredients.last.id);
      Future<int> left() async => (await db.select(
        'SELECT 1 FROM recipe_ingredient WHERE deleted_at IS NOT NULL',
      )).length;
      await startAt(const Duration(days: 2), daily: false);
      await startAt(const Duration(days: 29, hours: 22));
      expect(await left(), 1);
      await startAt(const Duration(days: 30, hours: 1));
      expect(await left(), 0);
    });
  });

  group('after erasing', () {
    Future<void> byAge() => startAt(const Duration(days: 28, minutes: 1));
    Future<void> byHand() => bin().empty();

    for (final (name, erase) in [('by age', byAge), ('by hand', byHand)]) {
      test('$name, only id, time and mark are left', () async {
        final food = await foods().add('Secretnoodle', _values(341));
        final recipe = await cook('Secretsoup', [
          _own(food, 200),
          _basic('secretbeef', 500),
        ]);
        await recipes().change(recipe);
        await recipes().delete(recipe);
        await foods().delete(food);
        final marks = {
          for (final table in ['recipe', 'food'])
            for (final row in await db.select('SELECT * FROM $table'))
              row['id']: {
                for (final column in syncColumns) column: row[column],
                'table_name': table,
              },
        };
        expect(marks, hasLength(3)); // with the begun changes

        await erase();
        for (final table in ['recipe', 'recipe_ingredient', 'food']) {
          expect(await db.select('SELECT * FROM $table'), isEmpty);
        }
        final left = await db.select('SELECT * FROM erased');
        expect({for (final row in left) row['id']: row}, marks);
        expect(marks[recipe]!['deleted_at'], begin.millisecondsSinceEpoch);
        await db.close();
        expect(
          String.fromCharCodes(storeFile(folder).readAsBytesSync())
              .toLowerCase(),
          isNot(contains('secret')),
        );
        await open();
        await expectLater(recipes().bringBack(recipe), throwsStateError);
      });

      test('$name, nothing has changed that is not in the bin', () async {
        final pasta = await foods().add('Pasta', _values(341));
        final sauce = await foods().add('Sauce', _values(80));
        final copy = await foods().add('Pasta 2', _values(340), copyOf: pasta);
        final its = [_own(pasta, 200), _own(sauce, 100), _basic('beef', 500)];
        final kept = await cook('Kept', its);
        final draft = (await recipes().change(kept)).draft;
        await meals().setGrams(draft.id, draft.ingredients.first.id, 250);
        final open = await meals().start(its.first);
        await meals().add(open.id, its.last);
        final gone = await cook('Gone', its);
        await meals().bringBack(open.id);

        await foods().delete(pasta);
        await recipes().delete(gone);
        final before = await rows(isOut: false);
        final keptBefore = await shown(kept);
        // The food is a name and values in each of them.
        expect(keptBefore, contains('Pasta 200.0 ${Amount.known(341)}'));

        await erase();
        expect(
          await rows(isOut: false),
          // Its ingredients have no mark of their own.
          before.where((it) => !it.contains(gone)),
        );
        expect(await shown(kept), keptBefore);
        expect((await meals().read())!.ingredients.first.foodName, 'Pasta');
        expect(
          (await recipes().change(kept)).draft.ingredients.first.grams,
          250,
        );
        expect((await foods().readAll()).map((it) => it.id), {
          sauce.id,
          copy.id,
        });
        expect((await foods().usersOf(sauce)).recipes, ['Kept']);
        expect(
          (await readFoodUses(db)).map((it) => it.code),
          contains(pasta.code),
        );
        // It goes on working.
        final (recipe: _, draft: again) = await recipes().change(kept);
        await recipes().keep(again.id);
        expect((await recipes().read(kept)).meal.ingredients.first.grams, 250);
      });
    }

    test('a recipe in the bin still has the food that was erased before '
        'it', () async {
      final pasta = await foods().add('Pasta', _values(341));
      final id = await cook('Chili', [_own(pasta, 200), _basic('beef', 500)]);
      final before = await shown(id);
      await foods().delete(pasta);
      await startAt(const Duration(days: 20));
      await recipes().delete(id);
      await startAt(const Duration(days: 30));
      expect(await inBin(), ['recipe Chili 18']);
      expect(await db.select('SELECT 1 FROM food'), isEmpty);
      await recipes().bringBack(id);
      expect(await shown(id), before);
      // And the other way round: a food outlives the recipe.
      final sauce = await foods().add('Sauce', _values(80));
      final other = await cook('Stew', [_own(sauce, 100)]);
      await recipes().delete(other);
      await startAt(const Duration(days: 50));
      await foods().delete(sauce);
      await startAt(const Duration(days: 59));
      expect(await inBin(), ['food Sauce 19']);
      await foods().bringBack(sauce.id);
      expect(
        (await foods().readAll()).single.per100Grams[Nutrient.calories],
        Amount.known(80),
      );
    });

    test('what was taken out of a recipe goes too, the recipe stays', () async {
      final meal = await meals().start(_basic('beef', 500));
      final two = await meals().add(meal.id, _basic('onion', 160));
      await meals().takeOut(meal.id, two.ingredients.last.id);
      await recipes().save(meal.id, 'Chili');
      final before = await shown(meal.id);
      await startAt(const Duration(days: 28, minutes: 1));
      expect(await shown(meal.id), before);
      expect(await db.select('SELECT 1 FROM recipe_ingredient'), hasLength(1));
      expect(await db.select('SELECT 1 FROM erased'), isEmpty);
      await recipes().change(meal.id);
    });
  });

  test('a weight that is given to a food that was erased already goes with the '
      'next start', () async {
    final bread = await foods().add('Bread', example.rice);
    final cake = await foods().add('Cake', example.rice);
    await foods().delete(bread);
    await startAt(const Duration(days: 40));
    expect(await db.select('SELECT id FROM food'), hasLength(1));
    // An ingredient that is still made of it leads to this.
    for (final it in [bread, cake]) {
      await UnitWeightStore(db).set(it, {KitchenUnit.slice: 45});
    }
    await startAt(const Duration(days: 41));
    expect(await db.select('SELECT food_key FROM unit_weight'), [
      {'food_key': cake.id},
    ]);
  });

  group('on a phone that keeps a log beside the file, no text stays in '
      'it', () {
    Future<void> byAge() => startAt(const Duration(days: 28, minutes: 1));
    Future<void> byHand() => bin().empty();
    for (final (name, erase) in [('by age', byAge), ('by hand', byHand)]) {
      test(name, () async {
        await plainly((plain) => plain.rawQuery('PRAGMA journal_mode = WAL'));
        // Another connection, or SQLite removes the log on closing.
        final other = await databaseFactoryFfi.openDatabase(
          storeFile(folder).path,
          options: OpenDatabaseOptions(singleInstance: false),
        );
        addTearDown(other.close);
        await db.close();
        await open();
        final log = File('${storeFile(folder).path}-wal');
        String text() =>
            String.fromCharCodes(log.readAsBytesSync()).toLowerCase();
        await recipes().delete(
          await cook('Secretsoup', [_basic('secretbeef', 500)]),
        );
        expect(text(), contains('secret'));
        await erase();
        expect(await inBin(), isEmpty);
        expect(text(), isNot(contains('secret')));
        expect(
          String.fromCharCodes(storeFile(folder).readAsBytesSync())
              .toLowerCase(),
          isNot(contains('secret')),
        );
      });
    }
  });

  group('erasing that fails', () {
    /// SQLite refuses in the middle, after the recipes are gone.
    const refuse =
        'CREATE TRIGGER refuse BEFORE DELETE ON food '
        "BEGIN SELECT RAISE(ABORT, 'no'); END";

    late List<String> before;
    setUp(() async {
      final pasta = await foods().add('Pasta', _values(341));
      final id = await cook('Chili', [_own(pasta, 200)]);
      await recipes().delete(id);
      await foods().delete(pasta);
      await db.close();
      await plainly((plain) => plain.execute(refuse));
      await open();
      before = await rows();
    });

    test('by hand leaves everything as it was, and says so', () async {
      await expectLater(bin().empty(), throwsProblem(StoreProblem.other));
      expect(await rows(), before);
      expect(await inBin(), hasLength(2));
    });

    test(
      'at the start does not stop the app, and is done at the next one',
      () async {
        await startAt(const Duration(days: 28, minutes: 1));
        expect(await rows(), before);
        await foods().add('Works', _values(1));
        await db.close();
        await plainly((plain) => plain.execute('DROP TRIGGER refuse'));
        await open();
        expect(await inBin(), isEmpty);
        expect((await foods().readAll()).single.name, 'Works');
      },
    );
  });

  group('a recipe that is brought back', () {
    test('has all ingredients, the finished weight and its days', () async {
      final meal = await meals().start(_basic('beef', 500));
      await meals().add(meal.id, _basic('onion', 160.5));
      final three = await meals().add(meal.id, _basic('oil', 20));
      await meals().takeOut(meal.id, three.ingredients[1].id);
      await meals().setDivision(meal.id, (portions: 21, mealsPerDay: 3));
      await meals().setFinishedGrams(meal.id, 600.5);
      await recipes().save(meal.id, 'Chili');
      final before = await shown(meal.id);
      expect(before, hasLength(5)); // what was taken out stays out

      await recipes().delete(meal.id);
      expect(await recipes().readAll(), isEmpty);
      await startAt(const Duration(days: 27));
      expect(await inBin(), ['recipe Chili 1']);
      await recipes().bringBack(meal.id);
      expect(await shown(meal.id), before);
      expect((await recipes().read(meal.id)).meal.days, 7);
      expect(await inBin(), isEmpty);
      // The time in the bin before does not count.
      await startAt(const Duration(days: 40));
      expect(await shown(meal.id), before);
    });

    test('has the changes that somebody had begun, but not those that were '
        'forgotten before', () async {
      final id = await cook('Chili', [_basic('beef', 500)]);
      Future<String> begin(double grams) async {
        final (recipe: _, :draft) = await recipes().change(id);
        await meals().setGrams(draft.id, draft.ingredients.first.id, grams);
        return draft.id;
      }

      await recipes().forget(await begin(111));
      await recipes().delete(id);
      await recipes().bringBack(id);
      expect((await recipes().read(id)).isChanged, isFalse);

      final mine = await begin(222);
      await recipes().delete(id);
      expect(
        await db.select('SELECT 1 FROM recipe WHERE deleted_at IS NULL'),
        isEmpty,
      );
      await recipes().bringBack(id);
      expect((await recipes().read(id)).isChanged, isTrue);
      final (recipe: _, :draft) = await recipes().change(id);
      expect((draft.id, draft.ingredients.single.grams), (mine, 222));
    });

    test('has the new values of a food that was changed meanwhile', () async {
      final pasta = await foods().add('Pasta', _values(341));
      final id = await cook('Chili', [_own(pasta, 200)]);
      await recipes().change(id);
      await recipes().delete(id);
      await foods().change(pasta, 'Pasta, red', _values(350));
      await recipes().bringBack(id);
      expect((await shown(id)).last, 'Pasta, red 200.0 ${Amount.known(350)}');
    });

    test('keeps its name, also if it is taken by now', () async {
      final id = await cook('Chili', [_basic('beef', 500)]);
      final pasta = await foods().add('Pasta', _values(341));
      await recipes().delete(id);
      await foods().delete(pasta);
      await cook('Chili', [_basic('onion', 1)]);
      await foods().add('Pasta', _values(1));
      await recipes().bringBack(id);
      await foods().bringBack(pasta.id);
      expect((await recipes().readAll()).map((it) => it.name), [
        'Chili',
        'Chili',
      ]);
      expect((await foods().readAll()).map((it) => it.name), [
        'Pasta',
        'Pasta',
      ]);
      expect((await shown(id)).last, startsWith('beef 500'));
    });
  });

  test('the bin lists what can come back, the last one first', () async {
    final pasta = await foods().add('Pasta', _values(341));
    final chili = await cook('Chili', [_own(pasta, 200)]);
    final (recipe: _, :draft) = await recipes().change(chili);
    await recipes().forget(draft.id);
    // One with nothing in it, one with only a note, one with two different ones, and the open one.
    final empty = await meals().start(_basic('beef', 500));
    await meals().takeOut(empty.id, empty.ingredients.single.id);
    final noted = await meals().start(_basic('beef', 500));
    await meals().setNote(noted.id, 'Stir\nwell');
    await meals().takeOut(noted.id, noted.ingredients.single.id);
    final unfinished = await meals().start(_basic('beef', 500));
    await meals().add(unfinished.id, _basic('onion', 1));
    await meals().add(unfinished.id, _basic('beef', 2));
    await meals().start(_basic('oil', 20));
    clock = begin.add(const Duration(days: 3));
    await recipes().delete(chili);
    clock = begin.add(const Duration(days: 5));
    await foods().delete(pasta);
    expect(await inBin(), [
      'food Pasta 28',
      'recipe Chili 26',
      'meal beef +1 23',
      'meal Stir well 23',
    ]);
    await bin().empty();
    expect(await inBin(), isEmpty);
    expect((await meals().read())!.ingredients.single.foodName, 'oil');
    expect(await meals().readEarlier(), isNull);
    expect(await foods().readAll(), isEmpty);
  });

  group('a file that was saved before', () {
    late String chili;
    late OwnFood pasta;
    late DataFile file;
    setUp(() async {
      pasta = await foods().add('Pasta', _values(341));
      chili = await cook('Chili', [_own(pasta, 200), _basic('beef', 500)]);
      file = decodeDataFile(
        encodeDataFile(await DataFileStore(db).readAll(today: begin)),
      );
    });
    Future<(int, int)> read() async {
      final (
        :added,
        known: _,
        hasNumbered: _,
        keptWeights: _,
        keptProducts: _,
        keptEaten: _,
        removed: _,
        filledPots: _,
      ) = await DataFileStore(db)
          .add(file);
      return (added.recipes, added.foods);
    }

    for (final isErased in [false, true]) {
      final where = isErased ? 'was erased' : 'lies in the bin';
      test('brings back what $where, once, as something new', () async {
        final before = await shown(chili);
        await recipes().delete(chili);
        await foods().delete(pasta);
        if (isErased) await bin().empty();
        final inBinBefore = await rows(isOut: true);

        expect(await read(), (1, 1));
        expect(await read(), (0, 0));
        final recipe = (await recipes().readAll()).single;
        final food = (await foods().readAll()).single;
        expect(recipe.id, isNot(chili));
        expect(food.id, isNot(pasta.id));
        expect(await shown(recipe.id), before);
        // It is made of the new food, not of the deleted one.
        expect((await foods().usersOf(food)).recipes, ['Chili']);
        expect(await rows(isOut: true), inBinBefore);

        // 28 days later only the old ones go.
        await startAt(const Duration(days: 28, minutes: 1));
        expect(await inBin(), isEmpty);
        expect(await shown(recipe.id), before);
        expect(await read(), (0, 0));
      });
    }

    test('does not take over a recipe whose food was erased', () async {
      await foods().delete(pasta);
      await bin().empty();
      expect(await read(), (0, 1));
      final food = (await foods().readAll()).single;
      await foods().change(food, 'Other', _values(1));
      expect(await shown(chili), contains('Pasta 200.0 ${Amount.known(341)}'));
    });

    test('never has anything from the bin in it', () async {
      await recipes().delete(chili);
      await foods().delete(pasta);
      final now = await DataFileStore(db).readAll(today: begin);
      expect(now.recipes, isEmpty);
      expect(now.foods, isEmpty);
    });
  });
}
