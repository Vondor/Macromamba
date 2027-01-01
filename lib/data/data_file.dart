// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/pot.dart';
import '../domain/recipe_names.dart';
import '../domain/recipe_note.dart';
import 'device_id.dart';
import 'day_store.dart';
import 'food.dart';
import 'locked_file.dart';
import 'nutrients.dart';
import 'open_food_facts.dart' show mostCalories, mostGrams;
import 'pot_store.dart' show PotSize, PotStore, mostPotBytesInFile;
import 'product_store.dart';
import 'stored_values.dart';

/// The recipes, foods, cooked pots and days in a file that the user moves from
/// one app to another (docs/DATA_FORMAT.md, "The file to take along"). Nothing in here
/// touches the store.
final class DataFile {
  const DataFile({
    required this.savedOn,
    required this.foods,
    required this.recipes,
    this.weights = const [],
    this.products = const [],
    this.folders = const [],
    this.pots = const [],
    this.removedPots = const [],
    this.eaten = const [],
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

  /// What was cooked, with everything taken out of it. Never in a file for
  /// somebody else, nor what was [eaten].
  final List<FilePot> pots;

  /// What was taken out of pots in the bin.
  final List<FileRemovedPot> removedPots;

  /// What was eaten, all days in one list.
  final List<FileEntry> eaten;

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
          valuesPer: it.valuesPer,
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
          valuesPer: it.valuesPer,
        ),
    ],
    pots: [
      for (final it in pots)
        FilePot(
          id: it.id,
          recipeId: it.recipeId,
          name: change(it.name),
          cookedOn: it.cookedOn,
          portions: it.portions,
          mealsPerDay: it.mealsPerDay,
          finishedGrams: it.finishedGrams,
          ingredients: [
            for (final part in it.ingredients) part.withName(change(part.name)),
          ],
          changes: it.changes,
        ),
    ],
    removedPots: removedPots,
    eaten: [for (final it in eaten) it.withName(change(it.name))],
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
          note: it.note,
          ingredients: [
            for (final part in it.ingredients) part.withName(change(part.name)),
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
    this.valuesPer,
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

  /// The word of the column, or null if it is not known.
  final String? valuesPer;

  bool? get isPer100Millilitres => readsPerMillilitres(valuesPer);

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
    this.valuesPer,
  });

  final String id;
  final String name;

  /// As [encodeNutrients] writes it.
  final String nutrients;
  final String? barcode;
  final String? copiedFromSource;
  final String? copiedFromKey;

  /// The word of the column, or null if it is not known.
  final String? valuesPer;

  bool? get isPer100Millilitres => readsPerMillilitres(valuesPer);

  FileFood withValuesPer(String? word) => FileFood(
    id: id,
    name: name,
    nutrients: nutrients,
    barcode: barcode,
    copiedFromSource: copiedFromSource,
    copiedFromKey: copiedFromKey,
    valuesPer: word,
  );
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
    this.note,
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

  /// As [tidyNote] makes it, or null.
  final String? note;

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

  FileIngredient withName(String name) => FileIngredient(
    source: source,
    key: key,
    name: name,
    nutrients: nutrients,
    grams: grams,
    amount: amount,
    unit: unit,
  );

  /// As a cooked pot has it in the store.
  Map<String, Object?> toRow(int position) => {
    'position': position,
    'food_source': source,
    'food_key': key,
    'food_name': name,
    'nutrients': nutrients,
    'amount': amount,
    'unit': unit?.name ?? 'g',
    'grams': grams,
  };
}

/// A cooked pot, a copy of its recipe as it was then.
final class FilePot {
  const FilePot({
    required this.id,
    this.recipeId,
    required this.name,
    required this.cookedOn,
    required this.portions,
    this.mealsPerDay,
    this.finishedGrams,
    required this.ingredients,
    required this.changes,
  });

  final String id;

  /// The recipe need not be in the file.
  final String? recipeId;
  final String name;

