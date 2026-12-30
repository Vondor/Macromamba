// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import '../domain/kitchen_unit.dart';
import '../domain/recipe_names.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'stored_values.dart';

/// The recipes and own foods in a file that the user moves from one app to
/// another (docs/DATA_FORMAT.md, "The file to take along"). Nothing in here
/// touches the store.
final class DataFile {
  const DataFile({
    required this.savedOn,
    required this.foods,
    required this.recipes,
    this.weights = const [],
  });

  /// The user's own calendar day, in UTC so that it stays that day.
  final DateTime savedOn;
  final List<FileFood> foods;
  final List<FileRecipe> recipes;

  /// The user's own weights of pieces and spoons.
  final List<FileWeight> weights;
}

/// An own food. The names of all fields are those of the columns.
final class FileFood {
  const FileFood({
    required this.id,
    required this.name,
    required this.nutrients,
    this.barcode,
    this.copiedFromSource,
    this.copiedFromKey,
  });

  final String id;
  final String name;

  /// As [encodeNutrients] writes it.
  final String nutrients;
  final String? barcode;
  final String? copiedFromSource;
  final String? copiedFromKey;
}

/// What one [unit] of a food weighs.
final class FileWeight {
  const FileWeight({
    required this.unit,
    required this.source,
    required this.key,
    required this.grams,
  });

  final KitchenUnit unit;
  final String source;

  /// Of an own food that is in the file too.
  final String key;
  final double grams;
}

final class FileRecipe {
  const FileRecipe({
    required this.id,
    required this.name,
    required this.portions,
    this.mealsPerDay,
    this.finishedGrams,
    this.originId,
    required this.ingredients,
  });

  final String id;
  final String name;
  final double portions;
  final int? mealsPerDay;
  final double? finishedGrams;
  final String? originId;

  /// In their order.
  final List<FileIngredient> ingredients;
}

final class FileIngredient {
  const FileIngredient({
    required this.source,
    required this.key,
    required this.name,
    required this.nutrients,
    required this.grams,
    this.amount,
    this.unit,
  });

  final String source;
  final String key;
  final String name;

  /// As [encodeNutrients] writes it.
  final String nutrients;
  final double grams;

  /// Null for "some".
  final double? amount;

  /// Null for grams.
  final KitchenUnit? unit;
}

enum FileProblem {
  /// Not a file of this app, or not all of it.
  damaged,

  /// Written in a form that only a later version knows.
  newerApp,

  /// More than [mostBytes] or [mostRows]. Only when writing; one that is read
  /// is [damaged].
  tooLarge,
}

class DataFileException implements Exception {
  const DataFileException(this.problem);

  final FileProblem problem;

  /// Without anything out of the file.
  @override
  String toString() => 'DataFileException: ${problem.name}';
}

/// More than 1,000 recipes of 20 foods. No larger file is read into memory.
const mostBytes = 32 * 1024 * 1024;

/// So many recipes and so many foods at most: adding more would block the app
/// for minutes.
const mostRows = 10000;

const _format = 'macromamba-data';

/// The first form knew grams only. A file that has nothing else is still
/// written in it, so that an older app can read it.
const _onlyGrams = 1;
const _version = 2;

/// Throws a [DataFileException] if [decodeDataFile] would refuse the result:
/// nobody shall find that out on the new phone.
Uint8List encodeDataFile(DataFile file) {
  final day = file.savedOn;
  final Uint8List bytes;
  if (file.foods.length > mostRows || file.recipes.length > mostRows) {
    throw const DataFileException(FileProblem.tooLarge);
  }
  final version =
      file.weights.isEmpty &&
          file.recipes.every(
            (it) => it.ingredients.every((it) => it.unit == null),
          )
      ? _onlyGrams
      : _version;
  try {
    bytes = Uint8List.fromList(
      JsonUtf8Encoder().convert({
        'format': _format,
        'version': version,
        'saved_on': _written(day),
        'foods': [
          for (final it in file.foods)
            {
              'id': it.id,
              'name': it.name,
              'barcode': ?it.barcode,
              'copied_from_source': ?it.copiedFromSource,
              'copied_from_key': ?it.copiedFromKey,
              'nutrients': jsonDecode(it.nutrients),
            },
        ],
        if (version > _onlyGrams)
          'unit_weights': [
            for (final it in file.weights)
              {
                'unit': it.unit.name,
                'food_source': it.source,
                'food_key': it.key,
                'grams': it.grams,
              },
          ],
        'recipes': [
          for (final it in file.recipes)
            {
              'id': it.id,
              'name': it.name,
              'origin_id': ?it.originId,
              'portions': it.portions,
              'meals_per_day': ?it.mealsPerDay,
              'finished_weight_g': ?it.finishedGrams,
              'ingredients': [
                for (final it in it.ingredients)
                  {
                    'food_source': it.source,
                    'food_key': it.key,
                    'food_name': it.name,
                    'amount': ?it.amount,
                    'unit': it.unit?.name ?? 'g',
                    'grams': it.grams,
                    'nutrients': jsonDecode(it.nutrients),
                  },
              ],
            },
        ],
      }),
    );
  } on FormatException {
    throw const DataFileException(FileProblem.damaged);
  }
  if (bytes.length > mostBytes) {
    throw const DataFileException(FileProblem.tooLarge);
  }
  decodeDataFile(bytes);
  return bytes;
}

