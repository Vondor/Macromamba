// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/pot.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' show Phone, counts, fill;
import 'stored_rows.dart' show changed;

const _barcode = '2900000000018';
const _other = '2900000000025';

/// The user's own time on [day], so far apart that no test depends on a clock.
DayTime _at(int day, [String time = '18:30']) =>
    (day: '2026-12-${'$day'.padLeft(2, '0')}', time: time);

DateTime _moment(int day, [String time = '18:30']) =>
    DateTime.parse('${_at(day).day} $time');

extension on Phone {
  PotStore pots([DateTime? now]) =>
      PotStore(store, now: () => now ?? _moment(20));
  DayStore get days => DayStore(store);

  Future<String> cookPot(
    String recipe, {
    int portions = 14,
    int day = 20,
    double? finished = 1900.7,
  }) async => pots().cook((
    recipeId: recipe,
    name: 'Chili',
    meal: (await recipes.read(recipe)).meal,
    division: (portions: portions, mealsPerDay: 2),
    cookedOn: _moment(day),
  ));

  Future<num> left(String pot) async => (await pots().read(pot)).left.number;

  Future<List<DayEntry>> on(int day) async =>
      (await days.read(_at(day).day)).entries;

  Future<AddedData> get(Phone other) async => read(await other.save());

  /// Everything the file takes along, field by field, but for the columns in
  /// which a phone notes its own writing, and for the ids that rows without a
  /// name of their own get anew.
  Future<Map<String, List<Map<String, Object?>>>> all() async => {
    for (final table in [
      'food', 'recipe', 'recipe_ingredient', 'folder', 'product', //
      'unit_weight', 'pot', 'pot_change', 'day_entry',
    ])
      table: [
        for (final row in await store.select(
          'SELECT * FROM $table WHERE deleted_at IS NULL ORDER BY '
          '${table == 'recipe_ingredient' ? 'recipe_id, position' : 'id'}',
        ))
          {
            for (final MapEntry(:key, :value) in row.entries)
              if (!syncColumns.contains(key) &&
                      !editColumns.contains(key) &&
                      key != 'folder_set_at' ||
                  key == 'id' && table != 'recipe_ingredient')
                key: value,
          },
      ],
  };

  /// All rows with all columns, as nothing may change them.
  Future<List<String>> rows() async => [
    for (final it in await everything())
      if (!it.startsWith('own_device')) it,
  ];
}

/// Something of every kind that the app can store.
Future<({String chili, String pot, OwnFood skyr})> _fillAll(Phone it) async {
  final (:skyr, :chili, bowl: _) = await fill(it);
  final products = ProductStore(it.store, now: () => _moment(3));
  final drink = await products.keep(
    _barcode,
    'Oat drink',
    example.onion,
    isPer100Millilitres: true,
  );
  await products.keep(_other, 'Old bar', example.rice);
  final typed = await it.foods.add(
    'Juice',
    example.banana,
    barcode: '2900000000032',
    isPer100Millilitres: true,
  );
  final fixed = await it.foods.add(
    'Oat drink, mine',
    example.onion,
    copyOf: drink,
    barcode: _barcode,
  );
  await FolderStore(it.store).make('Stews', recipes: [chili]);
  await it.store.write(
    (change) => change.update(SyncedTable.recipe, chili, {
      'note': 'Fry the onion.\n\nSimmer for 20 min 🌶',
    }),
  );
  await UnitWeightStore(it.store).set(skyr, {KitchenUnit.cup: 230.5});

  final pot = await it.cookPot(chili);
  final again = await it.cookPot(chili, portions: 4, day: 12, finished: null);
  final pots = it.pots();
  await pots.take(pot, PotChangeKind.eaten, Portions.one, at: _at(20));
  await pots.take(pot, PotChangeKind.eaten, Portions.of(1.5), at: _at(21));
  await pots.take(pot, PotChangeKind.given, Portions.two);
  await pots.count(pot, Portions.whole(9));
  await pots.take(pot, PotChangeKind.thrown, Portions.half);
  await pots.throwRest(again);

  final days = it.days;
  await days.add(
    Eaten.food(
      source: 'basic',
      key: 'X000000',
      name: 'Onion',
      per100Grams: example.onion,
      grams: 0.1 + 0.2,
    ),
    _at(1, '00:00'),
  );
  await days.add(
    Eaten.food(
      source: skyr.source,
      key: skyr.key,
      name: skyr.name,
      per100Grams: skyr.per100Grams,
      grams: 345.75,
      entered: Entered(KitchenUnit.cup, KitchenCount.of(1.5)!),
    ),
    _at(1, '23:59'),
  );
  for (final food in [drink, typed, fixed]) {
    await days.add(
      Eaten.food(
        source: food.source,
        key: food.key,
        name: 'Drink',
        per100Grams: food.per100Grams,
        grams: 200,
      ),
      _at(2),
    );
  }
  final meal = (await it.recipes.read(chili)).meal;
  await days.add(Eaten.recipe('Chili', meal), _at(2, '12:00'));
  await days.add(
    Eaten.recipe('Chili', meal).weighed(203.6, wholeGrams: 1900.7),
    _at(2, '12:00'),
  );
  await days.add(Eaten.number('Restaurant 🌶 żółć', 800), _at(3));
  return (chili: chili, pot: pot, skyr: skyr);
}