  /// A calendar day, as it is stored.
  final String cookedOn;
  final double portions;
  final int? mealsPerDay;
  final double? finishedGrams;

  /// In their order, at least one.
  final List<FileIngredient> ingredients;

  /// In the order in which they were made.
  final List<FileChange> changes;
}

/// What was taken out of a pot that lies in the bin of the phone that wrote the
/// file. Nothing else of it is there: it does not come back by a file, but
/// where the same pot is still in use, these portions are gone too.
final class FileRemovedPot {
  const FileRemovedPot({required this.id, required this.changes});

  final String id;

  /// As in [FilePot], at least one.
  final List<FileChange> changes;
}

/// What changed the number of portions in a pot.
final class FileChange {
  const FileChange({
    required this.id,
    required this.writer,
    required this.kind,
    required this.portions,
    required this.day,
    required this.time,
    this.counted,
    this.countedAt,
    this.entryId,
  });

  final String id;

  /// A number for the phone that wrote it, the same for all in the file that
  /// this phone wrote. What a count takes in depends on it ([isInCount]).
  final int writer;
  final PotChangeKind kind;

  /// Can be below nothing in a correction.
  final double portions;
  final String day;
  final String time;

  /// Both only in a correction, and always.
  final double? counted;
  final int? countedAt;

  /// What somebody ate with it. It need not be in the file: the entry can have
  /// been removed while the portion stayed taken.
  final String? entryId;
}

/// Something eaten. The names of all fields are those of the columns.
final class FileEntry {
  const FileEntry({
    required this.id,
    required this.day,
    required this.time,
    required this.kind,
    this.sourceKey,
    required this.name,
    this.amount,
    required this.unit,
    this.grams,
    required this.nutrients,
    this.wholePortions,
    this.wholeGrams,
  });

  final String id;
  final String day;
  final String time;
  final DayEntryKind kind;

  /// Of a food, recipe or pot that need not be in the file.
  final String? sourceKey;
  final String name;
  final double? amount;
  final String unit;
  final double? grams;

  /// Of the whole, as [encodeNutrients] writes it.
  final String nutrients;
  final double? wholePortions;
  final double? wholeGrams;

  FileEntry withName(String name) => FileEntry(
    id: id,
    day: day,
    time: time,
    kind: kind,
    sourceKey: sourceKey,
    name: name,
    amount: amount,
    unit: unit,
    grams: grams,
    nutrients: nutrients,
    wholePortions: wholePortions,
    wholeGrams: wholeGrams,
  );
}

enum FileProblem {
  /// Not a file of this app, or not all of it.
  damaged,

  /// Written in a form that only a later version knows.
  newerApp,

  /// More than [mostBytes] or [mostRows]. Only when writing; one that is read
  /// is [damaged].
  tooLarge,

  /// It has a password. Everything but the lock is unread.
  locked,

  /// This one does not open it, or something in it was changed.
  wrongPassword,
}

class DataFileException implements Exception {
  const DataFileException(this.problem);

  final FileProblem problem;

  /// Without anything out of the file.
  @override
  String toString() => 'DataFileException: ${problem.name}';
}

/// More than 1,000 recipes of 20 foods, and besides them ten years of days with
/// eight entries each. No larger file is read into memory.
const mostBytes = 32 * 1024 * 1024;

/// So many recipes, foods, products and folders at most: adding more would block
/// the app for minutes.
const mostRows = 10000;

/// So many entries of the days at most, and as many changes of pots: ten a day
/// for 27 years.
const mostEntries = 100000;

/// So long can the pots and entries of a file get in the store, where each has
/// its own copy of the values that stand in the file once. More than
/// [mostEntries] have with all values that the app knows.
const mostDaysBytes = 4 * mostBytes;

const _format = 'macromamba-data';

/// The first form knew grams only. A file that has nothing else is still
/// written in it, so that an older app can read it.
const _onlyGrams = 1;

/// Nor did the second one know folders and scanned packages.
const _withUnits = 2;

/// The third one knew neither days nor cooked pots, nor for what the values of a
/// food are ([_perInOldFiles]).
const _withFolders = 3;

