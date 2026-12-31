// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:macromamba/data/app_database.dart';

/// All rows that a file from somebody could change, also what is in the bin.
Future<List<String>> stored(AppDatabase store) async => [
  for (final table in [
    'food',
    'recipe',
    'recipe_ingredient',
    'folder',
    'product',
    'unit_weight',
    'pot',
    'pot_change',
    'day_entry',
    'device',
    'own_device',
  ])
    for (final row in await store.select('SELECT * FROM $table ORDER BY 1'))
      '$table $row',
];

/// [bytes] with something else in it.
Uint8List changed(
  Uint8List bytes,
  void Function(Map<String, dynamic> file) change,
) {
  final file = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  change(file);
  return utf8.encode(jsonEncode(file));
}

/// Fifty and more ways in which a file with one recipe, one own food, one
/// package and one folder can be wrong, by what is wrong.
Map<String, Uint8List> damaged(Uint8List bytes) {
  final text = utf8.decode(bytes);
  Uint8List with_(void Function(Map<String, dynamic> file) change) =>
      changed(bytes, change);
  Map<String, dynamic> recipe(Map<String, dynamic> it) =>
      (it['recipes'] as List).first as Map<String, dynamic>;
  Map<String, dynamic> part(Map<String, dynamic> it) =>
      (recipe(it)['ingredients'] as List).first as Map<String, dynamic>;
  Map<String, dynamic> food(Map<String, dynamic> it) =>
      (it['foods'] as List).first as Map<String, dynamic>;
  Map<String, dynamic> package(Map<String, dynamic> it) =>
      (it['products'] as List).first as Map<String, dynamic>;
  Map<String, dynamic> folder(Map<String, dynamic> it) =>
      (it['folders'] as List).first as Map<String, dynamic>;
  return {
    'empty': Uint8List(0),
    'cut off after one byte': bytes.sublist(0, 1),
    for (final it in [10, 25, 50, 75, 99])
      'cut off after $it %': bytes.sublist(0, bytes.length * it ~/ 100),
    'the last bracket missing': bytes.sublist(0, bytes.length - 1),
    'something behind it': utf8.encode('$text{}'),
    'zeros': Uint8List(5000),
    'a picture': Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10]),
    'a packed file': Uint8List.fromList([0x50, 0x4b, 3, 4, ...bytes]),
    'plain text': utf8.encode('Hi, here is the chili from yesterday.'),
    'a web page': utf8.encode('<html><body>$text</body></html>'),
    'another encoding': Uint8List.fromList([
      0xff,
      0xfe,
      for (final it in text.codeUnits) ...[it & 0xff, it >> 8],
    ]),
    'no real UTF-8': Uint8List.fromList([...bytes.take(200), 0xff, 0xc0]),
    'only a number': utf8.encode('7'),
    'only null': utf8.encode('null'),
    'a list': utf8.encode('[$text]'),
    'a list a million deep': utf8.encode('[' * 1000000 + ']' * 1000000),
    'objects a million deep': utf8.encode('{"a":' * 1000000),
    'depth inside a field': with_(
      (it) => part(it)['nutrients'] = jsonDecode('[' * 40 + ']' * 40),
    ),
    'millions of empty lists': utf8.encode('[${'[],' * 5000000}[]]'),
    'JSON of another program': utf8.encode('{"name": "chili", "steps": []}'),
    'no format': with_((it) => it.remove('format')),
    'another format': with_((it) => it['format'] = 'other-data'),
    'no version': with_((it) => it.remove('version')),
    'version as text': with_((it) => it['version'] = '3'),
    'version 0': with_((it) => it['version'] = 0),
    'a day that is none': with_((it) => it['saved_on'] = '2026-02-30'),
    'no recipes': with_((it) => it.remove('recipes')),
    'recipes as an object': with_((it) => it['recipes'] = {'a': 1}),
    'a recipe that is null': with_((it) => it['recipes'] = [null]),
    'a diary in it': with_(
      (it) => it['diary'] = [
        {'day': '2026-12-30', 'calories': 1800},
      ],
    ),
    'body weight in it': with_((it) => it['body_weight'] = 80),
    'a field nobody knows': with_((it) => recipe(it)['link'] = 'x'),
    'an address in the place of an id': with_(
      (it) => recipe(it)['id'] = '../../databases/macromamba.db',
    ),
    'the same recipe id twice': with_(
      (it) => (it['recipes'] as List).add(recipe(it)),
    ),
    'no name': with_((it) => recipe(it)['name'] = ''),
    'a name nobody can see': with_(
      (it) => recipe(it)['name'] = '\u200b\u202e\u2060',
    ),
    'a name as a number': with_((it) => recipe(it)['name'] = 5),
    'a name with lines': with_((it) => recipe(it)['name'] = 'a\nb'),
    'an endless name': with_((it) => recipe(it)['name'] = 'a' * 100000),
    'no portions': with_((it) => recipe(it)['portions'] = 0),
    'a million portions': with_((it) => recipe(it)['portions'] = 1000000),
    'fewer than no grams': with_((it) => part(it)['grams'] = -1),
    'a huge number': with_((it) => part(it)['grams'] = 1e300),
    'more than a number can be': utf8.encode(
      text.replaceFirst(RegExp('"grams":[0-9.]+'), '"grams":1e999'),
    ),
    'grams as text': with_((it) => part(it)['grams'] = '500'),
    'a unit nobody knows': with_((it) => part(it)['unit'] = 'bucket'),
    'a food source nobody knows': with_(
      (it) => part(it)['food_source'] = 'file',
    ),
    'values as a list': with_((it) => part(it)['nutrients'] = [1, 2]),
    'a value that is true': with_(
      (it) => part(it)['nutrients'] = {'ENERCC': true},
    ),
    'a food without an id': with_((it) => food(it).remove('id')),
    'a barcode with letters': with_((it) => food(it)['barcode'] = 'abc'),
    'a package of nobody': with_((it) => package(it)['source'] = 'me'),
    'a package without its licence': with_(
      (it) => package(it).remove('licence'),
    ),
    'a package with 5000 kcal': with_(
      (it) => package(it)['nutrients'] = {'ENERCC': 5000},
    ),
    'a folder nobody has': with_((it) => recipe(it)['folder_id'] = 'f' * 32),
    'a folder without a name': with_((it) => folder(it)['name'] = ' '),
    'a million rows': utf8.encode(
      text.replaceFirst(
        '"recipes":[',
        '"recipes":[${List.filled(1000000, '{}').join(',')},',
      ),
    ),
  };
}