/// Reads a file from anywhere. It is either right from the first to the last
/// field or refused as a whole, with a [DataFileException].
DataFile decodeDataFile(Uint8List bytes) {
  if (bytes.length > mostBytes) {
    throw const DataFileException(FileProblem.damaged);
  }
  try {
    final file = jsonDecode(utf8.decode(bytes));
    if (file is! Map<String, Object?> || file['format'] != _format) _refuse();
    // Before anything else is looked at: a later version may have changed it.
    final version = file['version'];
    if (version is! int || version < _onlyGrams) _refuse();
    if (version > _version) {
      throw const DataFileException(FileProblem.newerApp);
    }
    final hasUnits = version > _onlyGrams;
    _only(file, {
      'format', 'version', 'saved_on', 'foods', 'recipes', //
      if (hasUnits) 'unit_weights',
    });
    final foods = _list(file['foods'], _food, (it) => it.id);
    final ids = {for (final it in foods) it.id};
    return DataFile(
      savedOn: _day(file['saved_on']),
      foods: foods,
      recipes: _list(
        file['recipes'],
        (json) => _recipe(json, hasUnits: hasUnits),
        (it) => it.id,
      ),
      weights: !hasUnits
          ? const []
          : _list(
              file['unit_weights'],
              (json) => _weight(json, ownFoods: ids),
              (it) => '${it.unit.name}:${it.source}:${it.key}',
              // A few for each food.
              most: mostRows * KitchenUnit.counted.length,
            ),
    );
  } on FormatException {
    throw const DataFileException(FileProblem.damaged);
  }
}

Never _refuse() => throw const FormatException('not as described');

/// A field that this version does not know could change what the others mean,
/// so a new one needs a new version of the format.
void _only(Map<String, Object?> fields, Set<String> known) {
  if (!known.containsAll(fields.keys)) _refuse();
}

Map<String, Object?> _fields(Object? json, Set<String> known) {
  if (json is! Map<String, Object?>) _refuse();
  _only(json, known);
  return json;
}

List<T> _list<T>(
  Object? json,
  T Function(Object? json) read,
  String Function(T it) idOf, {
  int most = mostRows,
}) {
  if (json is! List || json.length > most) _refuse();
  final all = [for (final it in json) read(it)];
  if ({for (final it in all) idOf(it)}.length != all.length) _refuse();
  return all;
}

FileFood _food(Object? json) {
  final it = _fields(json, const {
    'id', 'name', 'barcode', 'copied_from_source', 'copied_from_key', //
    'nutrients',
  });
  final source = it['copied_from_source'];
  final key = it['copied_from_key'];
  if ((source == null) != (key == null)) _refuse();
  if (source != null) _checkFood(source, key);
  final barcode = it['barcode'];
  if (barcode != null && (barcode is! String || !_barcode.hasMatch(barcode))) {
    _refuse();
  }
  return FileFood(
    id: _id(it['id']),
    name: _name(it['name']),
    barcode: barcode == null ? null : storedBarcode(barcode as String),
    copiedFromSource: source as String?,
    copiedFromKey: key as String?,
    nutrients: _nutrients(it['nutrients']),
  );
}

FileWeight _weight(Object? json, {required Set<String> ownFoods}) {
  final it = _fields(json, const {'unit', 'food_source', 'food_key', 'grams'});
  _checkFood(it['food_source'], it['food_key']);
  final unit = _unit(it['unit']);
  final grams = _number(it['grams']);
  if (unit == null ||
      unit == KitchenUnit.some ||
      !(grams > 0 && grams <= mostUnitGrams) ||
      (it['food_source'] == 'own' && !ownFoods.contains(it['food_key']))) {
    _refuse();
  }
  return FileWeight(
    unit: unit,
    source: it['food_source']! as String,
    key: it['food_key']! as String,
    grams: grams,
  );
}

/// Null for grams.
KitchenUnit? _unit(Object? json) => switch (json) {
  'g' => null,
  final String word => KitchenUnit.named(word) ?? _refuse(),
  _ => _refuse(),
};