/// The fourth one had no notes for recipes.
const _withDays = 4;
const _version = 5;

/// A file with a password takes the next number, [LockedFile.version], so that
/// every older app says that it needs an update. What is locked is a whole file
/// of one of the versions above. The next version of these is therefore 7.

/// The licence of Open Food Facts for what it knows, as SPDX calls it. Whoever
/// gets the file has to be told (docs/THIRD_PARTY.md).
const _openFoodFactsLicence = 'ODbL-1.0';

/// The words for the [foods], by their id, that a file without that field means,
/// as in the store before version 3: what was typed in without a package is for
/// 100 g. Null for a package, for a copy of one and for a copy of a food that is
/// not there: nobody knows it.
Map<String, String?> _perInOldFiles(List<FileFood> foods) {
  final byId = {for (final it in foods) it.id: it};
  final words = <String, String?>{};
  for (final it in foods) {
    final passed = <String>{};
    FileFood? at = it;
    String? word = perGrams;
    // To the end of all copies, which can lead in a circle in a file.
    while (at != null && passed.add(at.id)) {
      if (words.containsKey(at.id)) {
        word = words[at.id];
        break;
      }
      if (at.barcode != null || at.copiedFromSource == Product.sourceName) {
        word = null;
        break;
      }
      if (at.copiedFromSource != 'own') break;
      at = byId[at.copiedFromKey];
      if (at == null) word = null;
    }
    for (final id in passed) {
      words[id] = word;
    }
  }
  return words;
}

