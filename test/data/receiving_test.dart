// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/bin_store.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' show Phone, basic, of;
import 'stored_rows.dart';

Nutrients _of(double calories) =>
    Nutrients({Nutrient.calories: Amount.known(calories)});

void main() {
  final today = DateTime(2026, 12, 31);

  Future<Uint8List> send(Phone phone, Picked picked) async =>
      encodeDataFile(await phone.data.readPicked(picked, today: today));

  /// A folder with three recipes, two own foods and a package.
  Future<(Phone, Uint8List)> sender() async {
    final phone = await Phone.open();
    final powder = await phone.foods.add('Protein powder', _of(380));
    await UnitWeightStore(phone.store)
        .set(powder, {KitchenUnit.tablespoon: 10});
    final skyr = await phone.foods.add('Vanilla skyr', _of(72));
    final bar = await ProductStore(phone.store)
        .keep('2900000000018', 'Oat bar', _of(400));
    final ids = [
      await phone.cook('Chicken with rice', [basic('Rice', example.rice, 100)]),
      await phone.cook('Chili con carne', [basic('Beans', example.beans, 255)]),
      await phone.cook('Overnight oats', [
        of(powder, 'Protein powder', 30),
        of(skyr, 'Vanilla skyr', 150),
        of(bar, 'Oat bar', 40),
      ]),
    ];
    await FolderStore(phone.store).make('Meal prep', recipes: ids);
    final folder = (await FolderStore(phone.store).readAll()).single;
    return (phone, await send(phone, PickedFolder(folder.id)));
  }

  /// Names of all recipes, foods, packages and folders.
  Future<List<String>> names(Phone phone) async {
    final all = await phone.data.readAll(today: today);
    final folders = {for (final it in all.folders) it.id: it.name};
    return [
      for (final it in all.recipes) '${folders[it.folderId]}/${it.name}',
      for (final it in all.foods) 'food ${it.name}',
      for (final it in all.products) 'package ${it.name}',
      for (final it in all.folders) 'folder ${it.name}',
      for (final it in all.weights) 'weight ${it.unit.name}',
    ]..sort();
  }

  test('looking changes nothing, and what it says is what is saved', () async {
    final (_, bytes) = await sender();
    final phone = await Phone.open();
    await phone.cook('Chicken with rice', [basic('Rice', example.rice, 100)]);
    await phone.cook('Chili con carne', [basic('Beans', example.beans, 90)]);
    await phone.foods.add('Protein powder', _of(400));
    final before = await stored(phone.store);

    final shown = await phone.data.look(decodeDataFile(bytes));
    expect(await stored(phone.store), before);
    expect(shown.isBackup, isFalse);
    String told(String name) {
      final id = shown.whole.recipes.singleWhere((it) => it.name == name).id;
      final place = shown.placeOf(id);
      return '${place.name} ${place.isNew}';
    }

    expect(told('Chicken with rice'), 'Chicken with rice false');
    expect(told('Chili con carne'), 'Chili con carne (2) true');
    expect(told('Overnight oats'), 'Overnight oats true');
    expect(
      {for (final it in shown.fate.foods.values) '${it.name} ${it.isNew}'},
      {'Protein powder (2) true', 'Vanilla skyr true'},
    );
    expect(shown.fate.folders.values.single.isNew, isTrue);

    final kept = await phone.data.keep(shown);
    expect(kept.isKept, isTrue);
    for (final (said, done) in [
      (shown.fate.recipes, kept.fate.recipes),
      (shown.fate.foods, kept.fate.foods),
      (shown.fate.folders, kept.fate.folders),
    ]) {
      expect(
        {
          for (final it in done.entries)
            it.key: (it.value.name, it.value.isNew),
        },
        {
          for (final it in said.entries)
            it.key: (it.value.name, it.value.isNew),
        },
      );
    }
    expect(kept.fate.products, shown.fate.products);
    expect(kept.fate.weights, shown.fate.weights);
    final after = await stored(phone.store);
    expect(
      after.where((it) => !it.contains('device')),
      containsAll(before.where((it) => !it.contains('device'))),
      reason: 'every row of before is as it was',
    );
    expect(await names(phone), [
      'Meal prep/Chili con carne (2)',
      'Meal prep/Overnight oats',
      'folder Meal prep',
      'food Protein powder',
      'food Protein powder (2)',
      'food Vanilla skyr',
      'null/Chicken with rice',
      'null/Chili con carne',
      'package Oat bar',
      'weight tablespoon',
    ]);
    // The recipe has the food under the name that the page has said.
    expect(
      (await phone.menu()).last,
      'Overnight oats: 4/null/null, '
      'Protein powder (2) 30.0 -> Protein powder (2), '
      'Vanilla skyr 150.0 -> Vanilla skyr, Oat bar 40.0',
    );
  });

  test('the same file again has nothing new, and adds nothing', () async {
    final (_, bytes) = await sender();
    final phone = await Phone.open();
    await phone.cook('Chili con carne', [basic('Beans', example.beans, 90)]);
    final file = decodeDataFile(bytes);
    await phone.data.keep(await phone.data.look(file));
    final before = await stored(phone.store);
    final shown = await phone.data.look(file);
    expect(shown.hasNew, isFalse);
    expect(shown.known, hasLength(3));
    expect(
      {for (final it in shown.known.values) it.name},
      {'Chicken with rice', 'Chili con carne (2)', 'Overnight oats'},
    );
    await phone.data.keep(shown);
    expect(await stored(phone.store), before);
  });

  test('all recipes here already: no folder and no food comes of it', () async {
    final (_, bytes) = await sender();
    final phone = await Phone.open();
    final file = decodeDataFile(bytes);
    await phone.data.keep(await phone.data.look(file, into: (folder: null)));
    expect(await names(phone), isNot(contains('folder Meal prep')));
    // The user has renamed a food since: the recipe is still the same one.
    final shown = await phone.data.look(file);
    expect(shown.hasNew, isFalse);
    expect(shown.toAdd.folders, isEmpty);
    expect(shown.toAdd.foods, isEmpty);
    expect(shown.toAdd.products, isEmpty);
  });

  test('a recipe from the bin comes anew, and the one there stays', () async {
    final (_, bytes) = await sender();
    final phone = await Phone.open();
    final file = decodeDataFile(bytes);
    await phone.data.keep(await phone.data.look(file));
    final id = (await phone.recipes.readAll())
        .singleWhere((it) => it.name == 'Chili con carne')
        .id;
    await phone.recipes.delete(id);
    final shown = await phone.data.look(file);
    final place = shown.placeOf(id);
    expect((place.name, place.isNew), ('Chili con carne', true));
    expect((await phone.data.keep(shown)).isKept, isTrue);
    expect([for (final it in await phone.recipes.readAll()) it.name]..sort(), [
      'Chicken with rice',
      'Chili con carne',
      'Overnight oats',
    ]);
    expect(
      [for (final it in await BinStore(phone.store).readAll()) it.name],
      ['Chili con carne'],
    );
  });

  test('another folder, a new one, or none', () async {
    final (_, bytes) = await sender();
    final file = decodeDataFile(bytes);
    for (final (into, folder, isNew) in [
      (null, 'Meal prep', true),
      ((folder: null), null, null),
      ((folder: const FileFolder(id: 'x', name: 'Gym')), 'Gym', false),
      ((folder: FileFolder(id: newId(), name: 'From Kim')), 'From Kim', true),
    ]) {
      final phone = await Phone.open();
      final folders = FolderStore(phone.store);
      await folders.make('Gym', recipes: const []);
      final shown = await phone.data.look(
        file,
        into: into?.folder?.name == 'Gym'
            ? (
                folder: FileFolder(
                  id: (await folders.readAll()).single.id,
                  name: 'Gym',
                ),
              )
            : into,
      );
      final place = shown.fate.folders.values.firstOrNull;
      expect((place?.name, place?.isNew), (folder, isNew));
      await phone.data.keep(shown);
      expect(
        (await names(phone)).where((it) => it.contains('/')),
        everyElement(startsWith('$folder/')),
      );
    }
  });

  test(
    'something has changed since: nothing is saved, and it is said',
    () async {
      final (_, bytes) = await sender();
      final phone = await Phone.open();
      final shown = await phone.data.look(decodeDataFile(bytes));
      await phone.cook('Overnight oats', [basic('Beans', example.beans, 1)]);
      final before = await stored(phone.store);
      final now = await phone.data.keep(shown);
      expect(now.isKept, isFalse);
      expect(await stored(phone.store), before);
      expect({
        for (final it in now.fate.recipes.values) it.name,
      }, contains('Overnight oats (2)'));
      expect((await phone.data.keep(now)).isKept, isTrue);
    },
  );

  test('a file twice in itself is one recipe', () async {
    final sender = await Phone.open();
    final onion = [basic('Onion', example.onion, 100)];
    await sender.cook('Soup', onion);
    await sender.cook('Soup', onion);
    final file = await sender.data.readPicked(
      PickedRecipes({for (final it in await sender.recipes.readAll()) it.id}),
      today: today,
    );
    expect(file.recipes, hasLength(2));
    final phone = await Phone.open();
    await phone.cook('Soup', onion);
    final shown = await phone.data.look(file);
    expect(shown.hasNew, isFalse);
  });

  test('a scanned package of the phone stays, also a deleted one', () async {
    final (_, bytes) = await sender();
    final phone = await Phone.open();
    await ProductStore(phone.store).keep('2900000000018', 'My bar', _of(410));
    final shown = await phone.data.look(decodeDataFile(bytes));
    expect(shown.fate.products.values, [Fate.kept]);
    await phone.data.keep(shown);
    final product = (await phone.store.select('SELECT * FROM product')).single;
    expect(product['name'], 'My bar');
  });

  test('a file to take along is told from a sent one', () async {
    final (phone, bytes) = await sender();
    expect(isMadeToTakeAlong(decodeDataFile(bytes)), isFalse);
    expect(isMadeToTakeAlong(decodeDataFile(await phone.save())), isFalse);
    // One thing more than anybody sends.
    await OwnFoodStore(phone.store).add('Unused', _of(1));
    final whole = decodeDataFile(await phone.save());
    expect(isMadeToTakeAlong(whole), isTrue);
    final other = await Phone.open();
    final shown = await other.data.look(whole);
    expect(shown.toAdd, same(whole), reason: 'all of it');
    expect((await other.data.keep(shown)).isKept, isTrue);
    expect(await names(other), await names(phone));
    expect((await other.data.look(whole)).hasNew, isFalse);
  });

  test('more than fifty damaged files are refused', () async {
    final (_, bytes) = await sender();
    final all = damaged(bytes);
    expect(all.length, greaterThanOrEqualTo(50));
    for (final MapEntry(key: name, value: it) in all.entries) {
      expect(
        () => decodeDataFile(it),
        throwsA(
          isA<DataFileException>().having(
            (it) => it.problem,
            'problem',
            FileProblem.damaged,
          ),
        ),
        reason: name,
      );
    }
    expect(
      () => decodeDataFile(changed(bytes, (it) => it['version'] = 99)),
      throwsA(
        isA<DataFileException>().having(
          (it) => it.problem,
          'problem',
          FileProblem.newerApp,
        ),
      ),
    );
  });

  test('names lose what turns or hides text, and nothing else', () {
    final file = DataFile(
      savedOn: DateTime.utc(2026, 12, 31),
      foods: [
        for (final (i, it) in [
          ('gro\u202egpj.evil\u202c', 'grogpj.evil'),
          ('\u2067Chili\u2069', 'Chili'),
          ('Chi\u200bli\ufeff', 'Chili'),
          ('Ta\tb', 'Ta b'),
          ('👩‍🍳 Żurek ❤️', '👩‍🍳 Żurek ❤️'),
          (
            '🏴\u{e0067}\u{e0062}\u{e0065}\u{e006e}\u{e0067}\u{e007f} pie',
            '🏴\u{e0067}\u{e0062}\u{e0065}\u{e006e}\u{e0067}\u{e007f} pie',
          ),
          ('Hi\u{e0068}\u{e0069}', 'Hi'),
          ('می\u200cخواهم', 'می\u200cخواهم'),
        ].indexed)
          FileFood(
            id: '$i'.padLeft(32, '0'),
            name: it.$1,
            nutrients: '{}',
            barcode: null,
          ),
      ],
      recipes: const [],
    );
    final expected = [
      'grogpj.evil',
      'Chili',
      'Chili',
      'Ta b',
      '👩‍🍳 Żurek ❤️',
      '🏴\u{e0067}\u{e0062}\u{e0065}\u{e006e}\u{e0067}\u{e007f} pie',
      'Hi',
      'می\u200cخواهم',
    ];
    final read = decodeDataFile(encodeDataFile(file));
    expect([for (final it in read.foods) it.name], expected);
    expect([for (final it in file.foods) nameForFile(it.name)], expected);
  });

  Map<String, Object?> part(String source, String key, String name) => {
    'food_source': source,
    'food_key': key,
    'food_name': name,
    'unit': 'g',
    'grams': 100,
    'nutrients': {'ENERCC': 1},
  };
  Map<String, Object?> recipe(int i, String name, List<Object> parts) => {
    'id': _idOf(i),
    'name': name,
    'portions': 1,
    'ingredients': parts,
  };
  DataFile file({
    List<Object> foods = const [],
    List<Object> recipes = const [],
  }) => decodeDataFile(
    utf8.encode(
      jsonEncode({
        'format': 'macromamba-data',
        'version': 1,
        'saved_on': '2026-12-31',
        'foods': foods,
        'recipes': recipes,
      }),
    ),
  );

  test('thousands of copies of a recipe that is here, in no time', () async {
    final phone = await Phone.open();
    final onion = part('basic', 'X1', 'Onion');
    await phone.data.add(
      file(
        recipes: [
          recipe(1, 'Soup', [onion]),
        ],
      ),
    );
    final copies = file(
      recipes: [
        for (var i = 0; i < 5000; i++) recipe(1000 + i, 'Soup', [onion]),
        recipe(2, 'Stew', [onion]),
      ],
    );
    final watch = Stopwatch()..start();
    final shown = await phone.data.look(copies);
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    expect(shown.known, hasLength(5000));
    expect(shown.toAdd.recipes.single.name, 'Stew');
    expect((await phone.data.keep(shown)).isKept, isTrue);
    expect((await phone.data.look(copies)).hasNew, isFalse);
  });

  test('names with a thousand numbers, in no time', () async {
    final phone = await Phone.open();
    final numbered = file(
      recipes: [
        recipe(1, 'Soup', [
          for (var i = 0; i < 900; i++)
            part('own', _idOf(9999), '$i${' (2)' * 990}${i.isEven ? '' : 'x'}'),
        ]),
      ],
    );
    final watch = Stopwatch()..start();
    final shown = await phone.data.look(numbered);
    expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    await phone.data.keep(shown);
    expect((await phone.data.look(numbered)).hasNew, isFalse);
  });

  test('a barcode stays with the own food in the bin', () async {
    final phone = await Phone.open();
    const barcode = '2900000000025';
    Future<Object?> barcodeOf(String name) async => (await phone.store.select(
      'SELECT barcode FROM food WHERE name = ? AND deleted_at IS NULL',
      [name],
    )).single['barcode'];
    final mine = await phone.foods.add(
      'My jam',
      _calories(250),
      barcode: barcode,
    );
    await phone.foods.delete(mine);
    final jam = file(
      foods: [
        {
          'id': _idOf(8),
          'name': 'Jam',
          'barcode': barcode,
          'nutrients': {'ENERCC': 1},
        },
      ],
      recipes: [
        recipe(1, 'Toast', [part('own', _idOf(8), 'Jam')]),
      ],
    );
    final shown = await phone.data.look(jam);
    expect(shown.fate.barcodes, isEmpty);
    await phone.data.keep(shown);
    expect(await barcodeOf('Jam'), isNull);
    expect((await phone.data.look(jam)).hasNew, isFalse);
    await phone.foods.bringBack(mine.id);
    expect(await barcodeOf('My jam'), barcode);

    // One's own file brings back the very same food with it.
    final other = await Phone.open();
    final food = await other.foods.add('Jam', _calories(1), barcode: barcode);
    final own = await other.data.readAll(today: DateTime(2026, 12, 31));
    await other.foods.delete(food);
    await other.data.add(own);
    expect(
      (await other.store.select(
        'SELECT barcode FROM food WHERE deleted_at IS NULL',
      )).single['barcode'],
      barcode,
    );
  });

  test('the page says for which package a food stands', () async {
    final phone = await Phone.open();
    const barcode = '2900000000025';
    final jam = file(
      foods: [
        {
          'id': _idOf(8),
          'name': 'Jam',
          'barcode': barcode,
          'nutrients': {'ENERCC': 1},
        },
      ],
      recipes: [
        recipe(1, 'Toast', [part('own', _idOf(8), 'Jam')]),
      ],
    );
    final shown = await phone.data.look(jam);
    expect(shown.fate.barcodes, {_idOf(8): barcode});
    // Meanwhile the user has something for it.
    await phone.foods.add('My jam', _calories(250), barcode: barcode);
    final now = await phone.data.keep(shown);
    expect(now.isKept, isFalse);
    expect(now.fate.barcodes, isEmpty);
  });
}

String _idOf(int i) => i.toRadixString(16).padLeft(32, '0');

Nutrients _calories(double value) =>
    Nutrients({Nutrient.calories: Amount.known(value)});