void main() {
  late Phone a;
  late Phone b;
  setUp(() async {
    a = await Phone.open();
    b = await Phone.open();
  });

  group('to a new phone', () {
    test('everything arrives, field by field', () async {
      final (chili: _, :pot, skyr: _) = await _fillAll(a);
      final sent = await a.all();
      for (final MapEntry(key: table, value: rows) in sent.entries) {
        expect(rows, isNotEmpty, reason: table);
        // A column that nobody fills here would not be compared.
        final filled = {
          for (final row in rows)
            for (final MapEntry(:key, :value) in row.entries)
              if (value != null) key,
        };
        expect(filled, {
          for (final key in rows.first.keys)
            // Where somebody began to change a recipe is only for this phone.
            if (!const {'origin_id', 'begun_by', 'begun_no'}.contains(key)) key,
        }, reason: table);
      }

      final result = await b.get(a);
      expect(result.added, (
        recipes: 2,
        foods: 3,
        products: 2,
        weights: 1,
        folders: 1,
        pots: 2,
        eaten: 10,
      ));
      expect(await b.all(), sent);
      expect(await b.left(pot), await a.left(pot));
      expect(await b.left(pot), 8.5);
      // And what comes out of it is the same to the last byte.
      expect(await b.save(), await a.save());
    });

    test('each day adds up to the same', () async {
      await _fillAll(a);
      await b.get(a);
      for (final day in [1, 2, 3, 20, 21]) {
        final (mine, theirs) = (await a.on(day), await b.on(day));
        expect(theirs.map((it) => it.id), mine.map((it) => it.id));
        final total = (await b.days.read(_at(day).day)).total;
        expect(total.isSameAs((await a.days.read(_at(day).day)).total), isTrue);
      }
      List<String> again(List<Eaten> all) => [
        for (final it in all) '${it.kind} ${it.name} ${it.amount} ${it.unit}',
      ];
      expect(
        again(await b.days.readAgain('2026-12-31')),
        again(await a.days.readAgain('2026-12-31')),
      );
    });

    test('the same file twice changes nothing', () async {
      await _fillAll(a);
      final bytes = await a.save();
      await b.read(bytes);
      for (final phone in [a, b, b]) {
        final before = await phone.rows();
        final result = await phone.read(bytes);
        expect(result.added, counts(0, 0));
        expect(result.known.pots, 2);
        expect(result.known.eaten, 10);
        expect(
          (result.filledPots, result.removed, result.keptEaten),
          (0, 0, 0),
        );
        expect(await phone.rows(), before);
      }
      expect((await b.data.look(decodeDataFile(bytes))).hasNew, isFalse);
    });

    test('a portion from a pot can still be corrected and removed', () async {
      final (chili: _, :pot, skyr: _) = await _fillAll(a);
      await b.get(a);
      final (entry, before) = ((await b.on(20)).single, await b.left(pot));
      // It is in the count already: another amount changes nothing there.
      expect(await b.days.isFromPot(entry), isFalse);
      await b.days.change(entry, entry.eaten.inPortions(3), _at(20));
      expect(await b.left(pot), before);
      await b.pots().take(pot, PotChangeKind.eaten, Portions.one, at: _at(22));
      expect(await b.left(pot), before - 1);
      final fresh = (await b.on(22)).single;
      await b.days.remove(fresh, backInPot: true);
      expect(await b.left(pot), before);
    });

    test('what is in a count stays in it, also in the same minute, and what '
        'came after it does not', () async {
      final (:chili, skyr: _, bowl: _) = await fill(a);
      final pot = await a.cookPot(chili, portions: 10);
      final now = a.pots();
      await now.take(pot, PotChangeKind.eaten, Portions.one);
      await now.count(pot, Portions.whole(6));
      await now.take(pot, PotChangeKind.given, Portions.two);
      expect(await a.left(pot), 4);
      await b.get(a);
      expect(await b.left(pot), 4);
      // Also when a third phone gets it from the second.
      await b.pots().take(pot, PotChangeKind.thrown, Portions.one);
      final c = await Phone.open();
      await c.get(b);
      expect(await c.left(pot), 3);
      final kinds = [
        for (final it in (await a.pots().read(pot)).changes) it.kind,
      ];
      expect(
        (await b.pots().read(pot)).changes.skip(1).map((it) => it.kind),
        kinds,
      );
    });

    test('no phone writes under an id out of the file, and the ids of the '
        'imported rows are retired', () async {
      await _fillAll(a);
      await b.get(a);
      final devices = {
        for (final row in await b.store.select('SELECT * FROM own_device'))
          row['device_id']: row['is_retired'],
      };
      expect(devices.values.where((it) => it == 0), hasLength(1));
      for (final row in await b.store.select(
        'SELECT DISTINCT changed_by FROM pot_change '
        'UNION SELECT changed_by FROM day_entry',
      )) {
        expect(devices[row['changed_by']], 1);
        expect(row['changed_by'], isNot(a.store.deviceId));
      }
    });

    test(
      'foods and recipes that get another id here are found by the days',
      () async {
        final (chili: _, :skyr, bowl: _) = await fill(a);
        await a.days.add(
          Eaten.food(
            source: 'own',
            key: skyr.key,
            name: 'Skyr',
            per100Grams: skyr.per100Grams,
            grams: 100,
          ),
          _at(5),
        );
        await b.get(a);
        // The same id, but changed here: that of the file is another food now.
        final mine = (await b.foods.readAll()).single;
        await b.foods.change(mine, 'Skyr', example.oil);
        final c = await Phone.open();
        await c.get(b);
        final result = await c.get(a);
        expect(result.added.foods, 1);
        final entry = (await c.on(5)).single;
        expect(entry.nutrients.isSameAs(skyr.per100Grams), isTrue);
      },
    );

    test(
      'entries whose food, recipe or pot is gone keep all they say',
      () async {
        final (:chili, :pot, :skyr) = await _fillAll(a);
        await a.foods.delete(skyr);
        await a.recipes.delete(chili);
        await a.pots().delete(pot);
        final sums = [
          for (final it in [1, 2, 20])
            (await a.days.read(_at(it).day)).total[Nutrient.calories],
        ];
        final result = await b.get(a);
        expect(result.added.eaten, 10);
        expect(result.added.pots, 1);
        expect([
          for (final it in [1, 2, 20])
            (await b.days.read(_at(it).day)).total[Nutrient.calories],
        ], sums);
        expect((await b.on(20)).single.potChangeId, isNull);
        expect((await b.days.readAgain('2026-12-31')), isNotEmpty);
      },
    );
  });

  group('to a phone with days and pots of its own', () {
    late String pot;
    late String chili;
    setUp(() async {
      chili = (await fill(a)).chili;
      pot = await a.cookPot(chili, portions: 10);
      await a.pots().take(pot, PotChangeKind.eaten, Portions.one, at: _at(20));
      await b.get(a);
    });

    test('days of both stand beside each other', () async {
      await a.days.add(Eaten.number('Ice', 200), _at(22, '15:00'));
      await b.days.add(Eaten.number('Cake', 400), _at(22, '14:00'));
      final result = await b.get(a);
      expect((result.added.eaten, result.known.eaten), (1, 1));
      expect((await b.on(22)).map((it) => it.name), ['Cake', 'Ice']);
      await a.get(b);
      expect((await a.on(22)).map((it) => it.name), ['Cake', 'Ice']);
      expect((await a.get(b)).added, counts(0, 0));
    });

    test('portions taken on either phone are gone from the pot', () async {
      await a.pots().take(pot, PotChangeKind.eaten, Portions.two, at: _at(21));
      await b.pots().take(pot, PotChangeKind.given, Portions.one, at: _at(21));
      final result = await b.get(a);
      expect(result.filledPots, 1);
      expect(result.added.pots, 0);
      expect(await b.left(pot), 6);
      await a.get(b);
      expect(await a.left(pot), 6);
      expect((await b.get(a)).filledPots, 0);
      expect(await b.left(pot), 6);
    });

    test(
      'the newest count wins, and what was taken after it is gone',
      () async {
        await a.pots(_moment(23, '10:00')).count(pot, Portions.whole(5));
        await b.pots(_moment(24, '10:00')).count(pot, Portions.whole(4));
        await a
            .pots(_moment(24, '12:00'))
            .take(pot, PotChangeKind.eaten, Portions.one);
        await b.get(a);
        await a.get(b);
        expect((await a.left(pot), await b.left(pot)), (3, 3));
      },
    );

    test('an entry that was corrected on one of them stays as it is here, and '
        'its portion counts once', () async {
      final entry = (await a.on(20)).single;
      await a.days.change(entry, entry.eaten.inPortions(3), _at(20));
      expect(await a.left(pot), 7);
      for (final (here, there) in [(b, a), (a, b)]) {
        final before = await here.left(pot);
        final rows = await here.rows();
        final result = await here.get(there);
        expect(result.keptEaten, 1);
        expect(result.added.eaten, 0);
        expect(result.filledPots, 0);
        expect(await here.left(pot), before);
        expect(await here.rows(), rows);
      }
    });

    test('nor when it was then removed on the other', () async {
      final entry = (await a.on(20)).single;
      await a.days.change(entry, entry.eaten.inPortions(3), _at(20));
      // The portion stays taken.
      await a.days.remove((await a.on(20)).single);
      expect(await a.left(pot), 7);
      await b.get(a);
      expect(await b.left(pot), 9);
      expect((await b.on(20)).single.amount, 1);
    });

    test('what was removed here does not come back', () async {
      await b.days.remove((await b.on(20)).single, backInPot: true);
      expect(await b.left(pot), 10);
      for (final isErased in [false, true]) {
        if (isErased) await b.store.write((change) => change.emptyBin());
        final rows = await b.rows();
        final result = await b.get(a);
        expect(result.removed, 1);
        expect(result.added, counts(0, 0));
        expect(await b.rows(), rows);
        expect(await b.left(pot), 10);
      }
    });

    test('a pot in the bin stays there and gets what is missing, for when it '
        'comes back', () async {
      await b.pots().delete(pot);
      await a.pots().take(pot, PotChangeKind.eaten, Portions.two, at: _at(21));
      final result = await b.get(a);
      expect((result.removed, result.added.pots), (1, 0));
      expect(result.added.eaten, 1);
      expect(await b.pots().readAll(), isEmpty);
      await b.pots().bringBack(pot);
      expect(await b.left(pot), 7);
    });

    test('of a pot that was erased only what was eaten comes', () async {
      await b.pots().delete(pot);
      await b.store.write((change) => change.emptyBin());
      await a.pots().take(pot, PotChangeKind.eaten, Portions.two, at: _at(21));
      final result = await b.get(a);
      expect((result.removed, result.added.eaten), (1, 1));
      expect((await b.on(21)).single.potChangeId, isNotNull);
      expect(await b.store.select('SELECT * FROM pot'), isEmpty);
      // The portions of both entries, for a phone that still has the pot.
      expect(
        {
          for (final it in await b.store.select('SELECT kind FROM pot_change'))
            it['kind'],
        },
        {'eaten'},
      );
    });

    test('a pot whose entries came without it later counts them', () async {
      await a.pots().delete(pot);
      final c = await Phone.open();
      await c.get(a);
      expect((await c.on(20)).single.potChangeId, isNull);
      await a.pots().bringBack(pot);
      await c.get(a);
      expect(await c.on(20), hasLength(1));
      expect(await c.left(pot), 9);
    });

    test('all of it or nothing', () async {
      await a.days.add(Eaten.number('Ice', 200), _at(22));
      final file = await a.data.readAll(today: _moment(28));
      final rows = await b.rows();
      final last = file.eaten.last;
      final broken = DataFile(
        savedOn: file.savedOn,
        foods: file.foods,
        recipes: file.recipes,
        pots: file.pots,
        eaten: [
          ...file.eaten,
          FileEntry(
            id: newId(),
            // Nothing checked this one.
            day: '2026-02-30',
            time: last.time,
            kind: last.kind,
            name: last.name,
            unit: last.unit,
            nutrients: last.nutrients,
          ),
        ],
      );
      await expectLater(b.data.add(broken), throwsA(anything));
      expect(await b.rows(), rows);
    });
  });

  group('for what the values of a package are', () {
    test('comes along, and a contradiction keeps both', () async {
      await ProductStore(a.store)
          .keep(_barcode, 'Drink', example.onion, isPer100Millilitres: true);
      await a.foods.add(
        'Juice',
        example.rice,
        barcode: _other,
        isPer100Millilitres: true,
      );
      await ProductStore(b.store)
          .keep(_barcode, 'Drink', example.onion, isPer100Millilitres: false);
      await b.foods.add(
        'Juice',
        example.rice,
        barcode: _other,
        isPer100Millilitres: false,
      );
      final before = await b.rows();
      final result = await b.get(a);
      expect(result.keptProducts, 1);
      expect(result.added.foods, 1);
      expect(await b.rows(), containsAll(before));
      expect(
        {
          for (final it in await b.foods.readAll())
            it.name: it.isPer100Millilitres,
        },
        {'Juice': false, 'Juice (2)': true},
      );
      expect((await b.get(a)).added, counts(0, 0));
    });

    test('is nothing new if one of them does not know it', () async {
      await ProductStore(a.store).keep(_barcode, 'Drink', example.onion);
      await ProductStore(b.store)
          .keep(_barcode, 'Drink', example.onion, isPer100Millilitres: true);
      for (final (here, there) in [(a, b), (b, a)]) {
        final before = await here.rows();
        final result = await here.get(there);
        expect((result.known.products, result.keptProducts), (1, 0));
        expect(await here.rows(), before);
      }
    });
  });

  group('the version of a file', () {
    int versionOf(Uint8List bytes) =>
        (jsonDecode(utf8.decode(bytes)) as Map)['version'] as int;

    test('is the oldest that can hold it', () async {
      final (:chili, :skyr, bowl: _) = await fill(a);
      expect(versionOf(await a.save()), 1);
      await UnitWeightStore(a.store).set(skyr, {KitchenUnit.cup: 230});
      expect(versionOf(await a.save()), 2);
      await ProductStore(a.store).keep(_barcode, 'Bar', example.rice);
      expect(versionOf(await a.save()), 3);
      await a.cookPot(chili);
      expect(versionOf(await a.save()), 4);
      await b.days.add(Eaten.number('Ice', 200), _at(22));
      expect(versionOf(await b.save()), 4);
      final c = await Phone.open();
      await c.foods.add('Juice', example.rice, isPer100Millilitres: true);
      expect(versionOf(await c.save()), 4);
      final d = await Phone.open();
      // Typed in under the words "per 100 g": that needs no word.
      await d.foods.add('Rice', example.rice, isPer100Millilitres: false);
      expect(versionOf(await d.save()), 1);
    });

    test(
      'files of all earlier ones are read, without the new fields',
      () async {
        final (:chili, :skyr, bowl: _) = await fill(a);
        final files = {1: await a.save()};
        await UnitWeightStore(a.store).set(skyr, {KitchenUnit.cup: 230});
        files[2] = await a.save();
        await ProductStore(a.store).keep(_barcode, 'Bar', example.rice);
        files[3] = await a.save();
        await a.cookPot(chili);
        for (final MapEntry(key: version, value: bytes) in files.entries) {
          expect(versionOf(bytes), version);
          final phone = await Phone.open();
          final result = await phone.read(bytes);
          expect(result.added.recipes, 2);
          expect((result.added.pots, result.added.eaten), (0, 0));
          for (final field in ['pots', 'eaten', 'nutrient_sets']) {
            expect(
              () => decodeDataFile(
                changed(bytes, (it) => it[field] = <Object>[]),
              ),
              _isRefused,
              reason: '$field in version $version',
            );
          }
          expect(
            () => decodeDataFile(
              changed(
                bytes,
                (it) =>
                    ((it['foods'] as List).first as Map)['values_per'] = 'g',
              ),
            ),
            _isRefused,
          );
        }
      },
    );

    test(
      'an app that knows only up to version 3 says that this one is newer',
      () async {
        await a.days.add(Eaten.number('Ice', 200), _at(22));
        // What this app says about the version after its own.
        final bytes = changed(await a.save(), (it) => it['version'] = 7);
        expect(
          () => decodeDataFile(bytes),
          throwsA(
            isA<DataFileException>().having(
              (it) => it.problem,
              'problem',
              FileProblem.newerApp,
            ),
          ),
        );
      },
    );
  });

  test('a recipe that is sent has no days, pots, weight or target, and the '
      'oldest version that can hold it', () async {
    final (:chili, pot: _, skyr: _) = await _fillAll(a);
    await a.store.write(
      (change) => change.update(SyncedTable.recipe, chili, {'note': null}),
    );
    for (final picked in [
      PickedRecipes({chili}),
      PickedFolder(
        (await a.store.select('SELECT id FROM folder')).single['id']! as String,
      ),
    ]) {
      final bytes = encodeDataFile(
        await a.data.readPicked(picked, today: _moment(28)),
      );
      final file = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
      expect(file['version'], picked is PickedFolder ? 3 : 1);
      expect(file.keys, isNot(contains('pots')));
      expect(file.keys, isNot(contains('eaten')));
      expect(utf8.decode(bytes), isNot(contains('Restaurant')));
      expect(isMadeToTakeAlong(decodeDataFile(bytes)), isFalse);
    }
  });

  test('a sent recipe with a labelled package says what it is per, and still '
      'has no days or pots', () async {
    await _fillAll(a);
    final drink = await ProductStore(a.store).keep(
      '2900000000049',
      'Rice drink',
      example.rice,
      isPer100Millilitres: true,
    );
    final id = await a.cook('Shake', [
      (
        foodSource: drink.source,
        foodKey: drink.key,
        foodName: 'Rice drink',
        per100Grams: drink.per100Grams,
        grams: 200,
      ),
    ]);
    final bytes = encodeDataFile(
      await a.data.readPicked(PickedRecipes({id}), today: _moment(28)),
    );
    final file = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    expect(file['version'], 4);
    expect(((file['products']! as List).single as Map)['values_per'], 'ml');
    for (final it in ['pots', 'eaten', 'nutrient_sets']) {
      expect(file[it], isEmpty);
    }
    expect(isMadeToTakeAlong(decodeDataFile(bytes)), isFalse);
    await b.read(bytes);
    expect((await b.store.select('SELECT values_per FROM product')).single, {
      'values_per': 'ml',
    });
  });

  group('a wrong file is refused before anything is written:', () {
    late Uint8List bytes;
    setUp(() async {
      await _fillAll(a);
      bytes = await a.save();
    });

    test('whatever is wrong in it', () async {
      final before = await b.rows();
      Map<String, dynamic> first(Map<String, dynamic> it, String list) =>
          (it[list] as List).first as Map<String, dynamic>;
      Map<String, dynamic> pot(Map<String, dynamic> it) =>
          (it['pots'] as List).last as Map<String, dynamic>;
      Map<String, dynamic> change(Map<String, dynamic> it) =>
          (pot(it)['changes'] as List).first as Map<String, dynamic>;
      Map<String, dynamic> count(Map<String, dynamic> it) =>
          (pot(it)['changes'] as List).cast<Map<String, dynamic>>().firstWhere(
            (it) => it['kind'] == 'corrected',
          );
      Map<String, dynamic> entry(Map<String, dynamic> it, String kind) =>
          (it['eaten'] as List).cast<Map<String, dynamic>>().firstWhere(
            (it) => it['kind'] == kind,
          );
      final wrong = <String, void Function(Map<String, dynamic> it)>{
        'no pots': (it) => it.remove('pots'),
        'no days': (it) => it.remove('eaten'),
        'no values': (it) => it.remove('nutrient_sets'),
        'days as an object': (it) => it['eaten'] = {'a': 1},
        'an entry that is null': (it) => (it['eaten'] as List).add(null),
        'values that are not there': (it) =>
            first(it, 'eaten')['nutrients'] = 1000,
        'values before the first': (it) => first(it, 'eaten')['nutrients'] = -1,
        'values as a fraction': (it) => first(it, 'eaten')['nutrients'] = 0.5,
        'values in their place': (it) =>
            first(it, 'eaten')['nutrients'] = {'ENERCC': 1},
        'a value below nothing': (it) =>
            first(it, 'nutrient_sets')['ENERCC'] = -5,
        'a day that is none': (it) => first(it, 'eaten')['day'] = '2026-02-30',
        'a day with more behind it': (it) =>
            first(it, 'eaten')['day'] = '2026-02-20; DROP',
        'a time that is none': (it) => first(it, 'eaten')['time'] = '24:00',
        'a short time': (it) => first(it, 'eaten')['time'] = '8:05',
        'a kind nobody knows': (it) => first(it, 'eaten')['kind'] = 'drug',
        'an id that is none': (it) => first(it, 'eaten')['id'] = '../x',
        'an entry twice': (it) => (it['eaten'] as List).add(first(it, 'eaten')),
        'an entry with a note': (it) => first(it, 'eaten')['note'] = 'x',
        'an entry of a phone': (it) =>
            first(it, 'eaten')['changed_by'] = 'a' * 32,
        'an entry without a name': (it) => first(it, 'eaten')['name'] = ' ',
        'fewer than no grams': (it) => entry(it, 'basic')['grams'] = -1,
        'a food without grams': (it) => entry(it, 'basic').remove('grams'),
        'a food without a key': (it) => entry(it, 'basic').remove('source_key'),
        'a food in portions': (it) => entry(it, 'basic')['unit'] = 'portion',
        'a package that is not there': (it) =>
            entry(it, 'product')['source_key'] = 'product:123',
        'a number with a source': (it) =>
            entry(it, 'number')['source_key'] = 'a' * 32,
        'a number in grams': (it) => entry(it, 'number')['unit'] = 'g',
        'a portion without an amount': (it) =>
            entry(it, 'pot').remove('amount'),
        'endless portions': (it) => entry(it, 'pot')['amount'] = 1e15,
        'a whole of nothing': (it) => entry(it, 'pot')['whole_portions'] = 0,
        'a unit nobody knows': (it) => entry(it, 'recipe')['unit'] = 'bucket',
        'the pot of another': (it) => entry(it, 'pot')['source_key'] = 'a' * 32,
        'a pot twice': (it) => (it['pots'] as List).add(pot(it)),
        'a pot of no portions': (it) => pot(it)['portions'] = 0,
        'a pot of a thousand': (it) => pot(it)['portions'] = 1000,
        'an empty pot': (it) => pot(it)['ingredients'] = <Object>[],
        'a pot without changes': (it) => pot(it).remove('changes'),
        'a pot cooked never': (it) => pot(it)['cooked_on'] = 'yesterday',
        'a change twice': (it) => (pot(it)['changes'] as List).add(change(it)),
        'nothing taken': (it) => change(it)['portions'] = 0,
        'a portion put in': (it) => change(it)['portions'] = -1,
        'portions as text': (it) => change(it)['portions'] = '1',
        'no writer': (it) => change(it).remove('writer'),
        'a writer below the first': (it) => change(it)['writer'] = -1,
        'a kind of change nobody knows': (it) => change(it)['kind'] = 'stolen',
        'a count that counts nothing': (it) => count(it).remove('counted'),
        'a count at no time': (it) => count(it).remove('counted_at'),
        'a count in a thousand years': (it) =>
            count(it)['counted_at'] = lastMoment + 1,
        'a count that was eaten': (it) => count(it)['entry_id'] = 'a' * 32,
        'something counted that was eaten': (it) => change(it)['counted'] = 3,
        'one meal out of two portions': (it) =>
            (pot(it)['changes'] as List).add({...change(it), 'id': 'c' * 32}),
        'a meal of another kind out of a pot': (it) =>
            change(it)['entry_id'] = entry(it, 'number')['id'],
        'per a pound': (it) => first(it, 'products')['values_per'] = 'lb',
        'a food per nothing': (it) => first(it, 'foods')['values_per'] = '',
      };
      for (final MapEntry(key: what, value: spoil) in wrong.entries) {
        expect(
          () => decodeDataFile(changed(bytes, spoil)),
          _isRefused,
          reason: what,
        );
      }
      // What they were made from is right.
      expect(decodeDataFile(changed(bytes, (_) {})).eaten, hasLength(10));
      expect(await b.rows(), before);
    });

    test('too much of it', () {
      final entry = decodeDataFile(bytes).eaten.last;
      expect(
        () => encodeDataFile(
          DataFile(
            savedOn: DateTime.utc(2026),
            foods: const [],
            recipes: const [],
            eaten: List.filled(mostEntries + 1, entry),
          ),
        ),
        throwsA(
          isA<DataFileException>().having(
            (it) => it.problem,
            'problem',
            FileProblem.tooLarge,
          ),
        ),
      );
      final many = utf8.encode(
        utf8
            .decode(bytes)
            .replaceFirst(
              '"eaten":[',
              '"eaten":[${List.filled(mostEntries, '{}').join(',')},',
            ),
      );
      expect(() => decodeDataFile(many), _isRefused);
    });

    test('ids that are taken here never reach other rows', () async {
      // A file with the ids of what is here, but with something else in it.
      await b.read(bytes);
      final before = await b.rows();
      final hostile = changed(bytes, (it) {
        for (final entry in it['eaten'] as List) {
          (entry as Map)['name'] = 'Other';
        }
        for (final pot in it['pots'] as List) {
          (pot as Map)['name'] = 'Other';
          for (final change in pot['changes'] as List) {
            (change as Map)['day'] = '2020-01-01';
          }
        }
      });
      final result = await b.read(hostile);
      expect((result.keptEaten, result.known.pots), (10, 2));
      expect(await b.rows(), before);
    });
  });

  test('three years with eight entries a day', () async {
    final (:chili, :skyr, bowl: _) = await fill(a);
    final meal = (await a.recipes.read(chili)).meal;
    final rows = <CopiedRow>[];
    for (var i = 0; i < 3 * 365 * 8; i++) {
      final day = DateTime.utc(2024).add(Duration(days: i ~/ 8));
      // As many different values as a full food table gives.
      final eaten = i.isEven
          ? Eaten.food(
              source: 'basic',
              key: 'X${100000 + i % 500}',
              name: 'Food ${i % 500}',
              per100Grams: Nutrients({
                for (final (n, it) in Nutrient.all.indexed)
                  it: Amount.known((i % 500) * 0.013 + n),
              }),
              grams: 20.0 + i % 300,
            )
          : i % 4 == 1
          ? Eaten.recipe('Chili', meal)
          : Eaten.number('Snack', 100.0 + i % 90);
      rows.add((
        table: SyncedTable.dayEntry,
        id: newId(),
        writer: 0,
        values: {
          'day': '$day'.substring(0, 10),
          'time': '${'${7 + i % 8}'.padLeft(2, '0')}:15',
          'kind': eaten.kind.name,
          'source_key': eaten.sourceKey,
          'name': eaten.name,
          'amount': eaten.amount,
          'unit': eaten.unit,
          'grams': eaten.grams,
          'nutrients': encodeAmounts(eaten.whole),
          'whole_portions': eaten.wholePortions,
          'whole_grams': eaten.wholeGrams,
        },
      ));
    }
    await a.store.write((change) => change.insertCopies(rows, savedAt: 0));

    // The longest time in which a page could not draw.
    Future<T> timed<T>(String what, Future<T> Function() action) async {
      var longest = 0;
      var isOver = false;
      final watch = Stopwatch()..start();
      final beat = Stopwatch()..start();
      Future<void> tick() async {
        while (!isOver) {
          beat.reset();
          await Future<void>.delayed(Duration.zero);
          if (beat.elapsedMilliseconds > longest) {
            longest = beat.elapsedMilliseconds;
          }
        }
      }

      final ticking = tick();
      final result = await action();
      isOver = true;
      await ticking;
      // ignore: avoid_print
      print(
        '$what: ${watch.elapsedMilliseconds} ms, at most $longest ms apart',
      );
      expect(longest, lessThan(2000), reason: what);
      return result;
    }

    final file = await timed(
      'read from the store',
      () => a.data.readAll(today: _moment(28)),
    );
    final bytes = await timed(
      'write the file',
      () async => encodeDataFile(file),
    );
    // ignore: avoid_print
    print('${rows.length} entries, ${bytes.length} bytes');
    expect(bytes.length, lessThan(mostBytes ~/ 8));
    final decoded = await timed('read it', () async => decodeDataFile(bytes));
    expect(
      (await timed('add it', () => b.data.add(decoded))).added.eaten,
      rows.length,
    );
    expect(
      (await timed('the second time', () => b.data.add(decoded))).known.eaten,
      rows.length,
    );
    expect(encodeDataFile(await b.data.readAll(today: _moment(28))), bytes);
  });
}

final _isRefused = throwsA(
  isA<DataFileException>().having(
    (it) => it.problem,
    'problem',
    FileProblem.damaged,
  ),
);
