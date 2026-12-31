// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/own_foods.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' hide main;

const _barcode = '2900000000018';
const _other = '2900000000025';

/// What came with the third version of the file: folders and scanned packages.
void main() {
  Map<String, Object?> json(Uint8List bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  Uint8List bytesOf(Object? json) => utf8.encode(jsonEncode(json));

  /// Which recipes are in which folder.
  Future<Map<String, List<String>>> shelf(Phone phone) async {
    final names = {
      for (final it in await FolderStore(phone.store).readAll()) it.id: it.name,
    };
    final shelf = {
      for (final name in names.values) name: <String>[],
      '': <String>[],
    };
    for (final it in await phone.recipes.readAll()) {
      shelf[names[it.folderId] ?? '']!.add(it.name);
    }
    for (final its in shelf.values) {
      its.sort();
    }
    return shelf;
  }

  /// A trifle with a scanned package, and a folder with it in it.
  Future<({String trifle, String folder, Product biscuits})> trifle(
    Phone phone, {
    String folder = 'Desserts',
  }) async {
    final biscuits = await ProductStore(phone.store)
        .keep(_barcode, 'Oat biscuits', example.rice);
    final trifle = await phone.cook('Trifle', [
      of(biscuits, biscuits.name, 150),
      basic('Onion', example.onion, 20),
    ]);
    return (
      trifle: trifle,
      folder: await FolderStore(phone.store).make(folder, recipes: [trifle]),
      biscuits: biscuits,
    );
  }

  test('the newest form is only written for a folder or a package', () async {
    final phone = await Phone.open();
    final (:skyr, :chili, bowl: _) = await fill(phone);
    expect(json(await phone.save())['version'], 1);
    await UnitWeightStore(phone.store).set(skyr, {KitchenUnit.piece: 150});
    final second = await phone.save();
    expect(json(second)['version'], 2);
    expect(json(second).keys, isNot(contains('folders')));

    final folder = await FolderStore(phone.store).make('A', recipes: [chili]);
    expect(json(await phone.save())['version'], 3);
    // Neither in a folder that lies in the bin nor told that there was one.
    await FolderStore(phone.store).delete(folder);
    expect(await phone.save(), second);

    await ProductStore(phone.store).keep(_barcode, 'Bar', example.rice);
    final third = json(await phone.save());
    expect(third['version'], 3);
    expect((third['products']! as List).single, {
      'barcode': _barcode,
      'name': 'Bar',
      'source': 'open_food_facts',
      'licence': 'ODbL-1.0',
      'fetched_at': isA<int>(),
      'nutrients': isA<Map<String, Object?>>(),
    });
  });

  test(
    'folders come with their recipes, also an empty one, and once',
    () async {
      final old = await Phone.open();
      final (:chili, :bowl, skyr: _) = await fill(old);
      await FolderStore(old.store).make('Dinner', recipes: [chili]);
      await FolderStore(old.store).make('Empty');
      final file = await old.save();
      final phone = await Phone.open();
      expect((await phone.read(file)).added, counts(2, 1, 0, 0, 2));
      expect(await shelf(phone), {
        'Dinner': ['Chili'],
        'Empty': <String>[],
        '': ['Bowl'],
      });
      final once = await phone.everything();
      final again = await phone.read(file);
      expect(again.added, counts(0, 0));
      expect(again.known, counts(2, 1, 0, 0, 2));
      expect(await phone.everything(), once);
      expect((await old.read(await phone.save())).added, counts(0, 0));
    },
  );

  test('a recipe that is here stays where it is, and the folder that is here '
      'keeps its name', () async {
    final old = await Phone.open();
    final (:chili, :bowl, skyr: _) = await fill(old);
    final dinner = await FolderStore(old.store)
        .make('Dinner', recipes: [chili, bowl]);
    final file = await old.save();
    final phone = await Phone.open();
    await phone.read(file);
    await FolderStore(phone.store).rename(dinner, 'Evening');
    await FolderStore(phone.store).move([bowl], null);
    await old.cook('New', [basic('Onion', example.onion, 1)]);
    final newer = (await old.recipes.readAll()).firstWhere(
      (it) => it.name == 'New',
    );
    await FolderStore(old.store).move([newer.id], dinner);
    final before = await phone.everything();
    expect((await phone.read(await old.save())).added, counts(1, 0));
    expect(
      await phone.everything(),
      containsAll(before.where((it) => !it.startsWith('own_device'))),
    );
    expect(await shelf(phone), {
      'Evening': ['Chili', 'New'],
      '': ['Bowl'],
    });
  });

  test('a folder with the same name is the same one', () async {
    final old = await Phone.open();
    await trifle(old, folder: 'Desserts');
    final phone = await Phone.open();
    final mine = await FolderStore(phone.store).make('desserts');
    final read = await phone.read(await old.save());
    expect((read.added.folders, read.known.folders), (0, 1));
    expect(await shelf(phone), {
      'desserts': ['Trifle'],
      '': <String>[],
    });
    expect((await phone.recipes.readAll()).single.folderId, mine);
  });

  test('two folders of the file with one name both come', () async {
    final old = await Phone.open();
    final (:chili, :bowl, skyr: _) = await fill(old);
    await FolderStore(old.store).make('A', recipes: [chili]);
    await FolderStore(old.store).make('A', recipes: [bowl]);
    final phone = await Phone.open();
    final file = await old.save();
    expect((await phone.read(file)).added.folders, 2);
    expect((await phone.read(file)).added, counts(0, 0));
    expect({
      for (final it in await phone.recipes.readAll()) it.folderId,
    }, hasLength(2));
  });

  test('a folder in the bin stays there, and the recipes that lie in it get no '
      'other one', () async {
    final old = await Phone.open();
    final (:chili, :bowl, skyr: _) = await fill(old);
    final dinner = await FolderStore(old.store)
        .make('Dinner', recipes: [chili, bowl]);
    final phone = await Phone.open();
    final file = await old.save();
    await phone.read(file);
    await FolderStore(phone.store).delete(dinner);
    await phone.recipes.delete(chili);
    expect((await phone.read(file)).added, counts(1, 0, 0, 0, 1));
    expect(await shelf(phone), {
      'Dinner': ['Chili'],
      '': ['Bowl'],
    });
    // Also when it is erased.
    await phone.store.write((change) => change.emptyBin());
    final folder = (await FolderStore(phone.store).readAll()).single.id;
    expect(folder, isNot(dinner));
    await FolderStore(phone.store).delete(folder);
    await phone.store.write((change) => change.emptyBin());
    expect((await phone.read(file)).added.folders, 1);
    expect((await shelf(phone))['Dinner'], isEmpty);
  });

  test('what the phone knows of a package stays, and is said', () async {
    final old = await Phone.open();
    await trifle(old);
    await ProductStore(old.store).keep(_other, 'Same', example.beef);
    final phone = await Phone.open();
    final mine = ProductStore(phone.store);
    await mine.keep(_barcode, 'Oat biscuits', example.beef);
    await mine.keep(_other, 'Same', example.beef);
    const rows = 'SELECT * FROM product ORDER BY id';
    final before = await phone.store.select(rows);
    final read = await phone.read(await old.save());
    expect((read.added.products, read.known.products), (0, 1));
    expect(read.keptProducts, 1);
    expect(await phone.store.select(rows), before);
  });

  test('a correction does not become a second one for the package', () async {
    final old = await Phone.open();
    final (:biscuits, folder: _, trifle: _) = await trifle(old);
    await old.foods.add(
      'Theirs',
      example.beef,
      copyOf: biscuits,
      barcode: _barcode,
    );
    final phone = await Phone.open();
    final here = await ProductStore(phone.store)
        .keep(_barcode, 'Oat biscuits', example.rice);
    await phone.foods.add(
      'Mine',
      example.onion,
      copyOf: here,
      barcode: _barcode,
    );
    final file = await old.save();
    expect((await phone.read(file)).added.foods, 1);
    expect(
      {for (final it in await phone.foods.readAll()) it.name: it.barcode},
      {'Mine': _barcode, 'Theirs': null},
    );
    final before = await phone.everything();
    expect((await phone.read(file)).added, counts(0, 0));
    expect(await phone.everything(), before);
  });

  test('what a scan finds here, and what is offered to eat again, stays, with '
      'or without a product of its own', () async {
    final old = await Phone.open();
    final theirs = await ProductStore(old.store)
        .keep(_barcode, 'Bar', example.rice);
    final right = await old.foods.add(
      'Bar right',
      example.onion,
      copyOf: theirs,
      barcode: _barcode,
    );
    final file = await old.save();
    final phone = await Phone.open();
    final mine = await ProductStore(phone.store)
        .keep(_barcode, 'Riegel', example.beans);
    final days = DayStore(phone.store);
    await days.add(
      Eaten.food(
        source: mine.source,
        key: mine.key,
        name: mine.name,
        per100Grams: mine.per100Grams,
        grams: 100,
      ),
      (day: '2026-12-30', time: '18:30'),
    );
    Future<void> check() async {
      final again = (await days.readAgain('2026-12-31')).single;
      expect((again.name, again.sourceKey), ('Riegel', mine.key));
      final foods = OwnFoods(phone.store);
      await foods.load();
      expect(foods.withBarcode(_barcode)!.key, mine.key);
      expect((foods.products.single.name), 'Riegel');
      foods.dispose();
    }

    final read = await phone.read(file);
    expect((read.added.foods, read.keptProducts), (1, 1));
    await check();
    expect((await phone.read(file)).added, counts(0, 0));
    // Deleted here, it comes again as a new thing, and still without it.
    await phone.foods.delete((await phone.foods.readAll()).single);
    expect((await phone.read(file)).added, counts(0, 1));
    expect((await phone.read(file)).added, counts(0, 0));
    await check();

    // One that is here already with its barcode keeps it.
    final fresh = await Phone.open();
    await fresh.read(file);
    await fresh.read(file);
    final it = (await fresh.foods.readAll()).single;
    expect((it.id, it.barcode), (right.id, _barcode));
  });

  test('of several own foods of a file for one package, the one that a scan '
      'finds there stands for it', () async {
    final old = await Phone.open();
    for (final (name, values) in [
      ('Zwei', example.beans),
      ('One', example.onion),
      ('Two', example.beef),
    ]) {
      await old.foods.add(name, values, barcode: _barcode);
    }
    final there = OwnFoods(old.store);
    await there.load();
    addTearDown(there.dispose);
    final file = await old.save();
    final phone = await Phone.open();
    expect((await phone.read(file)).added, counts(0, 3));
    expect(
      {for (final it in await phone.foods.readAll()) it.name: it.barcode},
      {'One': _barcode, 'Two': null, 'Zwei': null},
    );
    expect(
      there.withBarcode(_barcode)!.key,
      [
        for (final it in await phone.foods.readAll())
          if (it.barcode != null) it.id,
      ].single,
    );
    expect((await phone.read(file)).added, counts(0, 0));
  });

  test('a renamed folder does not take in another one of the file', () async {
    final old = await Phone.open();
    final (:chili, :bowl, skyr: _) = await fill(old);
    final dinner = await FolderStore(old.store)
        .make('Dinner', recipes: [chili]);
    final phone = await Phone.open();
    await phone.read(await old.save());
    await FolderStore(phone.store).rename(dinner, 'Evening');
    await phone.recipes.delete(bowl);
    await FolderStore(old.store).make('Evening', recipes: [bowl]);
    final file = await old.save();
    expect((await phone.read(file)).added, counts(1, 0, 0, 0, 1));
    expect({
      for (final it in await phone.recipes.readAll()) it.folderId,
    }, hasLength(2));
    expect((await phone.read(file)).added, counts(0, 0));
  });

  test('the recipe with a package from an older file is known', () async {
    final old = await Phone.open();
    await trifle(old);
    // As versions 1 and 2 were written: the package looks like a food that is
    // gone.
    final file = json(await old.save());
    final recipe = (file['recipes']! as List).single as Map<String, Object?>;
    recipe.remove('folder_id');
    final part = (recipe['ingredients']! as List).first as Map<String, Object?>;
    part['food_source'] = 'own';
    part['food_key'] = _barcode.padLeft(32, '0');
    file
      ..['version'] = 1
      ..remove('products')
      ..remove('folders')
      ..remove('unit_weights');
    expect((await old.read(bytesOf(file))).added, counts(0, 0));
    // And the other way round.
    final phone = await Phone.open();
    expect((await phone.read(bytesOf(file))).added, counts(1, 0));
    expect((await phone.read(await old.save())).added, counts(0, 0, 0, 1, 1));
  });

  test('a package that is only in a recipe any more goes as before', () async {
    final old = await Phone.open();
    final (:folder, biscuits: _, trifle: _) = await trifle(old);
    await old.store.write((change) async {
      final id = (await change.select('SELECT id FROM product')).single['id'];
      await change.delete(SyncedTable.product, id! as String);
    });
    await FolderStore(old.store).delete(folder);
    final file = json(await old.save());
    expect(file['version'], 1);
    final part =
        (((file['recipes']! as List).single as Map)['ingredients'] as List)
                .first
            as Map;
    expect(
      (part['food_source'], part['food_key']),
      ('own', _barcode.padLeft(32, '0')),
    );
  });

  test('every field that is wrong is refused', () async {
    final old = await Phone.open();
    final (:biscuits, folder: _, trifle: _) = await trifle(old);
    await UnitWeightStore(old.store).set(biscuits, {KitchenUnit.piece: 12});
    await old.foods.add(
      'My biscuits',
      example.onion,
      copyOf: biscuits,
      barcode: _barcode,
    );
    final good = await old.save();
    Map<String, Object?> first(Map<String, Object?> file, String list) =>
        (file[list]! as List).first as Map<String, Object?>;
    Map<String, Object?> part(Map<String, Object?> file) =>
        first(first(file, 'recipes'), 'ingredients');
    const texts = <Object?>[1, true, null, <Object?>[], <String, Object?>{}];
    final names = <Object?>[
      ...texts, '', '  ', '\u200b', 'a\nb', 'a\u0000b', '\ud83d', //
      'x' * 5000,
    ];
    final wrong =
        <
          (
            Map<String, Object?> Function(Map<String, Object?>),
            String,
            List<Object?>,
          )
        >[
          for (final list in ['folders', 'products', 'unit_weights'])
            (
              (it) => it,
              list,
              [
                null, 1, 'x', <String, Object?>{}, [null], [1], ['x'], //
                [<String, Object?>{}],
              ],
            ),
          // Nothing that is there may be missing.
          ((it) => it, 'products', [<Object?>[]]),
          ((it) => it, 'folders', [<Object?>[]]),
          ((it) => first(it, 'folders'), 'id', [...texts, '', 'abc', 'A' * 32]),
          ((it) => first(it, 'folders'), 'name', names),
          ((it) => first(it, 'folders'), 'deleted_at', [1, null]),
          (
            (it) => first(it, 'recipes'),
            'folder_id',
            [1, true, <Object?>[], '', 'abc', 'a' * 32],
          ),
          ((it) => first(it, 'recipes'), 'folder_set_at', [1]),
          (
            (it) => first(it, 'products'),
            'barcode',
            [
              ...texts,
              '',
              'abc',
              _other,
              '290000000001',
              '1' * 15,
              '1' * 60, //
              '٢٩٠٠٠٠٠٠٠٠٠١٨', '$_barcode\n', ' $_barcode',
            ],
          ),
          ((it) => first(it, 'products'), 'name', names),
          (
            (it) => first(it, 'products'),
            'source',
            [...texts, '', 'basic', 'example', 'Open Food Facts'],
          ),
          (
            (it) => first(it, 'products'),
            'licence',
            [...texts, '', 'CC0-1.0', 'odbl-1.0'],
          ),
          (
            (it) => first(it, 'products'),
            'fetched_at',
            ['1', true, null, -1, 1.5, 1e300, 9007199254740993],
          ),
          (
            (it) => first(it, 'products'),
            'nutrients',
            [
              null, 'x', 1, <Object?>[], {'ENERCC': -1}, {'ENERCC': 901}, //
              {'FAT': 100.5}, {'NACL': '5'}, {'PROT625': 1e300}, {'a b': 1},
              {
                'FAT': {'at_least': 101},
              },
            ],
          ),
          ((it) => first(it, 'products'), 'id', ['product:$_barcode']),
          (
            part,
            'food_key',
            ['', _barcode, 'product:$_other', 'product:', null],
          ),
          (part, 'food_source', ['own', 'basic', 'open_food_facts', null]),
          (
            (it) => first(it, 'unit_weights'),
            'food_key',
            [_barcode, 'product:$_other'],
          ),
          (
            (it) => first(it, 'foods'),
            'copied_from_key',
            ['product:$_other', 1],
          ),
        ];
    final phone = await Phone.open();
    final before = await phone.everything();
    for (final (where, field, those) in wrong) {
      for (final value in those) {
        final file = json(good);
        where(file)[field] = value;
        await expectLater(
          () async => phone.read(bytesOf(file)),
          throwsFile(FileProblem.damaged),
          reason: '$field: $value',
        );
      }
    }
    for (final list in ['folders', 'products', 'unit_weights']) {
      final twice = json(good);
      (twice[list]! as List).add(first(twice, list));
      final without = json(good)..remove(list);
      for (final file in [twice, without]) {
        expect(
          () => decodeDataFile(bytesOf(file)),
          throwsFile(FileProblem.damaged),
          reason: list,
        );
      }
    }
    // An earlier version has none of it.
    for (final version in [1, 2]) {
      expect(
        () => decodeDataFile(bytesOf(json(good)..['version'] = version)),
        throwsFile(FileProblem.damaged),
      );
    }
    expect(await phone.everything(), before);
    expect((await phone.read(good)).added, counts(1, 1, 1, 1, 1));
  });

  test('more folders or packages than a phone can take', () {
    final day = DateTime.utc(2026);
    for (final file in [
      DataFile(
        savedOn: day,
        foods: const [],
        recipes: const [],
        folders: [
          for (var i = 0; i <= mostRows; i++)
            FileFolder(id: newId(), name: 'x'),
        ],
      ),
      DataFile(
        savedOn: day,
        foods: const [],
        recipes: const [],
        products: [
          for (var i = 0; i <= mostRows; i++)
            FileProduct(
              barcode: '${2900000000000 + i}',
              name: 'x',
              source: ProductStore.openFoodFacts,
              fetchedAt: 0,
              nutrients: '{}',
            ),
        ],
      ),
    ]) {
      expect(() => encodeDataFile(file), throwsFile(FileProblem.tooLarge));
    }
  });
}
