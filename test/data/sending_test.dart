// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/sending.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' hide main;
import 'store_helper.dart';

const _barcode = '2900000000018';
const _other = '2900000000025';
final _day = DateTime(2026, 12, 31, 23, 59);

/// What leaves the phone when recipes are sent.
void main() {
  Map<String, Object?> json(Uint8List bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;

  Future<Uint8List> send(Phone phone, Picked picked) async =>
      (await Sending(phone.store, now: () => _day).prepare(picked)).bytes;

  FolderStore folders(Phone phone) => FolderStore(phone.store);
  UnitWeightStore weights(Phone phone) => UnitWeightStore(phone.store);
  ProductStore products(Phone phone) => ProductStore(phone.store);

  /// Changes the file behind the app, without the rules of the tables.
  Future<T> behind<T>(Phone phone, Future<T> Function(Database db) act) async {
    final db = await databaseFactoryFfi.openDatabase(
      storeFile(phone.folder).path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await db.execute('PRAGMA ignore_check_constraints = ON');
      return await act(db);
    } finally {
      await db.close();
    }
  }

  /// Two recipes in a folder that use one of everything: a basic food, an own
  /// food with a weight, a copied one, a package and a corrected one.
  Future<({String chili, String oats, String folder, OwnFood powder})> kitchen(
    Phone phone,
  ) async {
    final powder = await phone.foods.add('Protein powder', example.skyr);
    await weights(phone).set(powder, {KitchenUnit.tablespoon: 10});
    final copy = await phone.foods.add('Vanilla skyr', example.rice);
    await behind(
      phone,
      (db) => db.update(
        'food',
        {'copied_from_source': 'basic', 'copied_from_key': 'M711100'},
        where: 'id = ?',
        whereArgs: [copy.id],
      ),
    );
    final bar = await products(phone).keep(_barcode, 'Oat bar', example.rice);
    await weights(phone).set(bar, {KitchenUnit.piece: 40});
    final drink = await products(phone)
        .keep(_other, 'Oat drink', example.onion);
    final corrected = await phone.foods.add(
      'Oat drink, mine',
      example.skyr,
      copyOf: drink,
      barcode: _other,
    );
    final chili = await phone.cook(
      'Chili con carne',
      [basic('Minced beef', example.beef, 500), of(powder, powder.name, 30)],
      division: (portions: 4, mealsPerDay: 2),
      finished: 1900.7,
    );
    final oats = await phone.cook('Overnight oats', [
      of(copy, copy.name, 150),
      of(bar, bar.name, 40),
      of(corrected, corrected.name, 200),
    ]);
    return (
      chili: chili,
      oats: oats,
      folder: await folders(phone).make('Meal prep', recipes: [chili, oats]),
      powder: powder,
    );
  }

  group('nothing else leaves the phone', () {
    /// Puts a marked word or number into every column of every table, and what
    /// is picked gets one wherever it is not needed to cook it.
    Future<void> mark(Phone phone, Set<String> picked) =>
        behind(phone, (db) async {
          var number = 7700000000;
          const values = '{"ENERCC":7711111111}';
          final marks = {
            for (final row in await db.rawQuery(
              "SELECT name FROM sqlite_master WHERE type = 'table'",
            ))
              row['name']! as String: {
                for (final it in await db.rawQuery(
                  'PRAGMA table_info(${row['name']})',
                ))
                  it['name']! as String: it['type'] == 'TEXT'
                      ? it['name'] == 'nutrients'
                            ? values
                            : 'LEAK-${row['name']}-${it['name']}'
                      : ++number,
              },
          };
          final some = picked.first;
          // Rows that were there already.
          await db.update('recipe', {
            'origin_id': 'feedface' * 4,
            'edited_by': 'deadbeef' * 4,
            'edited_no': ++number,
            'edited_at': ++number,
            'is_shared': 1,
          });
          for (final MapEntry(key: table, value: its) in marks.entries) {
            if (!its.containsKey('changed_by')) continue;
            await db.update(table, {
              'changed_by': 'deadbeef' * 4,
              'changed_at': ++number,
            });
          }
          // Rows of their own, as living and as deleted ones.
          var rows = 0;
          Future<void> add(String table, Map<String, Object?> more) =>
              db.insert(table, {
                ...marks[table]!,
                if (marks[table]!.containsKey('id'))
                  'id': 'LEAK-$table-id-${++rows}',
                ...more,
              });
          // What the file of everything can read, but for its names.
          const readable = {
            'pot': {
              'cooked_on': '2026-12-30',
              'portions': 4,
              'meals_per_day': 1,
              'ingredients':
                  '[{"food_source":"basic","food_key":"X000000",'
                  '"food_name":"LEAK in a pot","amount":7711111111,"unit":"g",'
                  '"grams":7711111111,"nutrients":"{}"}]',
            },
            'pot_change': {
              'pot_id': 'LEAK-pot',
              'kind': 'eaten',
              'day': '2026-12-30',
              'time': '12:00',
            },
            'day_entry': {
              'day': '2026-12-30',
              'time': '12:00',
              'kind': 'number',
              'unit': 'kcal',
            },
          };
          for (final table in marks.keys) {
            await add(table, {});
            if (!marks[table]!.containsKey('deleted_at')) continue;
            await add(table, {'deleted_at': null, ...?readable[table]});
          }
          const living = {'deleted_at': null};
          await add('recipe', {...living, 'kind': 'saved'});
          await add('recipe', {'kind': 'saved', 'name': 'LEAK in the bin'});
          for (final kind in ['draft', 'older']) {
            await add('recipe', {...living, 'kind': kind, 'origin_id': some});
          }
          await add('recipe_ingredient', {
            'recipe_id': some,
            'food_name': 'LEAK taken out again',
            'food_source': 'basic',
          });
          for (final unit in ['tablespoon', 'piece']) {
            await add('unit_weight', {
              ...living,
              'food_source': 'basic',
              'food_key': 'X000000',
              'unit': unit,
            });
          }
          expect(marks.keys, containsAll(['setting', 'body_data', 'target']));
        });

    void expectNoMark(List<int> bytes) {
      final text = utf8.decode(bytes);
      for (final mark in [
        'LEAK',
        'feedface',
        'deadbeef',
        '770000000',
        '7711111111',
      ]) {
        expect(text, isNot(contains(mark)));
      }
    }

    test('not a word of any other table, row or setting', () async {
      final phone = await Phone.open();
      final (:chili, :oats, :folder, :powder) = await kitchen(phone);
      final device =
          (await phone.store.select('SELECT device_id FROM own_device'))
                  .single['device_id']!
              as String;
      await mark(phone, {chili, oats});
      // They are really there: the file of all recipes and foods has some.
      final all = await phone.data.readAll(today: _day);
      expect(all.recipes.map((it) => it.name), contains('LEAK-recipe-name'));
      expect(all.recipes.map((it) => it.originId), contains('feedface' * 4));
      expect(all.foods.map((it) => it.name), contains('LEAK-food-name'));
      expect(all.folders.map((it) => it.name), contains('LEAK-folder-name'));
      expect(all.pots.map((it) => it.name), contains('LEAK-pot-name'));
      expect(all.eaten.map((it) => it.name), contains('LEAK-day_entry-name'));

      final one = await send(phone, PickedRecipes({chili}));
      expectNoMark(one);
      expect(utf8.decode(one), isNot(contains(device)));
      // Byte for byte: nothing but this.
      expect(
        utf8.decode(one),
        jsonEncode({
          'format': 'macromamba-data',
          'version': 2,
          'saved_on': '2026-12-31',
          'foods': [
            {
              'id': powder.id,
              'name': 'Protein powder',
              'nutrients': jsonDecode(encodeAmounts(example.skyr)),
            },
          ],
          'unit_weights': [
            {
              'unit': 'tablespoon',
              'food_source': 'own',
              'food_key': powder.id,
              'grams': 10.0,
            },
          ],
          'recipes': [
            {
              'id': chili,
              'name': 'Chili con carne',
              'portions': 4.0,
              'meals_per_day': 2,
              'finished_weight_g': 1900.7,
              'ingredients': [
                for (final (source, key, name, values, grams) in [
                  ('basic', 'X000000', 'Minced beef', example.beef, 500.0),
                  ('own', powder.id, 'Protein powder', example.skyr, 30.0),
                ])
                  {
                    'food_source': source,
                    'food_key': key,
                    'food_name': name,
                    'amount': grams,
                    'unit': 'g',
                    'grams': grams,
                    'nutrients': jsonDecode(encodeAmounts(values)),
                  },
              ],
            },
          ],
        }),
      );
      for (final picked in [
        PickedRecipes({chili, oats}),
        PickedFolder(folder),
      ]) {
        final bytes = await send(phone, picked);
        expectNoMark(bytes);
        expect(utf8.decode(bytes), isNot(contains(device)));
        expect((json(bytes)['recipes']! as List), hasLength(2));
        expect(json(bytes).keys, {
          'format',
          'version',
          'saved_on',
          'folders',
          'products',
          'foods',
          'recipes',
          'unit_weights',
        });
      }
    });

    test('the name of a folder only with the whole folder', () async {
      final phone = await Phone.open();
      final (:chili, :oats, :folder, powder: _) = await kitchen(phone);
      final both = await send(phone, PickedRecipes({chili, oats}));
      expect(utf8.decode(both), isNot(contains('Meal prep')));
      expect(utf8.decode(both), isNot(contains('folder_id')));
      expect(utf8.decode(both), isNot(contains(folder)));
      final whole = json(await send(phone, PickedFolder(folder)));
      expect(whole['folders'], [
        {'id': folder, 'name': 'Meal prep'},
      ]);
    });

    test('of a looked-up package the month, not the day and time', () async {
      final phone = await Phone.open();
      final (chili: _, :oats, folder: _, powder: _) = await kitchen(phone);
      final at = DateTime.utc(2026, 11, 29, 18, 31, 7).millisecondsSinceEpoch;
      await behind(phone, (db) => db.update('product', {'fetched_at': at}));
      final file = json(await send(phone, PickedRecipes({oats})));
      expect(
        {for (final it in file['products']! as List) (it as Map)['fetched_at']},
        {DateTime.utc(2026, 11).millisecondsSinceEpoch},
      );
    });

    test('that a food was copied from another own one stays here', () async {
      final phone = await Phone.open();
      final secret = await phone.foods.add('LEAK', example.skyr);
      final copy = await phone.foods.add('Mine', example.rice, copyOf: secret);
      expect(copy.copiedFromSource, 'own');
      final id = await phone.cook('Bowl', [of(copy, 'Mine', 10)]);
      final text = utf8.decode(await send(phone, PickedRecipes({id})));
      expect(text, isNot(contains(secret.id)));
      expect(text, isNot(contains('copied_from')));
    });
  });

  group(
    'a corrected package whose correction was deleted keeps its credit',
    () {
      /// The recipe is made of the correction, which is in the bin then.
      Future<({Phone phone, String pie, OwnFood mine, Uint8List before})>
      corrected() async {
        final phone = await Phone.open();
        final drink = await products(phone)
            .keep(_other, 'Oat drink', example.onion);
        final mine = await phone.foods.add(
          'Oat drink, mine',
          example.skyr,
          copyOf: drink,
          barcode: _other,
        );
        final pie = await phone.cook('Pie', [of(mine, mine.name, 200)]);
        final before = await phone.save();
        await phone.foods.delete(mine);
        return (phone: phone, pie: pie, mine: mine, before: before);
      }

      void expectCredit(Uint8List bytes) {
        final file = json(bytes);
        expect(file['foods'], isEmpty, reason: 'it is deleted');
        final original =
            (file['products']! as List).single as Map<String, Object?>;
        expect(original['barcode'], _other);
        expect(original['source'], 'open_food_facts');
        expect(original['licence'], 'ODbL-1.0');
        final sent = decodeDataFile(bytes).recipes.single.ingredients.single;
        expect(
          (sent.source, sent.key, sent.name),
          ('product', Product.keyOf(_other), 'Oat drink, mine'),
        );
        expect(
          jsonDecode(sent.nutrients),
          jsonDecode(encodeAmounts(example.skyr)),
        );
        expect(jsonDecode(sent.nutrients), isNot(original['nutrients']));
      }

      test('in both files, in the bin and after it was emptied', () async {
        final (:phone, :pie, mine: _, before: _) = await corrected();
        expectCredit(await send(phone, PickedRecipes({pie})));
        expectCredit(await phone.save());
        final file = await phone.save();
        await phone.store.write((change) => change.emptyBin());
        expect(await phone.store.select('SELECT 1 FROM food'), isEmpty);
        expect(await phone.save(), file);
        expectCredit(await send(phone, PickedRecipes({pie})));
        // The recipe has the corrected values as before.
        final it = (await phone.recipes.read(pie)).meal.ingredients.single;
        expect((it.foodName, it.grams), ('Oat drink, mine', 200));
        expect(it.ingredient.per100Grams.isSameAs(example.skyr), isTrue);
      });

      test('also after 28 days, and in a recipe in the bin', () async {
        final (:phone, :pie, mine: _, before: _) = await corrected();
        await phone.recipes.delete(pie);
        await behind(phone, (db) => db.update('food', {'deleted_at': 1}));
        await phone.store.close();
        final again = await openStore(phone.folder);
        addTearDown(again.close);
        expect(await again.select('SELECT 1 FROM food'), isEmpty);
        expect(
          await again.select(
            'SELECT food_source, food_key FROM recipe_ingredient',
          ),
          [
            {'food_source': 'product', 'food_key': Product.keyOf(_other)},
          ],
        );
      });

      test('and back from the bin it is what it was', () async {
        final (:phone, pie: _, :mine, before: _) = await corrected();
        await phone.foods.restore(mine);
        expect((await phone.foods.usersOf(mine)).recipes, ['Pie']);
        final file = json(await phone.save());
        expect((file['foods']! as List).single, containsPair('id', mine.id));
      });

      test(
        'it is the same recipe everywhere, whichever has it still',
        () async {
          final (:phone, pie: _, mine: _, :before) = await corrected();
          final after = await phone.save();
          expect((await phone.read(after)).added, counts(0, 0));
          final friend = await Phone.open();
          expect((await friend.read(after)).added, counts(1, 0, 0, 1));
          expect((await friend.read(after)).added, counts(0, 0));
          // Only the food is new, as of every older file.
          expect((await friend.read(before)).added, counts(0, 1));
          expect((await friend.read(after)).added, counts(0, 0));
          final other = await Phone.open();
          expect((await other.read(before)).added, counts(1, 1, 0, 1));
          expect((await other.read(after)).added, counts(0, 0));
        },
      );

      test('a package with the same name and values is another one', () async {
        final phone = await Phone.open();
        final friend = await Phone.open();
        for (final (phone, code) in [(phone, _barcode), (friend, _other)]) {
          final bar = await products(phone).keep(code, 'Bar', example.rice);
          await phone.cook('Pie', [of(bar, 'Bar', 10)]);
        }
        expect(
          (await friend.read(await phone.save())).added,
          counts(1, 0, 0, 1),
        );
      });
    },
  );

  group('what goes along', () {
    test('the lowest version that can hold it', () async {
      final phone = await Phone.open();
      final (:skyr, :chili, :bowl) = await fill(phone);
      Future<Object?> version(Picked it) async =>
          json(await send(phone, it))['version'];
      expect(await version(PickedRecipes({chili, bowl})), 1);
      await weights(phone).set(skyr, {KitchenUnit.piece: 150});
      expect(await version(PickedRecipes({chili})), 1);
      expect(await version(PickedRecipes({bowl})), 2);
      final folder = await folders(phone).make('A', recipes: [chili]);
      expect(await version(PickedRecipes({chili})), 1);
      expect(await version(PickedFolder(folder)), 3);
    });

    test('basic foods are named by their key and carry their values', () async {
      final phone = await Phone.open();
      final id = await phone.cook('Chili', [
        basic('Minced beef', example.beef, 500),
      ]);
      final sent = decodeDataFile(await send(phone, PickedRecipes({id})));
      final it = sent.recipes.single.ingredients.single;
      expect((it.source, it.key, it.name), ('basic', 'X000000', 'Minced beef'));
      expect(jsonDecode(it.nutrients), containsPair('ENERCC', isNotNull));
    });

    test('a corrected package: the values of Open Food Facts with their source '
        'and licence, and the correction as such', () async {
      final phone = await Phone.open();
      final (chili: _, :oats, folder: _, powder: _) = await kitchen(phone);
      final file = json(await send(phone, PickedRecipes({oats})));
      final its = (file['products']! as List).cast<Map<String, Object?>>();
      expect(
        [for (final it in its) (it['barcode'], it['name'])],
        [(_barcode, 'Oat bar'), (_other, 'Oat drink')],
      );
      for (final it in its) {
        expect(it['source'], 'open_food_facts');
        expect(it['licence'], 'ODbL-1.0');
      }
      final foods = (file['foods']! as List).cast<Map<String, Object?>>();
      final corrected = foods.singleWhere((it) => it['barcode'] == _other);
      expect(corrected['name'], 'Oat drink, mine');
      expect(corrected['copied_from_source'], 'product');
      expect(corrected['copied_from_key'], Product.keyOf(_other));
      expect(corrected['nutrients'], isNot(its.last['nutrients']));
      // Only the weights of what is in it.
      expect(
        [
          for (final it in file['unit_weights']! as List)
            ((it as Map)['food_source'], it['unit']),
        ],
        [('product', 'piece')],
      );
    });

    test('a recipe with an own food that was deleted keeps its name and '
        'values', () async {
      final phone = await Phone.open();
      final (:skyr, chili: _, :bowl) = await fill(phone);
      await phone.foods.delete(skyr);
      final bytes = await send(phone, PickedRecipes({bowl}));
      final file = decodeDataFile(bytes);
      expect(file.foods, isEmpty);
      final friend = await Phone.open();
      expect((await friend.read(bytes)).added, counts(1, 0));
      final it = (await friend.recipes.read(bowl)).meal.ingredients.first;
      expect((it.foodName, it.grams), ('Skyr', 200));
      expect(it.ingredient.per100Grams.isSameAs(skyr.per100Grams), isTrue);
    });

    test(
      'nothing of an empty folder, one in the bin or a deleted recipe',
      () async {
        final phone = await Phone.open();
        final (skyr: _, :chili, :bowl) = await fill(phone);
        final empty = await folders(phone).make('Empty');
        expect(
          json(await send(phone, PickedFolder(empty)))['recipes'],
          isEmpty,
        );
        await phone.recipes.delete(chili);
        final rest = await send(phone, PickedRecipes({chili, bowl}));
        expect(decodeDataFile(rest).recipes.single.name, 'Bowl');
        final folder = await folders(phone).make('A', recipes: [bowl]);
        await folders(phone).delete(folder);
        final gone = decodeDataFile(await send(phone, PickedFolder(folder)));
        expect([...gone.recipes, ...gone.folders], isEmpty);
      },
    );

    test(
      '60 recipes of a folder, and more than SQLite takes at once',
      () async {
        final phone = await Phone.open();
        final id = await phone.cook('A', [basic('Rice', example.rice, 1)]);
        final folder = await folders(phone).make('Sixty', recipes: [id]);
        final all = {id};
        await behind(phone, (db) async {
          final recipe = (await db.query('recipe')).single;
          final ingredient = (await db.query('recipe_ingredient')).single;
          final batch = db.batch();
          for (var i = 1; i < 1100; i++) {
            final next = newId();
            all.add(next);
            batch
              ..insert('recipe', {
                ...recipe,
                'id': next,
                'name': 'R $i',
                'folder_id': i < 60 ? folder : null,
              })
              ..insert('recipe_ingredient', {
                ...ingredient,
                'id': newId(),
                'recipe_id': next,
              });
          }
          await batch.commit(noResult: true);
        });
        final some = decodeDataFile(await send(phone, PickedFolder(folder)));
        expect(some.recipes, hasLength(60));
        final sent = decodeDataFile(await send(phone, PickedRecipes(all)));
        expect({for (final it in sent.recipes) it.id}, all);
        expect(sent.recipes.every((it) => it.ingredients.length == 1), isTrue);
      },
    );

    test('sending changes nothing on this phone', () async {
      final phone = await Phone.open();
      final (:chili, oats: _, :folder, powder: _) = await kitchen(phone);
      final before = await phone.everything();
      await send(phone, PickedRecipes({chili}));
      await send(phone, PickedFolder(folder));
      expect(await phone.everything(), before);
    });
  });

  test(
    '"Get data from a file" takes it, with the same 628 kcal, and twice adds '
    'nothing',
    () async {
      final phone = await Phone.open();
      final foods = [
        basic('Minced beef', example.beef, 500),
        basic('Kidney beans', example.beans, 255),
        basic('Tomatoes, tin', example.tomatoes, 400),
        basic('Onion', example.onion, 160),
        basic('Oil', example.oil, 20),
        basic('Rice, dry', example.rice, 250),
      ];
      final chili = await phone.cook('Chili con carne', foods);
      final folder = await folders(phone).make('Meal prep', recipes: [chili]);
      final friend = await Phone.open();
      final file = await send(phone, PickedFolder(folder));
      expect((await friend.read(file)).added, counts(1, 0, 0, 0, 1));
      double calories(OpenMeal meal) =>
          [
            for (final it in meal.ingredients)
              (it.ingredient.per100Grams[Nutrient.calories] as KnownAmount)
                      .value *
                  it.grams /
                  100,
          ].reduce((a, b) => a + b) /
          meal.portions;
      final got = (await friend.recipes.read(chili)).meal;
      expect(calories(got).round(), 628);
      expect(calories(got), calories((await phone.recipes.read(chili)).meal));
      expect((await friend.recipes.readAll()).single.folderId, folder);
      final once = await friend.everything();
      final again = await friend.read(file);
      expect(again.added, counts(0, 0));
      expect(await friend.everything(), once);
      // Nor when it comes back.
      expect((await phone.read(file)).added, counts(0, 0));
    },
  );

  test('everything of the kitchen arrives', () async {
    final phone = await Phone.open();
    final (chili: _, oats: _, :folder, powder: _) = await kitchen(phone);
    final friend = await Phone.open();
    final file = await send(phone, PickedFolder(folder));
    expect((await friend.read(file)).added, counts(2, 3, 2, 2, 1));
    expect(await friend.menu(), await phone.menu());
  });

  group('the name of the file', () {
    test('says what is in it, and nothing else', () {
      for (final (name, file) in [
        ('Chili con carne', 'Macromamba-Chili-con-carne.json'),
        ('Żurek z jajkiem (2)', 'Macromamba-Żurek-z-jajkiem-2.json'),
        ('Rezepte 3', 'Macromamba-Rezepte-3.json'),
        (
          '../../databases/macromamba.db',
          'Macromamba-databases-macromamba-db.json',
        ),
        ('a/b\\c:d*e?f"g<h>i|j', 'Macromamba-a-b-c-d-e-f-g-h-i-j.json'),
        ('Soup\u202Egnp.exe\u0000\n', 'Macromamba-Soup-gnp-exe.json'),
        ('🌶🔥', 'Macromamba.json'),
        ('   ', 'Macromamba.json'),
        ('-- Pie --', 'Macromamba-Pie.json'),
        ('カレー', 'Macromamba-カレー.json'),
        // Signs that nobody sees, some of them among the letters and accents.
        ('Herzkuchen ❤\uFE0F', 'Macromamba-Herzkuchen.json'),
        ('☕\uFE0F Soup ☕\uFE0F hot', 'Macromamba-Soup-hot.json'),
        ('1\uFE0F\u20E3 Pot', 'Macromamba-1-Pot.json'),
        ('a\u200Db\u034Fc\u3164d\u00ADe', 'Macromamba-a-b-c-d-e.json'),
        ('❤\uFE0F', 'Macromamba.json'),
      ]) {
        expect(sentFileName(name), file);
      }
    });

    test('is one that every phone can store', () {
      for (final name in [
        'Donauwelle ' * 40,
        'ż' * 500,
        '語' * 500,
        // Letters with a hundred accents each.
        'e${'\u0301' * 100}' * 50,
        '👨‍👩‍👧' * 100,
      ]) {
        final file = sentFileName(name);
        expect(utf8.encode(file).length, lessThanOrEqualTo(200));
        expect(file, startsWith('Macromamba'));
        expect(file, endsWith('.json'));
        expect(file, isNot(contains('-.json')));
      }
    });
  });
}
