// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/recipe_names.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'open_food_facts.dart' show mostCalories, mostGrams;
import 'product_store.dart';
import 'stored_values.dart';

/// The recipes and foods in a file that the user moves from one app to
/// another (docs/DATA_FORMAT.md, "The file to take along"). Nothing in here
/// touches the store.
final class DataFile {
  const DataFile({
    required this.savedOn,
    required this.foods,
    required this.recipes,
    this.weights = const [],
    this.products = const [],
    this.folders = const [],
  });

  /// The user's own calendar day, in UTC so that it stays that day.
  final DateTime savedOn;
  final List<FileFood> foods;
  final List<FileRecipe> recipes;

  /// The user's own weights of pieces and spoons.
  final List<FileWeight> weights;

  /// The packages the user has scanned.
  final List<FileProduct> products;
  final List<FileFolder> folders;

  /// The same with every name as [change] makes it.
  DataFile withNames(String Function(String name) change) => DataFile(
    savedOn: savedOn,
    weights: weights,
    foods: [
      for (final it in foods)
        FileFood(
          id: it.id,
          name: change(it.name),
          nutrients: it.nutrients,
          barcode: it.barcode,
          copiedFromSource: it.copiedFromSource,
          copiedFromKey: it.copiedFromKey,
        ),
    ],
    products: [
      for (final it in products)
        FileProduct(
          barcode: it.barcode,
          name: change(it.name),
          source: it.source,
          fetchedAt: it.fetchedAt,
          nutrients: it.nutrients,
        ),
    ],
    folders: [
      for (final it in folders) FileFolder(id: it.id, name: change(it.name)),
    ],
    recipes: [
      for (final it in recipes)
        FileRecipe(
          id: it.id,
          name: change(it.name),
          portions: it.portions,
          mealsPerDay: it.mealsPerDay,
          finishedGrams: it.finishedGrams,
          originId: it.originId,
          folderId: it.folderId,
          ingredients: [
            for (final part in it.ingredients)
              FileIngredient(
                source: part.source,
                key: part.key,
                name: change(part.name),
                nutrients: part.nutrients,
                grams: part.grams,
                amount: part.amount,
                unit: part.unit,
              ),
          ],
        ),
    ],
  );
}

/// A scanned package, with the values of Open Food Facts. The user's own
/// correction of it is a [FileFood] with the same barcode.
final class FileProduct {
  const FileProduct({
    required this.barcode,
    required this.name,
    required this.source,
    required this.fetchedAt,
    required this.nutrients,
  });

  /// As it is stored.
  final String barcode;
  final String name;

  /// The word of the column, [ProductStore.openFoodFacts].
  final String source;

  /// A moment, as it is stored.
  final int fetchedAt;

  /// As [encodeNutrients] writes it.
  final String nutrients;

  String get key => Product.keyOf(barcode);
}

/// A folder for recipes.
final class FileFolder {
  const FileFolder({required this.id, required this.name});

  final String id;
  final String name;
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

  /// Of an own food or a product that is in the file too.
  final String key;
  final double grams;

  /// No two weights in a file have the same.
  String get code => '${unit.name}:$source:$key';
}

final class FileRecipe {
  const FileRecipe({
    required this.id,
    required this.name,
    required this.portions,
    this.mealsPerDay,
    this.finishedGrams,
    this.originId,
    this.folderId,
    required this.ingredients,
  });

  final String id;
  final String name;
  final double portions;
  final int? mealsPerDay;
  final double? finishedGrams;
  final String? originId;