/// Whether a pot, or all pots and entries together, would get longer in the
/// store than a phone can read back.
bool _areDaysTooLong(List<FilePot> pots, List<FileEntry> eaten) {
  final size = PotSize();
  // About what the ids, days and numbers of a row have.
  const rest = 300;
  var all = 0;
  for (final pot in pots) {
    var length = 0;
    for (final (i, it) in pot.ingredients.indexed) {
      length += size.of(it.toRow(i));
      if (length > mostPotBytesInFile) return true;
    }
    all += length + rest + pot.changes.length * rest;
    if (all > mostDaysBytes) return true;
  }
  for (final it in eaten) {
    all += rest + size.of({'food_name': it.name, 'nutrients': it.nutrients});
  }
  return all > mostDaysBytes;
}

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
        file.pots,
        file.removedPots,
      ].any((it) => it.length > mostRows) ||
      file.eaten.length > mostEntries ||
      [
            for (final it in file.pots) it.changes.length,
            for (final it in file.removedPots) it.changes.length,
          ].fold(0, (sum, it) => sum + it) >
          mostEntries ||
      _areDaysTooLong(file.pots, file.eaten)) {
    throw const DataFileException(FileProblem.tooLarge);
  }
  final perInOldFiles = _perInOldFiles(file.foods);
  final version = file.recipes.any((it) => it.note != null)
      ? _version
      : file.pots.isNotEmpty ||
            file.removedPots.isNotEmpty ||
            file.eaten.isNotEmpty ||
            file.foods.any((it) => it.valuesPer != perInOldFiles[it.id]) ||
            file.products.any((it) => it.valuesPer != null)
      ? _withDays
      : file.products.isNotEmpty || file.folders.isNotEmpty
      ? _withFolders
      : file.weights.isEmpty &&
            file.recipes.every(
              (it) => it.ingredients.every((it) => it.unit == null),
            )
      ? _onlyGrams
      : _withUnits;
  // Somebody who eats the same every day has the same values in a thousand
  // entries. The file has them once.
  final sets = <String, int>{};
  int setOf(String nutrients) => sets[nutrients] ??= sets.length;
  try {
    final days = version < _withDays
        ? const <String, Object?>{}
        : {
            'pots': [for (final it in file.pots) _writtenPot(it, setOf)],
            'removed_pots': [
              for (final it in file.removedPots)
                {'id': it.id, 'changes': _writtenChanges(it.changes)},
            ],
            'eaten': [for (final it in file.eaten) _writtenEntry(it, setOf)],
          };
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
                'values_per': ?it.valuesPer,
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
              if (version > _withFolders) 'values_per': ?it.valuesPer,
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
              'note': ?it.note,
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
        if (version > _withFolders) ...{
          ...days,
          'nutrient_sets': [for (final it in sets.keys) jsonDecode(it)],
        },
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

/// The same, readable only with [password].
Future<Uint8List> encodeLockedDataFile(DataFile file, String password) async {
  final bytes = await LockedFile.lock(encodeDataFile(file), password);
  if (bytes.length > mostBytes) {
    throw const DataFileException(FileProblem.tooLarge);
  }
  return bytes;
}

Map<String, Object?> _writtenPot(
  FilePot pot,
  int Function(String nutrients) setOf,
) => {
  'id': pot.id,
  'recipe_id': ?pot.recipeId,
  'name': pot.name,
  'cooked_on': pot.cookedOn,
  'portions': pot.portions,
  'meals_per_day': ?pot.mealsPerDay,
  'finished_weight_g': ?pot.finishedGrams,
  'ingredients': [
    for (final it in pot.ingredients)
      {
        'food_source': it.source,
        'food_key': it.key,
        'food_name': it.name,
        'amount': ?it.amount,
        'unit': it.unit?.name ?? 'g',
        'grams': it.grams,
        'nutrients': setOf(it.nutrients),
      },
  ],
  'changes': _writtenChanges(pot.changes),
};

List<Map<String, Object?>> _writtenChanges(List<FileChange> changes) => [
  for (final it in changes)
    {
      'id': it.id,
      'writer': it.writer,
      'kind': it.kind.name,
      'portions': it.portions,
      'day': it.day,
      'time': it.time,
      'counted': ?it.counted,
      'counted_at': ?it.countedAt,
      'entry_id': ?it.entryId,
    },
];

Map<String, Object?> _writtenEntry(
  FileEntry it,
  int Function(String nutrients) setOf,
) => {
  'id': it.id,
  'day': it.day,
  'time': it.time,
  'kind': it.kind.name,
  'source_key': ?it.sourceKey,
  'name': it.name,
  'amount': ?it.amount,
  'unit': it.unit,
  'grams': ?it.grams,
  'nutrients': setOf(it.nutrients),
  'whole_portions': ?it.wholePortions,
  'whole_grams': ?it.wholeGrams,
};

/// Reads a file from anywhere. It is either right from the first to the last
/// field or refused as a whole, with a [DataFileException]. One with a password
/// is [FileProblem.locked].
DataFile decodeDataFile(Uint8List bytes) {
  try {
    final (file, version) = _outerOf(bytes);
    if (version == LockedFile.version) {
      LockedFile.read(file, bytes);
      throw const DataFileException(FileProblem.locked);
    }
    if (version > _version) {
      throw const DataFileException(FileProblem.newerApp);
    }
    final hasUnits = version > _onlyGrams;
    final hasFolders = version > _withUnits;
    final hasDays = version > _withFolders;
    final hasNotes = version > _withDays;
    _only(file, {
      'format', 'version', 'saved_on', 'foods', 'recipes', //
      if (hasUnits) 'unit_weights',
      if (hasFolders) ...{'folders', 'products'},
      if (hasDays) ...{'pots', 'removed_pots', 'eaten', 'nutrient_sets'},
    });
    final folders = !hasFolders
        ? const <FileFolder>[]
        : _list(file['folders'], _folder, (it) => it.id);
    final products = !hasFolders
        ? const <FileProduct>[]
        : _list(
            file['products'],
            (json) => _product(json, hasDays: hasDays),
            (it) => it.barcode,
          );
    final known = (
      hasUnits: hasUnits,
      hasDays: hasDays,
      hasNotes: hasNotes,
      products: {for (final it in products) it.key},
      // Null: this version has no field for it.
      folders: hasFolders ? {for (final it in folders) it.id} : null,
    );
    var foods = _list(
      file['foods'],
      (json) => _food(json, known),
      (it) => it.id,
    );
    if (!hasDays) {
      final per = _perInOldFiles(foods);
      foods = [for (final it in foods) it.withValuesPer(per[it.id])];
    }
    final ids = {for (final it in foods) it.id};
    final (:pots, :removed, :eaten) = hasDays
        ? _days(file, known)
        : (
            pots: const <FilePot>[],
            removed: const <FileRemovedPot>[],
            eaten: const <FileEntry>[],
          );
    return DataFile(
      pots: pots,
      removedPots: removed,
      eaten: eaten,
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

/// The same for a file with a [password]. One without is read as always.
Future<DataFile> decodeLockedDataFile(Uint8List bytes, String password) async {
  final Uint8List? plain;
  try {
    final (file, version) = _outerOf(bytes);
    if (version != LockedFile.version) return decodeDataFile(bytes);
    plain = await LockedFile.read(file, bytes).open(password);
  } on FormatException {
    throw const DataFileException(FileProblem.damaged);
  }
  if (plain == null) throw const DataFileException(FileProblem.wrongPassword);
  try {
    return decodeDataFile(plain);
  } on DataFileException catch (error) {
    if (error.problem != FileProblem.locked) rethrow;
    throw const DataFileException(FileProblem.damaged);
  }
}

/// The fields of the file and its version.
(Map<String, Object?>, int) _outerOf(Uint8List bytes) {
  if (bytes.length > mostBytes) _refuse();
  checkShape(bytes);
  final file = jsonDecode(utf8.decode(bytes));
  if (file is! Map<String, Object?> || file['format'] != _format) _refuse();
  // Before anything else is looked at: a later version may have changed it.
  final version = file['version'];
  if (version is! int || version < _onlyGrams) _refuse();
  return (file, version);
}

/// What this app writes is seven deep. Reading one that is a million deep takes
/// more memory than a phone has.
const _mostDepth = 32;

/// The largest file this app writes has fewer values. As many empty lists as fit
/// into [mostBytes] take a hundred times the memory.
const _mostValues = 4000000;

/// Looks at the brackets and commas only, which costs no memory.
void checkShape(Uint8List bytes, {int mostValues = _mostValues}) {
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
        if (++values > mostValues) _refuse();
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
typedef _Known = ({
  bool hasUnits,
  bool hasDays,
  bool hasNotes,
  Set<String> products,
  Set<String>? folders,
});

FileFolder _folder(Object? json) {
  final it = _fields(json, const {'id', 'name'});
  return FileFolder(id: _id(it['id']), name: _name(it['name']));
}

FileProduct _product(Object? json, {required bool hasDays}) {
  final it = _fields(json, {
    'barcode', 'name', 'source', 'licence', 'fetched_at', 'nutrients', //
    if (hasDays) 'values_per',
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
    valuesPer: _valuesPer(it['values_per']),
  );
}

String? _valuesPer(Object? json) => switch (json) {
  null => null,
  perGrams || perMillilitres => json as String,
  _ => _refuse(),
};

FileFood _food(Object? json, _Known known) {
  final it = _fields(json, {
    'id', 'name', 'barcode', 'copied_from_source', 'copied_from_key', //
    'nutrients',
    if (known.hasDays) 'values_per',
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
    valuesPer: _valuesPer(it['values_per']),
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
    if (known.hasNotes) 'note',
  });
  final folder = it['folder_id'];
  if (folder != null && !known.folders!.contains(folder)) _refuse();
  final (:portions, :meals, :finished) = _division(it);
  final ingredients = it['ingredients'];
  if (ingredients is! List) _refuse();
  return FileRecipe(
    id: _id(it['id']),
    name: _name(it['name']),
    originId: it['origin_id'] == null ? null : _id(it['origin_id']),
    folderId: folder as String?,
    portions: portions,
    mealsPerDay: meals,
    finishedGrams: finished,
    note: it['note'] == null ? null : _note(it['note']),
    ingredients: [for (final it in ingredients) _ingredient(it, known)],
  );
}

({double portions, int? meals, double? finished}) _division(
  Map<String, Object?> it,
) {
  final portions = _number(it['portions']);
  final meals = it['meals_per_day'];
  if (meals != null && (meals is! int || meals < 1 || meals > _mostPortions)) {
    _refuse();
  }
  final finished = _numberOrNull(it['finished_weight_g']);
  if (portions <= 0 || portions > _mostPortions || finished == 0) _refuse();
  return (portions: portions, meals: meals as int?, finished: finished);
}

/// [nutrientsOf] reads the values if they stand elsewhere.
FileIngredient _ingredient(
  Object? json,
  _Known known, {
  String Function(Object? json) nutrientsOf = _nutrients,
}) {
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
    nutrients: nutrientsOf(it['nutrients']),
  );
}

({List<FilePot> pots, List<FileRemovedPot> removed, List<FileEntry> eaten})
_days(Map<String, Object?> file, _Known known) {
  final json = file['nutrient_sets'];
  if (json is! List) _refuse();
  final sets = [for (final it in json) _nutrients(it)];
  String nutrientsOf(Object? json) =>
      json is int && json >= 0 && json < sets.length ? sets[json] : _refuse();
  final eaten = _list(
    file['eaten'],
    (json) => _entry(json, known, nutrientsOf),
    (it) => it.id,
    most: mostEntries,
  );
  final pots = _list(
    file['pots'],
    (json) => _pot(json, known, nutrientsOf),
    (it) => it.id,
  );
  if (_areDaysTooLong(pots, eaten)) _refuse();
  final removed = _list(file['removed_pots'], _removedPot, (it) => it.id);
  final inUse = {for (final it in pots) it.id};
  final entries = {for (final it in eaten) it.id: it};
  final changes = <String>{};
  final taken = <String>{};
  for (final (id: pot, changes: its) in [
    for (final it in pots) (id: it.id, changes: it.changes),
    for (final it in removed)
      inUse.contains(it.id) ? _refuse() : (id: it.id, changes: it.changes),
  ]) {
    for (final it in its) {
      if (!changes.add(it.id) || changes.length > mostEntries) _refuse();
      final id = it.entryId;
      if (id == null) continue;
      // Each portion was eaten once, and out of this pot.
      if (!taken.add(id)) _refuse();
      if (entries[id] case final entry?
          when entry.kind != DayEntryKind.pot || entry.sourceKey != pot) {
        _refuse();
      }
    }
  }
  return (pots: pots, removed: removed, eaten: eaten);
}

FileRemovedPot _removedPot(Object? json) {
  final it = _fields(json, const {'id', 'changes'});
  final changes = it['changes'];
  if (changes is! List || changes.isEmpty) _refuse();
  return FileRemovedPot(
    id: _id(it['id']),
    changes: [for (final it in changes) _change(it)],
  );
}

FilePot _pot(
  Object? json,
  _Known known,
  String Function(Object? json) nutrientsOf,
) {
  final it = _fields(json, const {
    'id', 'recipe_id', 'name', 'cooked_on', 'portions', 'meals_per_day', //
    'finished_weight_g', 'ingredients', 'changes',
  });
  final (:portions, :meals, :finished) = _division(it);
  final ingredients = it['ingredients'];
  final changes = it['changes'];
  // Nothing could be said about a portion of an empty one.
  if (ingredients is! List || ingredients.isEmpty || changes is! List) {
    _refuse();
  }
  return FilePot(
    id: _id(it['id']),
    recipeId: it['recipe_id'] == null ? null : _id(it['recipe_id']),
    name: _name(it['name']),
    cookedOn: _written(_day(it['cooked_on'])),
    portions: portions,
    mealsPerDay: meals,
    finishedGrams: finished,
    ingredients: [
      for (final it in ingredients)
        _ingredient(it, known, nutrientsOf: nutrientsOf),
    ],
    changes: [for (final it in changes) _change(it)],
  );
}

FileChange _change(Object? json) {
  final it = _fields(json, const {
    'id', 'writer', 'kind', 'portions', 'day', 'time', 'counted', //
    'counted_at', 'entry_id',
  });
  final kind = PotChangeKind.values.asNameMap()[it['kind']] ?? _refuse();
  final isCount = kind == PotChangeKind.corrected;
  final writer = it['writer'];
  final portions = it['portions'];
  final counted = _numberOrNull(it['counted']);
  final countedAt = it['counted_at'];
  if (writer is! int ||
      writer < 0 ||
      writer >= mostEntries ||
      portions is! num ||
      !(portions.abs() <= _mostTaken) ||
      !isCount && portions <= 0 ||
      isCount != (counted != null) ||
      (counted ?? 0) > _mostTaken ||
      isCount != (countedAt != null) ||
      countedAt != null &&
          (countedAt is! int || countedAt < 0 || countedAt > lastMoment) ||
      kind != PotChangeKind.eaten && it['entry_id'] != null) {
    _refuse();
  }
  return FileChange(
    id: _id(it['id']),
    writer: writer,
    kind: kind,
    portions: portions.toDouble(),
    day: _written(_day(it['day'])),
    time: _time(it['time']),
    counted: counted,
    countedAt: countedAt as int?,
    entryId: it['entry_id'] == null ? null : _id(it['entry_id']),
  );
}

FileEntry _entry(
  Object? json,
  _Known known,
  String Function(Object? json) nutrientsOf,
) {
  final it = _fields(json, const {
    'id', 'day', 'time', 'kind', 'source_key', 'name', 'amount', 'unit', //
    'grams', 'nutrients', 'whole_portions', 'whole_grams',
  });
  final kind = DayEntryKind.values.asNameMap()[it['kind']] ?? _refuse();
  final key = it['source_key'];
  if (kind.isFood) {
    _checkFood(kind.name, key, known);
  } else if (kind == DayEntryKind.number) {
    if (key != null) _refuse();
  } else if (key != null) {
    _id(key);
  }
  final unit = it['unit'];
  final amount = _numberOrNull(it['amount']);
  final grams = _numberOrNull(it['grams']);
  final wholePortions = _numberOrNull(it['whole_portions']);
  final wholeGrams = _numberOrNull(it['whole_grams']);
  // The words that this kind can have, and what belongs to them.
  final fits = switch (unit) {
    Eaten.calorieUnit => kind == DayEntryKind.number && grams == null,
    PotStore.portionUnit =>
      !kind.isFood &&
          kind != DayEntryKind.number &&
          grams == null &&
          (amount ?? 0) <= _mostTaken,
    Eaten.gramUnit => kind != DayEntryKind.number && grams != null,
    final String word =>
      kind.isFood && grams != null && Entered.ofStored(amount, word) != null,
    _ => false,
  };
  if (!fits || amount == null || wholePortions == 0 || wholeGrams == 0) {
    _refuse();
  }
  return FileEntry(
    id: _id(it['id']),
    day: _written(_day(it['day'])),
    time: _time(it['time']),
    kind: kind,
    sourceKey: key as String?,
    name: _name(it['name']),
    amount: amount,
    unit: unit! as String,
    grams: grams,
    nutrients: nutrientsOf(it['nutrients']),
    wholePortions: wholePortions,
    wholeGrams: wholeGrams,
  );
}

/// Far more than 999 portions can be taken out of a pot of 999, a few at a time.
const _mostTaken = 1e9;

final _timeOfDay = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');

String _time(Object? json) =>
    json is String && _timeOfDay.hasMatch(json) ? json : _refuse();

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
/// which is an empty character or half of one. A note may have lines.
final _impossible = RegExp('\n|${impossibleInText.pattern}');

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

String _note(Object? json) =>
    json is String &&
        json.length <= mostNoteLength &&
        !impossibleInText.hasMatch(json)
    ? tidyNote(json) ?? _refuse()
    : _refuse();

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