FileRecipe _recipe(Object? json, {required bool hasUnits}) {
  final it = _fields(json, const {
    'id', 'name', 'origin_id', 'portions', 'meals_per_day', //
    'finished_weight_g', 'ingredients',
  });
  final portions = _number(it['portions']);
  final meals = it['meals_per_day'];
  if (meals != null && (meals is! int || meals < 1 || meals > _mostPortions)) {
    _refuse();
  }
  final finished = _numberOrNull(it['finished_weight_g']);
  if (portions <= 0 || portions > _mostPortions || finished == 0) _refuse();
  final ingredients = it['ingredients'];
  if (ingredients is! List) _refuse();
  return FileRecipe(
    id: _id(it['id']),
    name: _name(it['name']),
    originId: it['origin_id'] == null ? null : _id(it['origin_id']),
    portions: portions,
    mealsPerDay: meals as int?,
    finishedGrams: finished,
    ingredients: [
      for (final it in ingredients) _ingredient(it, hasUnits: hasUnits),
    ],
  );
}

FileIngredient _ingredient(Object? json, {required bool hasUnits}) {
  final it = _fields(json, const {
    'food_source', 'food_key', 'food_name', 'amount', 'unit', 'grams', //
    'nutrients',
  });
  _checkFood(it['food_source'], it['food_key']);
  final unit = _unit(it['unit']);
  final amount = _numberOrNull(it['amount']);
  if (unit != null) {
    if (!hasUnits) _refuse();
    // "Some" has no number, everything else has one that can be entered.
    final entered = Entered.ofStored(amount, unit.name);
    if (entered == null || (entered.count == null) != (amount == null)) {
      _refuse();
    }
  }
  return FileIngredient(
    source: it['food_source']! as String,
    key: it['food_key']! as String,
    name: _name(it['food_name']),
    amount: amount,
    unit: unit,
    grams: _number(it['grams']),
    nutrients: _nutrients(it['nutrients']),
  );
}

const _mostPortions = 999;

/// The app takes numbers up to 1e15. Sums of these stay numbers.
const _mostAmount = 1e16;

/// The app takes 100 letters, but one letter can be many characters long.
const longestName = 4000;

final _barcode = RegExp(r'^[0-9]{1,40}$');
final _basicKey = RegExp(r'^[A-Za-z0-9]{1,40}$');
final _nutrientCode = RegExp(r'^[A-Za-z0-9_]{1,40}$');

/// What no name has in the app: a line break, and what a database can't hold,
/// which is an empty character or half of one.
final _impossible = RegExp(
  '[\u0000\n]|[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]',
);

/// [name] in a form that [decodeDataFile] takes, with not more than [most]
/// characters. The same name, unless it is one that hardly anybody types: a
/// letter can have any number of accents.
String nameForFile(String name, {int most = longestName}) {
  final possible = name.replaceAll(_impossible, '');
  for (final it in [possible, visiblePart(possible)]) {
    final short = _cut(it, most);
    if (hasVisible(short)) return short;
  }
  return '?';
}

/// Never leaves half of a character at the end.
String _cut(String text, int most) {
  if (text.length <= most) return text;
  final isHalf = text.codeUnitAt(most - 1) & 0xfc00 == 0xd800;
  return text.substring(0, isHalf ? most - 1 : most);
}

/// Products come with a later version.
void _checkFood(Object? source, Object? key) {
  if (key is! String) _refuse();
  final fits = switch (source) {
    'basic' => _basicKey.hasMatch(key),
    'own' => isId(key),
    _ => false,
  };
  if (!fits) _refuse();
}

String _id(Object? json) => json is String && isId(json) ? json : _refuse();

String _name(Object? json) {
  if (json is! String ||
      json.length > longestName ||
      !hasVisible(json) ||
      _impossible.hasMatch(json)) {
    _refuse();
  }
  return json;
}

double _number(Object? json) => json is num && json >= 0 && json <= _mostAmount
    ? json.toDouble()
    : _refuse();

double? _numberOrNull(Object? json) => json == null ? null : _number(json);

String _nutrients(Object? json) {
  if (json is! Map<String, Object?> ||
      json.length > 500 ||
      !json.keys.every(_nutrientCode.hasMatch) ||
      // {"at_least": 3.2} and nothing else in it.
      json.values.any((it) => it is Map && it.length != 1)) {
    _refuse();
  }
  final values = nutrientsFromJson(json);
  if (values.values.any((it) => (it.amount ?? 0) > _mostAmount)) _refuse();
  return encodeNutrients(values);
}

final _writtenDay = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

String _written(DateTime day) => day.toIso8601String().substring(0, 10);

DateTime _day(Object? json) {
  if (json is! String || !_writtenDay.hasMatch(json)) _refuse();
  final day = DateTime.parse('${json}T00:00:00Z');
  // February 30 would become a day in March.
  return _written(day) == json ? day : _refuse();
}