  /// Of a folder that is in the file too. Null if it is in none.
  final String? folderId;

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

/// So many recipes, foods, products and folders at most: adding more would block
/// the app for minutes.
const mostRows = 10000;

const _format = 'macromamba-data';

/// The first form knew grams only. A file that has nothing else is still
/// written in it, so that an older app can read it.
const _onlyGrams = 1;

/// Nor did the second one know folders and scanned packages.
const _withUnits = 2;
const _version = 3;

/// The licence of Open Food Facts for what it knows, as SPDX calls it. Whoever
/// gets the file has to be told (docs/THIRD_PARTY.md).
const _openFoodFactsLicence = 'ODbL-1.0';

/// Throws a [DataFileException] if [decodeDataFile] would refuse the result:
/// nobody shall find that out on the new phone.
Uint8List encodeDataFile(DataFile file) {
  final day = file.savedOn;
  final Uint8List bytes;
  if ([
    file.foods,
    file.recipes,
    file.products,
    file.folders,
  ].any((it) => it.length > mostRows)) {
    throw const DataFileException(FileProblem.tooLarge);
  }
  final version = file.products.isNotEmpty || file.folders.isNotEmpty
      ? _version
      : file.weights.isEmpty &&
            file.recipes.every(
              (it) => it.ingredients.every((it) => it.unit == null),
            )
      ? _onlyGrams
      : _withUnits;
  try {
    bytes = Uint8List.fromList(
      JsonUtf8Encoder().convert({
        'format': _format,
        'version': version,
        'saved_on': _written(day),
        if (version > _withUnits) ...{
          'folders': [
            for (final it in file.folders) {'id': it.id, 'name': it.name},
          ],
          'products': [
            for (final it in file.products)
              {
                'barcode': it.barcode,
                'name': it.name,
                'source': it.source,
                'licence': _openFoodFactsLicence,
                'fetched_at': it.fetchedAt,
                'nutrients': jsonDecode(it.nutrients),
              },
          ],
        },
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
              'folder_id': ?it.folderId,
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
    _checkShape(bytes);
    final file = jsonDecode(utf8.decode(bytes));
    if (file is! Map<String, Object?> || file['format'] != _format) _refuse();
    // Before anything else is looked at: a later version may have changed it.
    final version = file['version'];
    if (version is! int || version < _onlyGrams) _refuse();
    if (version > _version) {
      throw const DataFileException(FileProblem.newerApp);
    }
    final hasUnits = version > _onlyGrams;
    final hasFolders = version > _withUnits;
    _only(file, {
      'format', 'version', 'saved_on', 'foods', 'recipes', //
      if (hasUnits) 'unit_weights',
      if (hasFolders) ...{'folders', 'products'},
    });
    final folders = !hasFolders
        ? const <FileFolder>[]
        : _list(file['folders'], _folder, (it) => it.id);
    final products = !hasFolders
        ? const <FileProduct>[]
        : _list(file['products'], _product, (it) => it.barcode);
    final known = (
      hasUnits: hasUnits,
      products: {for (final it in products) it.key},
      // Null: this version has no field for it.
      folders: hasFolders ? {for (final it in folders) it.id} : null,
    );
    final foods = _list(
      file['foods'],
      (json) => _food(json, known),
      (it) => it.id,
    );
    final ids = {for (final it in foods) it.id};
    return DataFile(
      folders: folders,
      products: products,
      savedOn: _day(file['saved_on']),
      foods: foods,
      recipes: _list(
        file['recipes'],
        (json) => _recipe(json, known),
        (it) => it.id,
      ),
      weights: !hasUnits
          ? const []
          : _list(
              file['unit_weights'],
              (json) => _weight(json, known, ownFoods: ids),
              (it) => it.code,
              // A few for each food.
              most: mostRows * KitchenUnit.values.length,
            ),
    );
  } on FormatException {
    throw const DataFileException(FileProblem.damaged);
  }
}

/// What this app writes is seven deep. Reading one that is a million deep takes
/// more memory than a phone has.
const _mostDepth = 32;

/// The largest file this app writes has fewer values. As many empty lists as fit
/// into [mostBytes] take a hundred times the memory.
const _mostValues = 4000000;

/// Looks at the brackets and commas only, which costs no memory.
void _checkShape(Uint8List bytes) {
  var depth = 0;
  var values = 0;
  var isText = false;
  for (var i = 0; i < bytes.length; i++) {
    final it = bytes[i];
    if (isText) {
      if (it == 0x5c) i++;
      if (it == 0x22) isText = false;
      continue;
    }
    switch (it) {
      case 0x22:
        isText = true;
      case 0x5b || 0x7b:
        values++;
        if (++depth > _mostDepth) _refuse();
      case 0x5d || 0x7d:
        depth--;
      case 0x2c:
        if (++values > _mostValues) _refuse();
    }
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

/// What else is in the file, to which the rest of it may refer. A source or a
/// field that its version does not have is wrong there.
typedef _Known = ({bool hasUnits, Set<String> products, Set<String>? folders});

FileFolder _folder(Object? json) {
  final it = _fields(json, const {'id', 'name'});
  return FileFolder(id: _id(it['id']), name: _name(it['name']));
}

FileProduct _product(Object? json) {
  final it = _fields(json, const {
    'barcode', 'name', 'source', 'licence', 'fetched_at', 'nutrients', //
  });
  final barcode = it['barcode'];
  final fetchedAt = it['fetched_at'];
  if (barcode is! String ||
      !_productBarcode.hasMatch(barcode) ||
      storedBarcode(barcode) != barcode ||
      it['source'] != ProductStore.openFoodFacts ||
      it['licence'] != _openFoodFactsLicence ||
      fetchedAt is! int ||
      fetchedAt < 0 ||
      fetchedAt > lastMoment) {
    _refuse();
  }
  final nutrients = _nutrients(it['nutrients']);
  // As when the app looks one up: nobody has compared these with a package.
  for (final MapEntry(:key, :value) in decodeNutrients(nutrients).entries) {
    final most = switch (Nutrient.withCode(key)?.unit) {
      NutrientUnit.kilocalorie => mostCalories,
      NutrientUnit.gram => mostGrams,
      _ => _mostAmount,
    };
    if ((value.amount ?? 0) > most) _refuse();
  }
  return FileProduct(
    barcode: barcode,
    name: _name(it['name']),
    source: ProductStore.openFoodFacts,
    fetchedAt: fetchedAt,
    nutrients: nutrients,
  );
}

FileFood _food(Object? json, _Known known) {
  final it = _fields(json, const {
    'id', 'name', 'barcode', 'copied_from_source', 'copied_from_key', //
    'nutrients',
  });
  final source = it['copied_from_source'];
  final key = it['copied_from_key'];
  if ((source == null) != (key == null)) _refuse();
  if (source != null) _checkFood(source, key, known);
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

FileWeight _weight(
  Object? json,
  _Known known, {
  required Set<String> ownFoods,
}) {
  final it = _fields(json, const {'unit', 'food_source', 'food_key', 'grams'});
  _checkFood(it['food_source'], it['food_key'], known);
  final unit = _unit(it['unit']);
  final grams = _number(it['grams']);
  if (unit == null ||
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

FileRecipe _recipe(Object? json, _Known known) {
  final it = _fields(json, {
    'id', 'name', 'origin_id', 'portions', 'meals_per_day', //
    'finished_weight_g', 'ingredients',
    if (known.folders != null) 'folder_id',
  });
  final folder = it['folder_id'];
  if (folder != null && !known.folders!.contains(folder)) _refuse();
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
    folderId: folder as String?,
    portions: portions,
    mealsPerDay: meals as int?,
    finishedGrams: finished,
    ingredients: [for (final it in ingredients) _ingredient(it, known)],
  );
}

FileIngredient _ingredient(Object? json, _Known known) {
  final it = _fields(json, const {
    'food_source', 'food_key', 'food_name', 'amount', 'unit', 'grams', //
    'nutrients',
  });
  _checkFood(it['food_source'], it['food_key'], known);
  final unit = _unit(it['unit']);
  final amount = _numberOrNull(it['amount']);
  // A unit has a number that can be entered.
  if (unit != null &&
      (!known.hasUnits || Entered.ofStored(amount, unit.name) == null)) {
    _refuse();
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

/// No package has a longer one, and [Product.keyInFile] has no room for it.
final _productBarcode = RegExp(r'^[0-9]{1,14}$');

/// The year 2100, far enough for a phone with a wrong clock.
final lastMoment = DateTime.utc(2100).millisecondsSinceEpoch;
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
  final possible = honestName(name.replaceAll(_impossible, ''));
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

/// An own food may be missing, because the user has deleted it. A product may
/// not.
void _checkFood(Object? source, Object? key, _Known known) {
  if (key is! String) _refuse();
  final fits = switch (source) {
    'basic' => _basicKey.hasMatch(key),
    'own' => isId(key),
    Product.sourceName => known.products.contains(key),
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
  return honestName(json);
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
