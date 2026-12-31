// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
import 'package:macromamba/domain/pot.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' show Phone, fill;
import 'stored_rows.dart' show changed;

const _day = '2026-12-20';
const _barcode = '2900000000032';
final _evening = DateTime(2026, 12, 20, 18, 30);

/// Two phones with the same pot of ten portions, and files that go between them.
void main() {
  late Phone a, b;
  late String pot;

  PotStore pots(Phone it, [DateTime? now]) =>
      PotStore(it.store, now: () => now ?? _evening);
  Future<num> left(Phone it) async => (await pots(it).read(pot)).left.number;
  Future<AddedData> give(Phone from, Phone to) async =>
      to.read(await from.save());
  Future<List<DayEntry>> day(Phone it) async =>
      (await DayStore(it.store).read(_day)).entries;
  Future<String?> tieOf(Phone it) async =>
      (await it.store.select(
            'SELECT c.id FROM day_entry e JOIN pot_change c '
            'ON c.id = e.pot_change_id AND c.deleted_at IS NULL',
          )).firstOrNull?['id']
          as String?;

  Future<void> eraseAll(Phone it) async {
    await pots(it).delete(pot);
    await it.store.write((change) => change.emptyBin());
  }

  setUp(() async {
    a = await Phone.open();
    b = await Phone.open();
    final (:chili, skyr: _, bowl: _) = await fill(a);
    pot = await pots(a).cook((
      recipeId: chili,
      name: 'Chili',
      meal: (await a.recipes.read(chili)).meal,
      division: (portions: 10, mealsPerDay: 2),
      cookedOn: _evening,
    ));
    await give(a, b);
  });

  group('a portion eaten, sent, and then counted', () {
    for (final (name, minutes) in [
      ('within the same minute', 0),
      ('after the clock went back', -50),
    ]) {
      test('$name is in the count on both phones', () async {
        await pots(a).take(pot, PotChangeKind.eaten, Portions.one);
        await give(a, b);
        await pots(
          a,
          _evening.add(Duration(minutes: minutes)),
        ).count(pot, Portions.whole(6));
        await give(a, b);
        expect((await left(a), await left(b)), (6, 6));
        await give(b, a);
        await give(a, b);
        expect((await left(a), await left(b)), (6, 6));
        // And what follows is not.
        await pots(a).take(pot, PotChangeKind.eaten, Portions.one);
        await give(a, b);
        expect((await left(a), await left(b)), (5, 5));
      });
    }

    test('by both', () async {
      await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
      await give(b, a);
      await pots(a).count(pot, Portions.whole(8));
      await give(a, b);
      await pots(b).take(pot, PotChangeKind.given, Portions.one);
      await give(b, a);
      await give(a, b);
      expect((await left(a), await left(b)), (await left(b), await left(a)));
    });
  });

  group('a pot in the bin of the other phone', () {
    test('gives what was taken out, and nothing else of itself', () async {
      await pots(b).take(pot, PotChangeKind.eaten, Portions.whole(7));
      await pots(b).take(pot, PotChangeKind.thrown, Portions.whole(3));
      await pots(b).delete(pot);
      final bytes = await b.save();
      final file = decodeDataFile(bytes);
      expect(file.pots, isEmpty);
      expect(file.removedPots.single.changes, hasLength(2));
      expect(utf8.decode(bytes), contains('"removed_pots"'));

      final result = await a.read(bytes);
      expect(result.filledPots, 1);
      expect(result.added.pots, 0);
      expect(await day(a), hasLength(1));
      expect(await left(a), 0);
      expect(await pots(a).readAll(), hasLength(1));
      expect(await tieOf(a), isNotNull);

      final before = await a.everything();
      expect((await a.read(bytes)).filledPots, 0);
      expect(await a.everything(), before);

      // Whoever has never had it gets only the day.
      final c = await Phone.open();
      await c.read(bytes);
      expect(await day(c), hasLength(1));
      expect(await c.store.select('SELECT id FROM pot'), isEmpty);
      expect(await c.store.select('SELECT id FROM pot_change'), isEmpty);
      // Until it comes back.
      await pots(b).bringBack(pot);
      await give(b, c);
      expect(await left(c), 0);
      expect(await tieOf(c), await tieOf(b));
    });

    test('is not in the file if nothing was taken out', () async {
      await pots(b).delete(pot);
      final file = decodeDataFile(await b.save());
      expect([...file.pots, ...file.removedPots], isEmpty);
      expect((await give(b, a)).filledPots, 0);
      expect(await left(a), 10);
    });

    test('and back again: the portion can be corrected here', () async {
      await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
      await pots(b).delete(pot);
      await give(b, a);
      await pots(b).bringBack(pot);
      await give(b, a);
      expect(await left(a), 9);
      final entry = (await day(a)).single;
      await DayStore(a.store)
          .change(entry, entry.eaten.inPortions(3), entry.at);
      expect(await left(a), 7);
    });

    test('a corrected entry that came without its pot takes its own', () async {
      await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
      await pots(b).delete(pot);
      final c = await Phone.open();
      await give(b, c);
      final entry = (await day(c)).single;
      await DayStore(c.store)
          .change(entry, entry.eaten.inPortions(3), entry.at);
      await pots(b).bringBack(pot);
      final bytes = await b.save();
      await c.read(bytes);
      expect(await left(c), 7);
      expect(await tieOf(c), isNotNull);
      final before = await c.everything();
      await c.read(bytes);
      expect(await c.everything(), before);
    });
  });

  test('of a pot erased on the other phone what was eaten counts', () async {
    await pots(b).take(pot, PotChangeKind.eaten, Portions.whole(4));
    await pots(b).take(pot, PotChangeKind.given, Portions.one);
    await eraseAll(b);
    final bytes = await b.save();
    expect(decodeDataFile(bytes).removedPots.single.changes, hasLength(1));
    expect((await a.read(bytes)).filledPots, 1);
    expect(await left(a), 6);
    expect(await pots(a).readAll(), hasLength(1));
    final before = await a.everything();
    await a.read(bytes);
    expect(await a.everything(), before);
    // Taken back on the day, it is back in the pot.
    await DayStore(a.store).remove((await day(a)).single, backInPot: true);
    expect(await left(a), 10);
  });

  test('also if the file says nothing of the pot', () async {
    await pots(b).take(pot, PotChangeKind.eaten, Portions.whole(4));
    await pots(b).delete(pot);
    // A phone that has never had the pot hands the day on.
    final c = await Phone.open();
    await give(b, c);
    final bytes = await c.save();
    expect(decodeDataFile(bytes).removedPots, isEmpty);
    await a.read(bytes);
    expect(await left(a), 6);
    // Nor does it count twice when the file of the phone that knows it comes.
    await give(b, a);
    expect(await left(a), 6);
  });

  test('nor is one lost on its way over a phone that erased the pot', () async {
    final c = await Phone.open();
    await give(a, c);
    await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
    await eraseAll(b);
    await pots(a).take(pot, PotChangeKind.eaten, Portions.two);
    await give(a, b);
    await give(b, c);
    expect(await left(c), 7);
    await give(c, a);
    expect(await left(a), 7);
  });

  test(
    'a portion on a day stays when its pot is erased, and no longer',
    () async {
      Future<int> kept() async =>
          (await b.store.select('SELECT id FROM pot_change')).length;
      await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
      await eraseAll(b);
      expect(await kept(), 1);
      final entry = (await day(b)).single;
      await DayStore(b.store)
          .change(entry, entry.eaten.inPortions(3), entry.at);
      await give(b, a);
      expect(await left(a), 7);
      await DayStore(b.store).remove((await day(b)).single);
      await b.store.write((change) => change.emptyBin());
      expect(await kept(), 0);
    },
  );

  for (final isErased in [false, true]) {
    test('counted, clock set back, eaten, the pot '
        '${isErased ? 'erased' : 'in the bin and back'}', () async {
      final early = _evening.subtract(const Duration(hours: 5));
      final c = await Phone.open();
      await pots(a).count(pot, Portions.whole(6));
      if (isErased) await give(a, c);
      await pots(a, early).take(pot, PotChangeKind.eaten, Portions.one);
      expect(await left(a), 5);
      if (isErased) {
        await eraseAll(a);
      } else {
        await pots(a).delete(pot);
      }
      await give(a, c);
      if (!isErased) {
        await pots(a).bringBack(pot);
        await give(a, c);
        expect(await tieOf(c), await tieOf(a));
      }
      expect(await left(c), 5);
      expect((await day(c)).single.at.time, '13:30');
    });
  }

  test('and with an amount that was corrected here meanwhile', () async {
    final early = _evening.subtract(const Duration(hours: 5));
    final c = await Phone.open();
    await pots(a).count(pot, Portions.whole(6));
    await pots(a, early).take(pot, PotChangeKind.eaten, Portions.one);
    await pots(a).delete(pot);
    await give(a, c);
    final entry = (await day(c)).single;
    await DayStore(c.store).change(entry, entry.eaten.inPortions(3), entry.at);
    await pots(a).bringBack(pot);
    await give(a, c);
    expect(await left(c), 3);
  });

  test('an entry that is corrected while its pot is in the bin', () async {
    await pots(a).take(pot, PotChangeKind.eaten, Portions.one);
    await pots(a).delete(pot);
    final entry = (await day(a)).single;
    await DayStore(a.store).change(entry, entry.eaten.inPortions(3), entry.at);
    await pots(a).bringBack(pot);
    expect(await left(a), 7);
    expect(await tieOf(a), isNotNull);
    // Of one that somebody had counted since, the number stays.
    await pots(a).count(pot, Portions.whole(6));
    await pots(a).delete(pot);
    final now = (await day(a)).single;
    await DayStore(a.store).change(now, now.eaten.inPortions(1), now.at);
    await pots(a).bringBack(pot);
    expect(await left(a), 6);
  });

  group('for what the values are is never guessed', () {
    Future<OwnFood> juice(Phone it, {bool? isMillilitres}) => it.foods.add(
      'Juice',
      example.banana,
      barcode: _barcode,
      isPer100Millilitres: isMillilitres,
    );
    Future<bool?> labelOf(Phone it, String name) async =>
        (await it.foods.readAll())
            .firstWhere((food) => food.name.startsWith(name))
            .isPer100Millilitres;

    test('of a food that loses its package in a file', () async {
      await juice(a);
      await ProductStore(b.store)
          .keep(_barcode, 'Other', example.rice, isPer100Millilitres: true);
      await give(a, b);
      expect(await labelOf(b, 'Juice'), isNull);
    });

    test('of a copy beside it, or one without its package', () async {
      final food = await juice(a);
      final copy = await a.foods.add('Beside', example.rice, copyOf: food);
      expect(copy.isPer100Millilitres, isNull);
      final other = await a.foods.add(
        'Other name',
        example.rice,
        isFromPackage: true,
      );
      expect(other.isPer100Millilitres, isNull);
      await give(a, b);
      expect(await labelOf(b, 'Beside'), isNull);
      expect(await labelOf(b, 'Other name'), isNull);
    });

    test('of one that comes back from the bin without its package', () async {
      final food = await juice(a);
      await a.foods.delete(food);
      await a.foods.add('New', example.rice, barcode: _barcode);
      await a.foods.restore(food);
      expect(await labelOf(a, 'Juice'), isNull);
    });

    test('and what was typed in stays for 100 g', () async {
      await a.foods.add('Typed', example.rice);
      await give(a, b);
      expect(await labelOf(b, 'Typed'), isFalse);
    });

    test('a file without the word means the same as an old store', () async {
      final food = await juice(a);
      await a.foods.add('Beside', example.rice, copyOf: food);
      await a.foods.add('Typed', example.rice);
      final whole = await a.data.readAll(today: _evening);
      final bytes = encodeDataFile(
        DataFile(
          savedOn: whole.savedOn,
          foods: whole.foods,
          recipes: whole.recipes,
          weights: whole.weights,
        ),
      );
      expect((jsonDecode(utf8.decode(bytes)) as Map)['version'], lessThan(4));
      expect(utf8.decode(bytes), isNot(contains('values_per')));
      final c = await Phone.open();
      await c.read(bytes);
      expect(await labelOf(c, 'Juice'), isNull);
      expect(await labelOf(c, 'Beside'), isNull);
      expect(await labelOf(c, 'Typed'), isFalse);
    });
  });

  test('an entry is the same after its correction was deleted', () async {
    final product = await ProductStore(a.store)
        .keep(_barcode, 'Package', example.rice, isPer100Millilitres: true);
    final mine = await a.foods.add(
      'Mine',
      example.banana,
      copyOf: product,
      barcode: _barcode,
    );
    await DayStore(a.store).add(
      Eaten.food(
        source: mine.source,
        key: mine.key,
        name: 'Mine',
        per100Grams: mine.per100Grams,
        grams: 200,
      ),
      (day: _day, time: '08:00'),
    );
    await give(a, b);
    await a.foods.delete(mine);
    final result = await give(a, b);
    expect((result.keptEaten, result.known.eaten), (0, 1));
  });

  group('what a phone could not read back', () {
    test('is refused in a file before anything is written', () async {
      final values = {
        for (var i = 0; i < 500; i++) 'N${'$i'.padLeft(39, '0')}': 1234567890.5,
      };
      final saved = await a.save();
      final bytes = changed(saved, (it) {
        final sets = it['nutrient_sets']! as List;
        final it0 = (it['pots']! as List).single as Map;
        sets.add(values);
        it0['ingredients'] = List.filled(5000, {
          ...(it0['ingredients'] as List).first as Map,
          'nutrients': sets.length - 1,
        });
      });
      expect(bytes.length, lessThan(1000000));
      expect(
        () => decodeDataFile(bytes),
        throwsA(
          isA<DataFileException>().having(
            (it) => it.problem,
            'problem',
            FileProblem.damaged,
          ),
        ),
      );
      // Also if each pot alone is small enough.
      final many = changed(saved, (it) {
        final sets = it['nutrient_sets']! as List;
        final first = (it['pots']! as List).single as Map;
        sets.add(values);
        it['pots'] = [
          for (var i = 0; i < 2000; i++)
            {
              ...first,
              'id': i.toRadixString(16).padLeft(32, '0'),
              'ingredients': List.filled(20, {
                ...(first['ingredients'] as List).first as Map,
                'nutrients': sets.length - 1,
              }),
            },
        ];
      });
      expect(() => decodeDataFile(many), throwsA(isA<DataFileException>()));
    });

    test('is not cooked either, and all that is can be sent', () async {
      const nutrients =
          '{"ENERCC":100.123456,"PROCNT":12.123456,"FAT":3.123456,'
          '"CHOAVL":10.123456,"FIBTG":1.123456,"NACL":0.123456,'
          '"SUGAR":4.123456,"FASAT":1.123456}';
      OpenMeal mealOf(int count) => OpenMeal(
        id: 'a' * 32,
        portions: 10,
        ingredients: [
          for (var i = 0; i < count; i++)
            OpenIngredient(
              id: 'b' * 32,
              position: i,
              foodSource: 'basic',
              foodKey: 'X000000',
              foodName: 'Onion $i',
              ingredient: Ingredient(
                per100Grams: decodeAmounts(nutrients),
                grams: 100,
              ),
            ),
        ],
      );
      Future<String> cook(int count) => pots(a).cook((
        recipeId: null,
        name: 'Large',
        meal: mealOf(count),
        division: (portions: 10, mealsPerDay: 2),
        cookedOn: _evening,
      ));
      // The largest one, found as somebody would who adds one food at a time.
      var (fits, isTooMany) = (1500, 20000);
      while (isTooMany - fits > 1) {
        final count = (fits + isTooMany) ~/ 2;
        try {
          await pots(a).delete(await cook(count));
          await a.store.write((change) => change.emptyBin());
          fits = count;
        } on StoreException {
          isTooMany = count;
        }
      }
      await cook(fits);
      final longest =
          (await a.store.select(
                'SELECT MAX(length(CAST(ingredients AS BLOB))) AS most FROM pot',
              )).single['most']!
              as int;
      expect(longest, inInclusiveRange(mostPotBytes - 1000, mostPotBytes));
      final c = await Phone.open();
      expect((await give(a, c)).added.pots, 2);
    });
  });

  test('a wrong list of pots in the bin is refused', () async {
    await pots(b).take(pot, PotChangeKind.eaten, Portions.one);
    final used = await b.save();
    await pots(b).delete(pot);
    final bytes = await b.save();
    Map<String, Object?> removed(Map<String, Object?> it) =>
        (it['removed_pots']! as List).single as Map<String, Object?>;
    for (final (what, wrong) in <(String, void Function(Map<String, Object?>))>[
      ('no list', (it) => it['removed_pots'] = {}),
      ('no pot', (it) => it['removed_pots'] = [1]),
      ('nothing taken', (it) => removed(it)['changes'] = <Object?>[]),
      ('no id', (it) => removed(it).remove('id')),
      ('another field', (it) => removed(it)['name'] = 'Chili'),
      ('a wrong id', (it) => removed(it)['id'] = "'; DROP TABLE pot"),
      ('not the pot of the entry', (it) => removed(it)['id'] = 'e' * 32),
      ('twice', (it) => it['removed_pots'] = [removed(it), removed(it)]),
      (
        'taken twice',
        (it) => removed(it)['changes'] = [
          ...removed(it)['changes']! as List,
          ...removed(it)['changes']! as List,
        ],
      ),
    ]) {
      expect(
        () => decodeDataFile(changed(bytes, wrong)),
        throwsA(isA<DataFileException>()),
        reason: what,
      );
    }
    // In use and in the bin at once.
    expect(
      () => decodeDataFile(
        changed(used, (it) {
          final pot = (it['pots']! as List).single as Map;
          it['removed_pots'] = [
            {'id': pot['id'], 'changes': pot['changes']},
          ];
          pot['changes'] = <Object?>[];
        }),
      ),
      throwsA(isA<DataFileException>()),
    );
  });
}
