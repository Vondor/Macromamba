// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;

import '../domain/kitchen_unit.dart';
import '../domain/pot.dart';
import '../domain/recipe_names.dart';
import '../domain/recipe_note.dart';
import 'app_database.dart';
import 'data_file.dart';
import 'day_store.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'open_meal.dart' show Select;
import 'pot_store.dart';
import 'product_store.dart';
import 'tables.dart';

/// How many there are of each. [weights] are the user's own ones of pieces and
/// spoons, and [products] the scanned packages, also those that an own food has
/// corrected. [pots] are the cooked ones, and [eaten] what was eaten on all
/// days.
typedef DataCounts = ({
  int recipes,
  int foods,
  int products,
  int weights,
  int folders,
  int pots,
  int eaten,
});

/// What [DataFileStore.add] did. [known] was on the phone already. [hasNumbered]
/// says that something got a number behind its name, because the phone has
/// something else with that name. [keptWeights] is how many weights of the file
/// count for nothing, because somebody has set something else on this phone, and
/// [keptProducts] the same for packages that have other values here, and
/// [keptEaten] for what was eaten and corrected on only one of the phones.
/// [removed] is how many pots and things eaten were removed on this phone and
/// stay so. In [filledPots] of the pots that were here, something was taken out
/// or counted on the other phone, which counts here too now.
typedef AddedData = ({
  DataCounts added,
  DataCounts known,
  bool hasNumbered,
  int keptWeights,
  int keptProducts,
  int keptEaten,
  int removed,
  int filledPots,
});

/// Whether something in a file is new here, was here already, or was [kept] as
/// it is here although the file has something else, or was [removed] here and
/// does not come back.
enum Fate { added, known, kept, removed }

/// Which row on this phone something in a file is, or becomes if it [isNew],
/// and what that is called here.
typedef Place = ({String id, String name, bool isNew});

/// What becomes of everything in a file, by its id in the file.
final class FileFate {
  const FileFate({
    required this.recipes,
    required this.foods,
    required this.products,
    required this.weights,
    required this.folders,
    required this.pots,
    required this.eaten,
    required this.filledPots,
    required this.hasNumbered,
    required this.barcodes,
  });

  final Map<String, Place> recipes;
  final Map<String, Place> foods;

  /// Of the foods that a scan of this package finds here from now on.
  final Map<String, String> barcodes;

  /// By [FileProduct.key].
  final Map<String, Fate> products;

  /// By [FileWeight.code].
  final Map<String, Fate> weights;
  final Map<String, Place> folders;
  final Map<String, Fate> pots;
  final Map<String, Fate> eaten;

  /// Those of the [pots] that were here and got changes.
  final Set<String> filledPots;
  final bool hasNumbered;

  AddedData get counted {
    DataCounts count(Fate fate) {
      int places(Map<String, Place> all) => all.values
          .where((it) => it.isNew ? fate == Fate.added : fate == Fate.known)
          .length;
      int fates(Map<String, Fate> all) =>
          all.values.where((it) => it == fate).length;
      return (
        recipes: places(recipes),
        foods: places(foods),
        products: fates(products),
        weights: fates(weights),
        folders: places(folders),
        pots: fates(pots),
        eaten: fates(eaten),
      );
    }

    final kept = count(Fate.kept);
    final removed = count(Fate.removed);
    return (
      added: count(Fate.added),
      known: count(Fate.known),
      hasNumbered: hasNumbered,
      keptWeights: kept.weights,
      keptProducts: kept.products,
      keptEaten: kept.eaten,
      removed: removed.pots + removed.eaten,
      filledPots: filledPots.length,
    );
  }

  /// Whether a page would say the same of both.
  bool _saysTheSameAs(FileFate other) =>
      _haveSamePlaces(recipes, other.recipes) &&
      _haveSamePlaces(foods, other.foods) &&
      _haveSamePlaces(folders, other.folders) &&
      mapEquals(barcodes, other.barcodes) &&
      mapEquals(pots, other.pots) &&
      mapEquals(eaten, other.eaten) &&
      setEquals(filledPots, other.filledPots) &&
      mapEquals(products, other.products) &&
      mapEquals(weights, other.weights);
}

/// Where the recipes of a file go. Null in it: into none.
typedef IntoFolder = ({FileFolder? folder});

/// A file from somebody beside what is on this phone.
final class ReceivedFile {
  const ReceivedFile._({
    required this.whole,
    required this.into,
    required this.isBackup,
    required this.toAdd,
    required this.fate,
    required this.known,
    required this.hasCutNames,
    this.isKept = false,
  });

  /// All that is in it.
  final DataFile whole;
  final IntoFolder? into;

  /// Whether it is [isMadeToTakeAlong].
  final bool isBackup;

  /// The part that is added, and what becomes of each thing in it.
  final DataFile toAdd;
  final FileFate fate;

  /// The recipes that are here already, by their id in the file.
  final Map<String, Place> known;

  /// Whether names in it were longer than those in [whole].
  final bool hasCutNames;

  /// Whether it was added.
  final bool isKept;

  /// Whether anything of it is new here.
  bool get hasNew =>
      fate.recipes.values.any((it) => it.isNew) ||
      fate.foods.values.any((it) => it.isNew) ||
      fate.folders.values.any((it) => it.isNew) ||
      fate.products.containsValue(Fate.added) ||
      fate.pots.containsValue(Fate.added) ||
      fate.eaten.containsValue(Fate.added) ||
      fate.filledPots.isNotEmpty ||
      fate.weights.containsValue(Fate.added);

  /// What becomes of the recipe with this id in the file.
  Place placeOf(String recipe) => fate.recipes[recipe] ?? known[recipe]!;

  /// What the food in a recipe is called here, or will be.
  String nameOf(FileIngredient part) {
    if (part.source != _own) return part.name;
    final food = [
      for (final it in toAdd.foods)
        if (it.id == part.key) it,
    ].firstOrNull;
    return food != null && food.name == part.name
        ? fate.foods[part.key]!.name
        : part.name;
  }

  bool _saysTheSameAs(ReceivedFile other) =>
      isBackup == other.isBackup &&
      _haveSamePlaces(known, other.known) &&
      fate._saysTheSameAs(other.fate);
}

/// Whether [file] has things in it that no file for somebody else has: it is
/// from "Take your data with you" then, maybe one's own.
bool isMadeToTakeAlong(DataFile file) {
  final folder = file.folders.firstOrNull?.id;
  final needed = _withOnly(file.recipes, file);
  return file.recipes.isEmpty ||
      file.pots.isNotEmpty ||
      file.removedPots.isNotEmpty ||
      file.eaten.isNotEmpty ||
      file.folders.length > 1 ||
      file.recipes.any((it) => it.originId != null || it.folderId != folder) ||
      file.foods.length != needed.foods.length ||
      file.products.length != needed.products.length ||
      file.weights.length != needed.weights.length;
}

/// [file] with only these [recipes] and what they need. Never with a pot or
/// anything eaten.
DataFile _withOnly(List<FileRecipe> recipes, DataFile file) {
  final used = {
    for (final it in recipes)
      for (final it in it.ingredients) (it.source, it.key),
  };
  final foods = [
    for (final it in file.foods)
      if (used.contains((_own, it.id))) it,
  ];
  final originals = {
    for (final it in foods)
      if (it.copiedFromSource == Product.sourceName) it.copiedFromKey,
  };
  final folders = {for (final it in recipes) it.folderId};
  return DataFile(
    savedOn: file.savedOn,
    recipes: recipes,
    foods: foods,
    folders: [
      for (final it in file.folders)
        if (folders.contains(it.id)) it,
    ],
    weights: [
      for (final it in file.weights)
        // Of a basic food none is needed: the recipe has the grams.
        if (it.source != 'basic' && used.contains((it.source, it.key))) it,
    ],
    products: [
      for (final it in file.products)
        if (used.contains((Product.sourceName, it.key)) ||
            originals.contains(it.key))
          it,
    ],
  );
}

DataFile _into(DataFile file, FileFolder? folder) => DataFile(
  savedOn: file.savedOn,
  foods: file.foods,
  weights: file.weights,
  products: file.products,
  folders: [?folder],
  recipes: [for (final it in file.recipes) it.into(folder?.id)],
);

bool _haveSamePlaces(Map<String, Place> a, Map<String, Place> b) =>
    a.length == b.length &&
    a.entries.every((it) {
      final (:id, :name, :isNew) = it.value;
      final its = b[it.key];
      return its != null &&
          its.name == name &&
          its.isNew == isNew &&
          // A new row gets another id each time.
          (isNew || its.id == id);
    });

/// Which recipes to send to somebody: certain ones, or all in one folder.
sealed class Picked {
  const Picked();
}

final class PickedRecipes extends Picked {
  const PickedRecipes(this.ids);

  final Set<String> ids;
}

final class PickedFolder extends Picked {
  const PickedFolder(this.id);

  final String id;
}

/// Takes the recipes and foods out of the store and adds those of a file.
/// All throw a StoreException.
final class DataFileStore {
  const DataFileStore(this._store);

  final AppDatabase _store;

  /// The numbers of [readAll].
  Future<DataCounts> count() async {
    final rows = await _store.select('''
SELECT (SELECT COUNT(*) FROM recipe
    WHERE kind = 'saved' AND deleted_at IS NULL) AS recipes,
  (SELECT COUNT(*) FROM food WHERE deleted_at IS NULL) AS foods,
  (SELECT COUNT(*) FROM product WHERE deleted_at IS NULL) AS products,
  (SELECT COUNT(*) FROM folder WHERE deleted_at IS NULL) AS folders,
  (SELECT COUNT(*) FROM pot WHERE deleted_at IS NULL) AS pots,
  (SELECT COUNT(*) FROM day_entry WHERE deleted_at IS NULL) AS eaten''');
    return (
      recipes: rows.single['recipes']! as int,
      foods: rows.single['foods']! as int,
      products: rows.single['products']! as int,
      folders: rows.single['folders']! as int,
      pots: rows.single['pots']! as int,
      eaten: rows.single['eaten']! as int,
      weights: (await _readWeights(_store.select)).length,
    );
  }

  /// Everything that is not in the bin. Neither the unfinished meal nor changes
  /// of a recipe that nobody has kept yet.
  ///
  /// It writes nothing, as [readPicked].
  Future<DataFile> readAll({required DateTime today}) =>
      _store.write((change) async {
        final select = change.select;
        final (:pots, :removed) = await _readPots(select);
        return DataFile(
          savedOn: DateTime.utc(today.year, today.month, today.day),
          foods: await _readFoods(select),
          recipes: await _readRecipes(select),
          weights: await _readWeights(select),
          products: await _readProducts(select),
          folders: await _readFolders(select),
          pots: pots,
          removedPots: removed,
          eaten: await _readEaten(select),
        );
      });

  /// Only what is [picked], for somebody else: the recipes with the own foods and
  /// scanned packages in them, and the user's weights of these. Recipes that are
  /// gone are left out. Nothing says where a recipe came from, and the name of a
  /// folder goes along only if that folder was picked.
  ///
  /// It writes nothing. It is one transaction so that all is read as it was at
  /// one moment.
  Future<DataFile> readPicked(Picked picked, {required DateTime today}) =>
      _store.write((change) async {
        final select = change.select;
        final folders = [
          if (picked is PickedFolder)
            for (final it in await _readFolders(select))
              if (it.id == picked.id) it,
        ];
        final recipes = [
          ...switch (picked) {
            PickedFolder() when folders.isEmpty => const <FileRecipe>[],
            PickedFolder(:final id) => await _readRecipes(
              select,
              where: 'r.folder_id = ?',
              arguments: [id],
            ),
            PickedRecipes(:final ids) => [
              // SQLite takes 999 arguments at most on old phones.
              for (final some in _parts(ids.toList(), 500))
                ...await _readRecipes(
                  select,
                  where: 'r.id IN (${List.filled(some.length, '?').join(',')})',
                  arguments: some,
                ),
            ],
          }.map((it) => it.toSend(hasFolder: picked is PickedFolder)),
        ]..sort((a, b) => a.id.compareTo(b.id));
        return _withOnly(
          recipes,
          DataFile(
            savedOn: DateTime.utc(today.year, today.month, today.day),
            folders: folders,
            recipes: recipes,
            foods: [for (final it in await _readFoods(select)) it.toSend()],
            weights: await _readWeights(select),
            products: [
              for (final it in await _readProducts(select)) it.toSend(),
            ],
          ),
        );
      });

  /// Adds what the phone does not have yet: all of it or, if that fails,
  /// nothing. No row that is there is touched, not even one in the bin.
  ///
  /// Something is known if the phone has the same under the same id, or the
  /// same under another id that nothing else in the file stands for. So a file
  /// that is read again finds the copies it has made before.
  Future<AddedData> add(DataFile file) => _store.write(
    (change) async => (await _addAll(_Rows(change, file), file)).counted,
  );

  /// What [keep] would do with a file from somebody now, worked out by the same
  /// code. It writes nothing. [into] is the folder that the user has chosen, or
  /// null for that of the file. [hasCutNames] is only passed on.
  Future<ReceivedFile> look(
    DataFile file, {
    IntoFolder? into,
    bool hasCutNames = false,
  }) => _store.write(
    (change) => _look(_Rows.readOnly(change), file, into, hasCutNames),
  );

  /// Adds a file only if exactly that comes of it what somebody was [shown], as
  /// [add] does. Otherwise nothing is written, and the answer, which is not
  /// [ReceivedFile.isKept], is what would come of it now.
  Future<ReceivedFile> keep(ReceivedFile shown) => _store.write((change) async {
    final now = await _look(
      _Rows.readOnly(change),
      shown.whole,
      shown.into,
      shown.hasCutNames,
    );
    if (!now._saysTheSameAs(shown)) return now;
    return ReceivedFile._(
      whole: now.whole,
      into: now.into,
      isBackup: now.isBackup,
      toAdd: now.toAdd,
      fate: await _addAll(
        _Rows(change, shown.whole),
        now.toAdd,
        isFromSomebody: !now.isBackup,
      ),
      known: now.known,
      hasCutNames: now.hasCutNames,
      isKept: true,
    );
  });

  static Future<ReceivedFile> _look(
    _Rows rows,
    DataFile whole,
    IntoFolder? into,
    bool hasCutNames,
  ) async {
    final isBackup = isMadeToTakeAlong(whole);
    final known = <String, Place>{};
    var file = into == null || isBackup ? whole : _into(whole, into.folder);
    while (true) {
      final fate = await _addAll(rows, file, isFromSomebody: !isBackup);
      final here = {
        for (final MapEntry(:key, :value) in fate.recipes.entries)
          if (!value.isNew) key: value,
      };
      // What somebody has already needs none of its foods again, nor a folder.
      // The second round finds no more of them: all that are the same as one
      // here were found in the first, also if the file has it a thousand times.
      if (isBackup || here.isEmpty) {
        return ReceivedFile._(
          whole: whole,
          into: into,
          isBackup: isBackup,
          toAdd: file,
          fate: fate,
          known: isBackup ? here : known,
          hasCutNames: hasCutNames,
        );
      }
      known.addAll(here);
      file = _withOnly([
        for (final it in file.recipes)
          if (!here.containsKey(it.id)) it,
      ], file);
    }
  }

  /// [isFromSomebody]: several recipes of the file can be the same one here. In
  /// a file to take along each stands for itself, as the user made it.
  static Future<FileFate> _addAll(
    _Rows rows,
    DataFile file, {
    bool isFromSomebody = false,
  }) async {
    final scanned = {
      for (final it in await _readProducts(rows.select)) it.barcode,
    };
    final products = await _addProducts(rows, file.products);
    // What is here is read before foods are written and is told of the new
    // products, so that it is the same whether rows are written or not.
    final added = {
      for (final MapEntry(:key, :value) in products.entries)
        if (value == Fate.added) key,
    };
    final foodsHere = await _readFoods(rows.select, added: added);
    final recipesHere = await _readRecipes(rows.select, added: added);
    final folders = await _addFolders(rows, file.folders);
    final foods = await _addFoods(rows, file, foodsHere, scanned);
    final recipes = await _addRecipes(rows, file.recipes, recipesHere, foods, {
      for (final MapEntry(:key, :value) in folders.entries) key: value.id,
    }, isShared: isFromSomebody);
    final weights = await _addWeights(rows, file.weights, foods);
    final days = await _addDays(rows, file, foods, recipes.fates);
    return FileFate(
      recipes: recipes.fates,
      foods: foods.fates,
      products: products,
      weights: weights,
      folders: folders,
      pots: days.pots,
      eaten: days.eaten,
      filledPots: days.filled,
      hasNumbered: foods.names.hasNumbered || recipes.names.hasNumbered,
      barcodes: foods.barcodes,
    );
  }

  /// One package is one row on every phone, so what this phone has of it counts
  /// here, whatever the file says.
  static Future<Map<String, Fate>> _addProducts(
    _Rows change,
    List<FileProduct> products,
  ) async {
    final taken = await _takenIds(change, SyncedTable.product);
    final values = _Values();
    final here = {
      for (final it in await _readProducts(change.select)) it.key: it,
    };
    final fates = <String, Fate>{};
    for (final it in products) {
      if (!taken.add(it.key)) {
        final mine = here[it.key];
        final isSame =
            mine != null &&
            mine.name == it.name &&
            _canBeFor(mine.isPer100Millilitres, it.isPer100Millilitres) &&
            values.areSame(mine.nutrients, it.nutrients);
        fates[it.key] = isSame ? Fate.known : Fate.kept;
        continue;
      }
      await change.insert(SyncedTable.product, {
        'barcode': it.barcode,
        'name': it.name,
        'source': it.source,
        'fetched_at': it.fetchedAt,
        'nutrients': it.nutrients,
        'values_per': it.valuesPer,
      });
      fates[it.key] = Fate.added;
    }
    return fates;
  }

  static Future<List<FileProduct>> _readProducts(Select select) async => [
    for (final row in await select(
      'SELECT * FROM product WHERE deleted_at IS NULL ORDER BY id',
    ))
      FileProduct(
        barcode: row['barcode']! as String,
        name: nameForFile(row['name']! as String),
        source: row['source']! as String,
        // It is as wrong as the phone's clock was.
        fetchedAt: (row['fetched_at']! as int).clamp(0, lastMoment),
        nutrients: row['nutrients']! as String,
        valuesPer: row['values_per'] as String?,
      ),
  ];

  /// A folder is known if the phone has it under the same id, whatever it is
  /// called there, or else one with the same name. No folder stands for two of
  /// the file, also if somebody gave it the name of another one.
  static Future<Map<String, Place>> _addFolders(
    _Rows change,
    List<FileFolder> folders,
  ) async {
    final here = await _readFolders(change.select);
    final names = {for (final it in here) it.id: it.name};
    final inFile = {for (final it in folders) it.id};
    final byName = <String, List<String>>{};
    for (final it in here) {
      if (!inFile.contains(it.id)) {
        (byName[plainName(it.name)] ??= []).add(it.id);
      }
    }
    final taken = {
      ...await _takenIds(change, SyncedTable.folder),
      // A folder that nobody knows any more must not get its recipes.
      for (final row in await change.select(
        'SELECT DISTINCT folder_id FROM recipe WHERE folder_id IS NOT NULL',
      ))
        row['folder_id'],
    };
    final places = <String, Place>{};
    for (final it in folders) {
      final named = byName[plainName(it.name)] ?? [];
      final known = names.containsKey(it.id)
          ? it.id
          : named.isEmpty
          ? null
          : named.removeAt(0);
      final place = known ?? (taken.contains(it.id) ? newId() : it.id);
      places[it.id] = (
        id: place,
        name: names[known] ?? it.name,
        isNew: known == null,
      );
      if (known != null) continue;
      await change.insertWhole(SyncedTable.folder, place, {'name': it.name});
    }
    return places;
  }

  static Future<List<FileFolder>> _readFolders(Select select) async => [
    for (final row in await select(
      'SELECT id, name FROM folder WHERE deleted_at IS NULL ORDER BY id',
    ))
      FileFolder(
        id: row['id']! as String,
        name: nameForFile(row['name']! as String),
      ),
  ];

  /// A weight that the phone has already counts here, whatever the file says,
  /// and so does that one was taken away here.
  static Future<Map<String, Fate>> _addWeights(
    _Rows change,
    List<FileWeight> weights,
    _Foods foods,
  ) async {
    final taken = await _takenIds(change, SyncedTable.unitWeight);
    final here = {
      for (final row in await change.select(
        'SELECT id, grams FROM unit_weight WHERE deleted_at IS NULL',
      ))
        row['id']: row['grams'],
    };
    final fates = <String, Fate>{};
    for (final it in weights) {
      final columns = {
        'unit': it.unit.name,
        'food_source': it.source,
        'food_key': it.source == _own ? foods.places[it.key]!.id : it.key,
      };
      final id = SyncedTable.unitWeight.naturalId(columns);
      if (!taken.add(id)) {
        fates[it.code] = here[id] == it.grams ? Fate.known : Fate.kept;
        continue;
      }
      await change.insert(SyncedTable.unitWeight, {
        ...columns,
        'grams': it.grams,
      });
      fates[it.code] = Fate.added;
    }
    return fates;
  }

  /// Without those of own foods and products that are in the bin or gone.
  static Future<List<FileWeight>> _readWeights(Select select) async => [
    for (final row in await select('''
SELECT unit, food_source, food_key, grams FROM unit_weight
  WHERE deleted_at IS NULL AND (food_source = 'basic' OR food_source = '$_own'
    AND food_key IN (SELECT id FROM food WHERE deleted_at IS NULL)
    OR food_source = '${Product.sourceName}'
    AND food_key IN (SELECT id FROM product WHERE deleted_at IS NULL))
  ORDER BY id'''))
      if (KitchenUnit.named(row['unit']! as String) case final unit?)
        FileWeight(
          unit: unit,
          source: row['food_source']! as String,
          key: row['food_key']! as String,
          grams: (row['grams']! as num).toDouble(),
        ),
  ];

  /// A food keeps its barcode only if the phone knows nothing of that package:
  /// neither an own food nor one of the products [scanned] here before. What a
  /// scan finds and "Eaten before" offers here stays the same.
  static Future<_Foods> _addFoods(
    _Rows change,
    DataFile file,
    List<FileFood> here,
    Set<String> scanned,
  ) async {
    final taken = await _takenIds(change, SyncedTable.food);
    final values = _Values();
    final parts = await _ownParts(change);
    final comingParts = {
      for (final recipe in file.recipes)
        for (final it in recipe.ingredients)
          if (it.source == _own) (it.key, it.name),
    };
    final numbers = _Numbers(
      here: {...taken, ...parts.keys},
      coming: {
        for (final it in file.foods) it.id,
        for (final (key, _) in comingParts) key,
      },
      names: [
        ...await _allNames(change, SyncedTable.food),
        for (final its in parts.values) ...{for (final it in its) it.name},
        for (final it in file.foods) it.name,
        for (final (_, name) in comingParts) name,
      ],
    );
    final result = _Foods(
      here: {for (final it in here) it.id: it},
      taken: taken,
      values: values,
      numbers: numbers,
      names: _Names(
        numbers,
        here: here.map((it) => it.name),
        coming: file.foods.map((it) => it.name),
      ),
    );
    final barcodes = {...scanned, for (final it in here) ?it.barcode};
    // One in the bin keeps its barcode for when it comes back, except from the
    // very same food.
    final inBin =
        <String, List<({String id, String name, String nutrients})>>{};
    for (final row in await change.select(
      'SELECT id, name, barcode, nutrients FROM food '
      'WHERE deleted_at IS NOT NULL AND barcode IS NOT NULL',
    )) {
      (inBin[row['barcode']! as String] ??= []).add((
        id: row['id']! as String,
        name: nameForFile(row['name']! as String),
        nutrients: row['nutrients']! as String,
      ));
    }
    bool isFreeFor(FileFood it, String barcode) =>
        !barcodes.contains(barcode) &&
        (inBin[barcode] ?? const []).every(
          (mine) =>
              mine.id == it.id &&
              mine.name == it.name &&
              values.areSame(mine.nutrients, it.nutrients),
        );
    final inFile = <String>{};
    final shared = {
      for (final it in file.foods)
        if (it.barcode case final code? when !inFile.add(code)) code,
    };
    final known = _pair(
      file.foods,
      here,
      numbers: numbers,
      idOf: (it) => it.id,
      nameOf: (it) => it.name,
      contentOf: (it) => '${values.numberOf(it.nutrients)}',
      // One of them can have lost its barcode, because another food stands for
      // the package by now.
      fits: (inFile, here) =>
          _canBeFor(inFile.isPer100Millilitres, here.isPer100Millilitres) &&
          (inFile.barcode == here.barcode ||
              (inFile.barcode == null || here.barcode == null) &&
                  (inFile.id == here.id ||
                      barcodes.contains(inFile.barcode) ||
                      inBin.containsKey(inFile.barcode) ||
                      shared.contains(inFile.barcode))),
    );
    final missing = <FileFood>[];
    for (final it in file.foods) {
      final own = known[it.id];
      if (own == null) missing.add(it);
      final name = own?.name ?? result.names.free(it.name);
      // An ingredient keeps the id of its food when that is gone. Another food
      // under this id would take it over.
      final isFree =
          !taken.contains(it.id) &&
          (parts[it.id] ?? const []).every(
            (part) =>
                part.name == name &&
                values.areSame(part.nutrients, it.nutrients),
          );
      result.places[it.id] = (
        id: own?.id ?? (isFree ? it.id : newId()),
        nameInFile: it.name,
        name: name,
        isNew: own == null,
      );
    }
    // Of several for one package only one can stand for it here: the one that a
    // scan finds on the phone the file comes from, which is the first by name
    // (`OwnFoods.withBarcode`).
    final missingById = {for (final it in missing) it.id: it};
    final standsFor = <String, String>{};
    for (final (_, _, food) in [
      for (final it in missing) (plainName(it.name), it.name, it.id),
    ]..sort(compareNamed)) {
      final it = missingById[food]!;
      final barcode = it.barcode;
      if (barcode != null && isFreeFor(it, barcode)) {
        standsFor[barcode] ??= food;
      }
    }
    result.barcodes.addAll({
      for (final MapEntry(:key, :value) in standsFor.entries) value: key,
    });
    for (final it in missing) {
      final place = result.places[it.id]!;
      await change.insertWhole(SyncedTable.food, place.id, {
        'name': place.name,
        'barcode': result.barcodes[it.id],
        'copied_from_source': it.copiedFromSource,
        'copied_from_key': it.copiedFromSource == _own
            ? result.places[it.copiedFromKey]?.id ?? it.copiedFromKey
            : it.copiedFromKey,
        'nutrients': it.nutrients,
        'values_per': it.valuesPer,
      });
    }
    return result;
  }

  static Future<({Map<String, Place> fates, _Names names})> _addRecipes(
    _Rows change,
    List<FileRecipe> recipes,
    List<FileRecipe> here,
    _Foods foods,
    Map<String, String> folders, {
    required bool isShared,
  }) async {
    final taken = await _takenIds(change, SyncedTable.recipe);
    final numbers = _Numbers(
      here: taken,
      coming: {for (final it in recipes) it.id},
      names: [
        ...await _allNames(change, SyncedTable.recipe),
        for (final it in recipes) it.name,
      ],
    );
    final names = _Names(
      numbers,
      here: here.map((it) => it.name),
      coming: recipes.map((it) => it.name),
    );
    final known = _pair(
      recipes,
      here,
      numbers: numbers,
      idOf: (it) => it.id,
      nameOf: (it) => it.name,
      contentOf: foods.contentOf,
      fits: foods.haveSameNames,
      isShared: isShared,
    );
    final ids = {
      for (final it in recipes)
        it.id: known[it.id]?.id ?? (taken.contains(it.id) ? newId() : it.id),
    };
    final fates = <String, Place>{};
    for (final it in recipes) {
      final own = known[it.id];
      final name = own?.name ?? names.free(it.name);
      fates[it.id] = (id: ids[it.id]!, name: name, isNew: own == null);
      if (own != null) continue;
      await change.insertWhole(
        SyncedTable.recipe,
        ids[it.id]!,
        {
          'kind': 'saved',
          'origin_id': ids[it.originId] ?? it.originId,
          'name': name,
          'portions': it.portions,
          'meals_per_day': it.mealsPerDay,
          'finished_weight_g': it.finishedGrams,
          'folder_id': folders[it.folderId],
          'note': it.note,
        },
        partTable: SyncedTable.recipeIngredient,
        parts: [
          for (final (i, part) in it.ingredients.indexed)
            {
              'position': i,
              'food_source': part.source,
              ...foods.linkOf(part),
              'nutrients': part.nutrients,
              'amount': part.amount,
              'unit': part.unit?.name ?? 'g',
              'grams': part.grams,
            },
        ],
      );
    }
    return (fates: fates, names: names);
  }

  /// What was cooked and eaten (docs/DECISIONS.md, D-048). A pot, something taken
  /// out of it and something eaten are the same on every phone if they have the
  /// same id. What is here stays as it is, and what was removed here does not
  /// come back. A pot that is here gets what is missing: a portion that somebody
  /// took on the other phone is gone from it.
  static Future<
    ({Map<String, Fate> pots, Map<String, Fate> eaten, Set<String> filled})
  >
  _addDays(
    _Rows change,
    DataFile file,
    _Foods foods,
    Map<String, Place> recipes,
  ) async {
    final pots = <String, Fate>{};
    final eaten = <String, Fate>{};
    final filled = <String>{};
    if (file.pots.isEmpty && file.removedPots.isEmpty && file.eaten.isEmpty) {
      return (pots: pots, eaten: eaten, filled: filled);
    }
    final erased = {
      for (final row in await change.select('SELECT id FROM erased')) row['id'],
    };
    final potsHere = {
      for (final row in await change.select('SELECT id, deleted_at FROM pot'))
        row['id']: row['deleted_at'] == null,
    };
    final changesHere = {
      for (final row in await change.select(
        'SELECT id, deleted_at, changed_by FROM pot_change',
      ))
        row['id']: (
          isUsed: row['deleted_at'] == null,
          by: row['changed_by']! as String,
        ),
    };
    // Those that never write again.
    final copied = {
      for (final row in await change.select(
        'SELECT device_id FROM own_device WHERE is_retired = 1',
      ))
        row['device_id'],
    };
    // Also of what was eaten and removed.
    final changeOf = {
      for (final row in await change.select(
        'SELECT id, pot_change_id FROM day_entry '
        'WHERE pot_change_id IS NOT NULL',
      ))
        if (changesHere.containsKey(row['pot_change_id']))
          row['id']: row['pot_change_id'],
    };
    final linked = {...changeOf.values};
    final here = {for (final it in await _readEaten(change.select)) it.id: it};
    final rows = <CopiedRow>[];
    // By the id of the entry.
    final links = <String, String>{};

    final inFile = {for (final it in file.eaten) it.id: it};
    final taken = await _takenIds(change, SyncedTable.dayEntry);

    // What was eaten from a pot, for which the file has no portion that could be
    // taken over, or one of another size: [changed], whose place before or after
    // a count it gets then.
    void takeFor(FileEntry entry, {FileChange? changed, int? writer}) {
      final id = newId();
      links[entry.id] = id;
      if (potsHere[entry.sourceKey] ?? false) filled.add(entry.sourceKey!);
      rows.add((
        table: SyncedTable.potChange,
        id: id,
        writer: writer ?? _noPotWriter,
        values: {
          'pot_id': entry.sourceKey,
          'kind': PotChangeKind.eaten.name,
          'portions': entry.amount,
          'day': changed?.day ?? entry.day,
          'time': changed?.time ?? entry.time,
          'counted': null,
          'counted_at': null,
          'entry_id': entry.id,
        },
      ));
    }

    final devices = <int, String>{};
    // Beyond the writers of the file, which are fewer than its changes.
    var nextWriter = 1 << 32;
    for (final (:pot, :id, :changes) in [
      for (final it in file.pots) (pot: it, id: it.id, changes: it.changes),
      for (final it in file.removedPots)
        (pot: null, id: it.id, changes: it.changes),
    ]) {
      final isUsed = potsHere[id];
      final isErased = isUsed == null && erased.contains(id);
      if (pot != null) {
        pots[id] = switch (isUsed) {
          true => Fate.known,
          false => Fate.removed,
          null => isErased ? Fate.removed : Fate.added,
        };
        if (isUsed == null && !isErased) {
          rows.add((
            table: SyncedTable.pot,
            id: id,
            writer: _noPotWriter,
            values: _columnsOf(pot, foods, recipes),
          ));
        }
      } else if (isUsed == null && !isErased) {
        // It was never here.
        continue;
      }
      // Whoever wrote something that is here goes on as the same device, so that
      // this phone too knows what was gone when that person counted. Only with
      // what comes after it: numbers are given in one direction.
      final last = <int, int>{};
      for (final (i, it) in changes.indexed) {
        if (copied.contains(changesHere[it.id]?.by)) last[it.writer] = i;
      }
      final writers = <int, int>{};
      for (final MapEntry(key: writer, value: i) in last.entries) {
        writers[writer] = nextWriter;
        devices[nextWriter++] = changesHere[changes[i].id]!.by;
      }
      for (final (i, it) in changes.indexed) {
        final entry = it.entryId;
        // Of an erased pot only what now comes onto a day, for the next phone.
        if (isErased && (!inFile.containsKey(entry) || taken.contains(entry))) {
          continue;
        }
        final mine = changesHere[it.id];
        final entryHere = switch (here[entry]) {
          final mine?
              when mine.kind == DayEntryKind.pot && mine.sourceKey == id =>
            mine,
          _ => null,
        };
        if (mine != null || erased.contains(it.id)) {
          if (entry != null &&
              (mine?.isUsed ?? false) &&
              !changeOf.containsKey(entry) &&
              linked.add(it.id)) {
            links[entry] = it.id;
          }
          continue;
        }
        // This phone has its own portion for what was eaten, corrected on one of
        // the two, or taken back here.
        if (entry != null &&
            (changeOf.containsKey(entry) ||
                isUsed != null && erased.contains(entry))) {
          continue;
        }
        final writer = i > (last[it.writer] ?? i)
            ? writers[it.writer]!
            : it.writer;
        // It came without its portion, and was corrected here since. The time of
        // the portion says nothing of that: it can be another than that of the
        // entry, if a clock was changed.
        if (entryHere != null) {
          final theirs = inFile[entry];
          final isSameTime =
              theirs == null ||
              theirs.day == entryHere.day && theirs.time == entryHere.time;
          if (!isSameTime || entryHere.amount != it.portions) {
            if (_canBeTaken(entryHere)) {
              isSameTime
                  ? takeFor(entryHere, changed: it, writer: writer)
                  : takeFor(entryHere);
            }
            continue;
          }
        }
        if (entry != null) links[entry] = it.id;
        if (isUsed ?? false) filled.add(id);
        rows.add((
          table: SyncedTable.potChange,
          id: it.id,
          writer: writer,
          values: {
            'pot_id': id,
            'kind': it.kind.name,
            'portions': it.portions,
            'day': it.day,
            'time': it.time,
            'counted': it.counted,
            'counted_at': it.countedAt,
            'entry_id': entry,
          },
        ));
      }
    }
    final potsInFile = {
      for (final it in file.pots) it.id,
      for (final it in file.removedPots) it.id,
    };
    for (final it in file.eaten) {
      if (here[it.id] case final mine?) {
        eaten[it.id] = _isSameEntry(it, mine, foods.values)
            ? Fate.known
            : Fate.kept;
        continue;
      }
      if (taken.contains(it.id)) {
        eaten[it.id] = Fate.removed;
        continue;
      }
      eaten[it.id] = Fate.added;
      // The other phone knows nothing of the pot, not even what was taken out of
      // it. What was eaten is still known.
      if (!links.containsKey(it.id) &&
          !potsInFile.contains(it.sourceKey) &&
          potsHere.containsKey(it.sourceKey) &&
          _canBeTaken(it)) {
        takeFor(it);
      }
      rows.add((
        table: SyncedTable.dayEntry,
        id: it.id,
        writer: _noPotWriter,
        values: {
          'day': it.day,
          'time': it.time,
          'kind': it.kind.name,
          'source_key': switch (it.kind) {
            DayEntryKind.own => foods.places[it.sourceKey]?.id ?? it.sourceKey,
            DayEntryKind.recipe => recipes[it.sourceKey]?.id ?? it.sourceKey,
            _ => it.sourceKey,
          },
          'pot_change_id': links[it.id],
          'name': it.name,
          'amount': it.amount,
          'unit': it.unit,
          'grams': it.grams,
          'nutrients': it.nutrients,
          'whole_portions': it.wholePortions,
          'whole_grams': it.wholeGrams,
        },
      ));
    }
    await change.insertCopies(rows, devices: devices);
    // Entries that came earlier, when nothing was known of their portion.
    for (final MapEntry(key: entry, value: id) in links.entries) {
      if (changesHere.containsKey(id)) await change.linkPortion(id, entry);
      if (here[entry]?.kind != DayEntryKind.pot) continue;
      await change.update(SyncedTable.dayEntry, entry, {'pot_change_id': id});
    }
    return (pots: pots, eaten: eaten, filled: filled);
  }

  static bool _canBeTaken(FileEntry it) =>
      it.kind == DayEntryKind.pot &&
      it.unit == PotStore.portionUnit &&
      (it.amount ?? 0) > 0;

  /// Of the rows whose order says nothing about a pot. [FileChange.writer] is
  /// never below 0.
  static const _noPotWriter = -1;

  static Map<String, Object?> _columnsOf(
    FilePot pot,
    _Foods foods,
    Map<String, Place> recipes,
  ) => {
    'recipe_id': recipes[pot.recipeId]?.id ?? pot.recipeId,
    'name': pot.name,
    'cooked_on': pot.cookedOn,
    'portions': pot.portions,
    'meals_per_day': pot.mealsPerDay,
    'finished_weight_g': pot.finishedGrams,
    'ingredients': jsonEncode([
      for (final (i, it) in pot.ingredients.indexed)
        {...it.toRow(i), ...foods.linkOf(it)},
    ]),
  };

  /// Where its food, recipe or pot is now does not matter: that can have got
  /// another id on this phone. Nor whether a package is an own food here, which
  /// it is while the user has corrected it.
  static bool _isSameEntry(FileEntry a, FileEntry b, _Values values) =>
      a.day == b.day &&
      a.time == b.time &&
      (a.kind == b.kind || _isOwnFood(a.kind) && _isOwnFood(b.kind)) &&
      a.name == b.name &&
      a.amount == b.amount &&
      a.unit == b.unit &&
      a.grams == b.grams &&
      a.wholePortions == b.wholePortions &&
      a.wholeGrams == b.wholeGrams &&
      (a.nutrients == b.nutrients || values.areSame(a.nutrients, b.nutrients));

  static bool _isOwnFood(DayEntryKind kind) =>
      kind == DayEntryKind.own || kind == DayEntryKind.product;

  /// What was eaten on all days, in the order in which the days show it. In
  /// parts, so that the pages stay alive while they come over from Android.
  static Future<List<FileEntry>> _readEaten(Select select) async {
    final products = await _productIds(select);
    final corrections = await _deletedCorrections(select);
    final all = await _readInParts(select, '''
SELECT rowid AS row_no, id, day, time, kind, source_key, name, amount, unit,
    grams, nutrients, whole_portions, whole_grams, changed_at, change_no
  FROM day_entry WHERE deleted_at IS NULL''');
    int by(String column, Map<String, Object?> a, Map<String, Object?> b) =>
        (a[column]! as Comparable<Object?>).compareTo(b[column]);
    all.sort((a, b) {
      for (final it in ['day', 'time', 'changed_at', 'change_no', 'id']) {
        if (by(it, a, b) case final order when order != 0) return order;
      }
      return 0;
    });
    final entries = <FileEntry>[];
    for (final row in all) {
      var kind = DayEntryKind.values.byName(row['kind']! as String);
      var key = row['source_key'] as String?;
      if (kind.isFood) {
        final food = _foodInFile(kind.name, key!, products, corrections);
        kind = DayEntryKind.values.byName(food.source);
        key = food.key;
      }
      final amount = row['amount'] as num?;
      final unit = row['unit']! as String;
      final entered = Entered.ofStored(amount, unit);
      entries.add(
        FileEntry(
          id: row['id']! as String,
          day: row['day']! as String,
          time: row['time']! as String,
          kind: kind,
          sourceKey: key,
          name: nameForFile(row['name']! as String),
          amount: (entered?.count.number ?? amount)?.toDouble(),
          unit: unit,
          grams: (row['grams'] as num?)?.toDouble(),
          nutrients: row['nutrients']! as String,
          wholePortions: (row['whole_portions'] as num?)?.toDouble(),
          wholeGrams: (row['whole_grams'] as num?)?.toDouble(),
        ),
      );
    }
    return entries;
  }

  /// [sql] names its first column `row_no` and ends with a condition.
  static Future<List<Map<String, Object?>>> _readInParts(
    Select select,
    String sql,
  ) async {
    const some = 500;
    final all = <Map<String, Object?>>[];
    while (true) {
      final rows = await select(
        '$sql AND rowid > ? ORDER BY rowid LIMIT $some',
        [all.lastOrNull?['row_no'] ?? 0],
      );
      all.addAll(rows);
      if (rows.length < some) return all;
    }
  }

  static Future<({List<FilePot> pots, List<FileRemovedPot> removed})> _readPots(
    Select select,
  ) async {
    final products = await _productIds(select);
    final corrections = await _deletedCorrections(select);
    // What was eaten with a change, also if it was removed since. One in use
    // counts first, and it is one of this pot.
    final entries = <Object?, String>{};
    for (final row in await select('''
SELECT e.id, e.pot_change_id FROM day_entry e
  JOIN pot_change c ON c.id = e.pot_change_id
  WHERE e.kind = 'pot' AND e.source_key = c.pot_id AND c.kind = 'eaten'
  ORDER BY e.deleted_at IS NOT NULL, e.id''')) {
      entries.putIfAbsent(row['pot_change_id'], () => row['id']! as String);
    }
    final writers = <Object?, int>{};
    final changes = <Object?, List<FileChange>>{};
    for (final row in PotStore.lastFirst(
      await _readInParts(
        select,
        'SELECT rowid AS row_no, * FROM pot_change WHERE deleted_at IS NULL',
      ),
    ).reversed) {
      (changes[row['pot_id']] ??= []).add(
        FileChange(
          id: row['id']! as String,
          writer: writers[row['changed_by']] ??= writers.length,
          kind: PotChangeKind.values.byName(row['kind']! as String),
          portions: (row['portions']! as num).toDouble(),
          day: row['day']! as String,
          time: row['time']! as String,
          counted: (row['counted'] as num?)?.toDouble(),
          countedAt: (row['counted_at'] as int?)?.clamp(0, lastMoment),
          entryId: entries[row['id']],
        ),
      );
    }
    final rows = await select(
      'SELECT * FROM pot WHERE deleted_at IS NULL '
      'ORDER BY cooked_on, changed_at, change_no, id',
    );
    // In the bin or erased.
    final notInUse = {...changes.keys.cast<String>()}
      ..removeAll([for (final row in rows) row['id']]);
    final removed = [
      for (final id in notInUse.toList()..sort())
        FileRemovedPot(id: id, changes: changes[id]!),
    ];
    final pots = [
      for (final row in rows)
        FilePot(
          id: row['id']! as String,
          recipeId: row['recipe_id'] as String?,
          name: nameForFile(row['name']! as String),
          cookedOn: row['cooked_on']! as String,
          portions: (row['portions']! as num).toDouble(),
          mealsPerDay: row['meals_per_day'] as int?,
          finishedGrams: (row['finished_weight_g'] as num?)?.toDouble(),
          changes: changes[row['id']] ?? const [],
          ingredients: [
            for (final it in jsonDecode(row['ingredients']! as String) as List)
              if (it case final Map<String, Object?> it)
                _ingredientOf(it, products, corrections),
          ],
        ),
    ];
    return (pots: pots, removed: removed);
  }

  /// A row of `recipe_ingredient`, or one of the same in a pot.
  static FileIngredient _ingredientOf(
    Map<String, Object?> row,
    Set<Object?> products,
    Map<Object?, String> corrections,
  ) {
    final amount = row['amount'] as num?;
    final entered = Entered.ofStored(amount, row['unit']! as String);
    final food = _foodInFile(
      row['food_source'],
      row['food_key']! as String,
      products,
      corrections,
    );
    return FileIngredient(
      source: food.source,
      key: food.key,
      name: nameForFile(row['food_name']! as String),
      nutrients: row['nutrients']! as String,
      amount: (entered?.count.number ?? amount)?.toDouble(),
      unit: entered?.unit,
      grams: (row['grams']! as num).toDouble(),
    );
  }

  /// All ids that a new row can't have, also of what lies in the bin or was
  /// erased from there.
  static Future<Set<Object?>> _takenIds(
    _Rows change,
    SyncedTable table,
  ) async => {
    for (final row in await change.select(
      'SELECT id FROM ${table.sqlName} UNION SELECT id FROM erased',
    ))
      row['id'],
  };

  /// Also of what lies in the bin: it may be why something got its number. A
  /// draft has no name.
  static Future<List<String>> _allNames(
    _Rows change,
    SyncedTable table,
  ) async => [
    for (final row in await change.select(
      'SELECT name FROM ${table.sqlName} WHERE name IS NOT NULL',
    ))
      nameForFile(row['name']! as String),
  ];

  /// What the ingredients made of an own food have of it, by its id. Of all of
  /// them, also in the bin and in the open meal.
  static Future<Map<String, List<({String name, String nutrients})>>> _ownParts(
    _Rows change,
  ) async {
    final parts = <String, List<({String name, String nutrients})>>{};
    for (final row in await change.select(
      'SELECT DISTINCT food_key, food_name, nutrients FROM recipe_ingredient '
      "WHERE food_source = '$_own'",
    )) {
      (parts[row['food_key']! as String] ??= []).add((
        name: nameForFile(row['food_name']! as String),
        nutrients: row['nutrients']! as String,
      ));
    }
    return parts;
  }

  /// Of a product that is no longer among the [products] the file has the name
  /// and values that a recipe holds, and says what it says of an own food that is
  /// gone, as the first two versions did of every product (docs/DATA_FORMAT.md).
  ///
  /// The other way round, an ingredient made of a correction that lies in the
  /// bin is one of the corrected product, with the corrected values: they come
  /// from Open Food Facts, which wants to be named. `_erase` does the same for
  /// good when the correction goes.
  static ({String source, String key}) _foodInFile(
    Object? source,
    String key,
    Set<Object?> products,
    Map<Object?, String> corrections,
  ) {
    if (source == _own && products.contains(corrections[key])) {
      return (source: Product.sourceName, key: corrections[key]!);
    }
    return source == Product.sourceName && !products.contains(key)
        ? (source: _own, key: Product.keyInFile(key))
        : (source: source! as String, key: key);
  }

  /// The product that each own food in the bin was a correction of.
  static Future<Map<Object?, String>> _deletedCorrections(
    Select select,
  ) async => {
    for (final row in await select(
      'SELECT id, copied_from_key FROM food WHERE deleted_at IS NOT NULL '
      "AND copied_from_source = '${Product.sourceName}'",
    ))
      row['id']: row['copied_from_key']! as String,
  };

  static Future<Set<Object?>> _productIds(Select select) async => {
    for (final row in await select(
      'SELECT id FROM product WHERE deleted_at IS NULL',
    ))
      row['id'],
  };

  /// [added] are products that count as here already.
  static Future<List<FileFood>> _readFoods(
    Select select, {
    Set<String> added = const {},
  }) async {
    final products = {...await _productIds(select), ...added};
    // It can't refer to a product that is not in the file.
    String? copiedFrom(Map<String, Object?> row, String column) =>
        row['copied_from_source'] == Product.sourceName &&
            !products.contains(row['copied_from_key'])
        ? null
        : row[column] as String?;
    return [
      for (final row in await select(
        'SELECT * FROM food WHERE deleted_at IS NULL ORDER BY id',
      ))
        FileFood(
          id: row['id']! as String,
          name: nameForFile(row['name']! as String),
          nutrients: row['nutrients']! as String,
          barcode: row['barcode'] as String?,
          copiedFromSource: copiedFrom(row, 'copied_from_source'),
          copiedFromKey: copiedFrom(row, 'copied_from_key'),
          valuesPer: row['values_per'] as String?,
        ),
    ];
  }

  static Future<List<FileRecipe>> _readRecipes(
    Select select, {
    String where = '1',
    List<Object?> arguments = const [],
    Set<String> added = const {},
  }) async {
    final saved = "r.kind = 'saved' AND r.deleted_at IS NULL AND $where";
    final recipes = await select('''
SELECT r.id, r.name, r.origin_id, r.portions, r.meals_per_day,
    r.finished_weight_g, r.note, f.id AS folder_id
  FROM recipe r LEFT JOIN folder f
    ON f.id = r.folder_id AND f.deleted_at IS NULL
  WHERE $saved ORDER BY r.id''', arguments);
    final products = {...await _productIds(select), ...added};
    final corrections = await _deletedCorrections(select);
    final ingredients = <Object?, List<FileIngredient>>{};
    for (final row in await select('''
SELECT i.recipe_id, i.food_source, i.food_key, i.food_name, i.nutrients,
    i.amount, i.unit, i.grams
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE $saved AND i.deleted_at IS NULL
  ORDER BY i.recipe_id, i.position, i.id''', arguments)) {
      (ingredients[row['recipe_id']] ??= []).add(
        _ingredientOf(row, products, corrections),
      );
    }
    return [
      for (final row in recipes)
        FileRecipe(
          id: row['id']! as String,
          name: nameForFile(row['name'] as String? ?? ''),
          originId: row['origin_id'] as String?,
          folderId: row['folder_id'] as String?,
          portions: (row['portions']! as num).toDouble(),
          mealsPerDay: row['meals_per_day'] as int?,
          finishedGrams: (row['finished_weight_g'] as num?)?.toDouble(),
          note: tidyNote(row['note'] as String? ?? ''),
          ingredients: ingredients[row['id']] ?? const [],
        ),
    ];
  }
}

const _own = 'own';

/// Whether the same numbers can be for the same amount: nobody says that one is
/// for 100 g and the other for 100 ml.
bool _canBeFor(bool? a, bool? b) => a == null || b == null || a == b;

/// What the reading of a file does with the tables. Read-only, it leaves out
/// what it would write.
final class _Rows {
  /// Nobody has written here what comes out of a [file], and only the day is
  /// known on which that was saved.
  _Rows(this._change, DataFile file)
    : _savedAt = file.savedOn.millisecondsSinceEpoch;
  const _Rows.readOnly(this._change) : _savedAt = null;

  final Change _change;
  final int? _savedAt;
  bool get _isReadOnly => _savedAt == null;

  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) => _change.select(sql, arguments);

  Future<void> insert(SyncedTable table, Map<String, Object?> values) async {
    if (!_isReadOnly) await _change.insert(table, values, savedAt: _savedAt);
  }

  Future<void> insertCopies(
    List<CopiedRow> rows, {
    required Map<int, String> devices,
  }) async {
    final savedAt = _savedAt;
    if (savedAt == null || rows.isEmpty) return;
    await _change.insertCopies(rows, devices: devices, savedAt: savedAt);
  }

  Future<void> linkPortion(String id, String entryId) async {
    if (!_isReadOnly) await _change.linkPortion(id, entryId);
  }

  Future<void> update(
    SyncedTable table,
    String id,
    Map<String, Object?> values,
  ) async {
    if (!_isReadOnly) {
      await _change.update(table, id, values, savedAt: _savedAt);
    }
  }

  Future<void> insertWhole(
    SyncedTable table,
    String id,
    Map<String, Object?> values, {
    SyncedTable? partTable,
    List<Map<String, Object?>> parts = const [],
  }) async {
    if (_isReadOnly) return;
    await _change.insertWhole(
      table,
      id,
      values,
      partTable: partTable,
      parts: parts,
      savedAt: _savedAt,
    );
  }
}

Iterable<List<T>> _parts<T>(List<T> all, int size) sync* {
  for (var i = 0; i < all.length; i += size) {
    yield all.sublist(i, math.min(i + size, all.length));
  }
}

/// What of each thing somebody else gets.
extension on FileRecipe {
  FileRecipe toSend({required bool hasFolder}) => FileRecipe(
    id: id,
    name: name,
    portions: portions,
    mealsPerDay: mealsPerDay,
    finishedGrams: finishedGrams,
    folderId: hasFolder ? folderId : null,
    note: note,
    ingredients: ingredients,
  );

  FileRecipe into(String? folderId) => FileRecipe(
    id: id,
    name: name,
    portions: portions,
    mealsPerDay: mealsPerDay,
    finishedGrams: finishedGrams,
    originId: originId,
    folderId: folderId,
    note: note,
    ingredients: ingredients,
  );
}

extension on FileFood {
  /// That it was copied from another own food says nothing to anybody else. A
  /// basic food knows its pieces and spoons, and a product has to be credited.
  FileFood toSend() {
    final isOwn = copiedFromSource == _own;
    return FileFood(
      id: id,
      name: name,
      nutrients: nutrients,
      barcode: barcode,
      copiedFromSource: isOwn ? null : copiedFromSource,
      copiedFromKey: isOwn ? null : copiedFromKey,
      valuesPer: valuesPer,
    );
  }
}

extension on FileProduct {
  /// The month tells how old the values are. The day and time would tell when
  /// the user stood in the kitchen with it.
  FileProduct toSend() {
    final at = DateTime.fromMillisecondsSinceEpoch(fetchedAt, isUtc: true);
    return FileProduct(
      barcode: barcode,
      name: name,
      source: source,
      fetchedAt: DateTime.utc(at.year, at.month).millisecondsSinceEpoch,
      nutrients: nutrients,
      valuesPer: valuesPer,
    );
  }
}

/// Where the own foods of the file are now.
final class _Foods {
  _Foods({
    required this.here,
    required this.taken,
    required this.values,
    required this.numbers,
    required this.names,
  });

  /// Those of the phone that are not in the bin.
  final Map<String, FileFood> here;
  final Set<Object?> taken;
  final _Values values;
  final _Numbers numbers;
  final _Names names;

  /// By their id in the file.
  final places =
      <String, ({String id, String nameInFile, String name, bool isNew})>{};
  final _gone = <String, String>{};

  /// Of those that stand for a package here from now on.
  final barcodes = <String, String>{};

  Map<String, Place> get fates => {
    for (final MapEntry(:key, :value) in places.entries)
      key: (id: value.id, name: value.name, isNew: value.isNew),
  };

  /// The food that [part] is made of on this phone, and its name.
  Map<String, Object?> linkOf(FileIngredient part) {
    if (part.source != _own) {
      return {'food_key': part.key, 'food_name': part.name};
    }
    if (places[part.key] case final place?) {
      return {
        'food_key': place.id,
        'food_name': part.name == place.nameInFile ? place.name : part.name,
      };
    }
    // The food was deleted before the file was made. If this phone knows
    // another one under its id, a change of that one must not reach the recipe.
    final mine = here[part.key];
    final isFree =
        !taken.contains(part.key) ||
        (mine != null &&
            mine.name == part.name &&
            values.areSame(mine.nutrients, part.nutrients));
    return {
      'food_key': isFree ? part.key : _gone[part.key] ??= newId(),
      'food_name': part.name,
    };
  }

  /// All of a recipe but its name and its folder: a recipe that is here stays
  /// where it is. Of an own food that is only the beginning of the name: it may
  /// have a number on one phone, and another id. The same of a product: its
  /// correction can be an own food in one and gone in the other.
  String contentOf(FileRecipe it) => jsonEncode([
    // -0.0 is 0.
    it.portions + 0.0,
    it.mealsPerDay,
    it.finishedGrams,
    it.note,
    for (final part in it.ingredients)
      [
        if (part.source case _own || Product.sourceName) ...[
          _own,
          _rootOf(part.name),
        ] else ...[
          part.source,
          part.key,
          part.name,
        ],
        part.grams + 0.0,
        part.amount == null ? null : part.amount! + 0.0,
        part.unit?.name,
        values.numberOf(part.nutrients),
      ],
  ]);

  /// Whether the own foods and products have the same names in both, which are
  /// the same otherwise, and no product is another one.
  bool haveSameNames(FileRecipe inFile, FileRecipe here) =>
      inFile.ingredients.indexed.every((it) {
        final (i, part) = it;
        final other = here.ingredients[i];
        final product = _productOf(part);
        final otherProduct = _productOf(other);
        if (product != null && otherProduct != null) {
          return product == otherProduct && part.name == other.name;
        }
        return part.name == other.name ||
            (numbers.mayDiffer(part.key, other.key) &&
                numbers.areRelated(part.name, other.name));
      });

  /// Also of one from a file of the first two versions.
  static String? _productOf(FileIngredient it) => switch (it.source) {
    Product.sourceName => Product.keyInFile(it.key),
    _own when Product.isKeyInFile(it.key) => it.key,
    _ => null,
  };
}

/// Numbers the values of foods, the same number for the same values. A value
/// that is not there is unknown, like one that says so.
final class _Values {
  final _byText = <String, int>{};
  final _byContent = <String, int>{};

  int numberOf(String nutrients) => _byText[nutrients] ??= () {
    final all = decodeNutrients(nutrients);
    final content = jsonEncode([
      for (final code in all.keys.toList()..sort())
        if (all[code]! case final it when it != NutrientValue.unknown)
          [code, it.kind.name, (it.amount ?? 0) + 0.0],
    ]);
    return _byContent[content] ??= _byContent.length;
  }();

  bool areSame(String a, String b) => numberOf(a) == numberOf(b);
}

/// Tells a number such as " (2)" that the app may have put behind a name from
/// one that the user typed, for example "Cola (500)".
///
/// The app counts from 2 and takes the first number that is free. So there are
/// never fewer things with the name than the number says. And when it gives a
/// number to something from a file, that keeps its id or, if the phone has the
/// id already, gets a new one.
final class _Numbers {
  /// All ids on the phone and in the file, and all [names] of both, as often as
  /// they are there.
  _Numbers({
    required this._here,
    required this._coming,
    required List<String> names,
  }) {
    for (final name in names) {
      for (final it in {
        plainName(_short(name)),
        if (_split(name) case (final bare, _)?) plainName(bare),
      }) {
        _count[it] = (_count[it] ?? 0) + 1;
      }
    }
  }

  final Set<Object?> _here;
  final Set<String> _coming;
  final _count = <String, int>{};

  bool isHere(String idInFile) => _here.contains(idInFile);
  bool isComing(String idHere) => _coming.contains(idHere);

  /// Whether the one can be a copy of the other that got a number.
  bool mayDiffer(String idInFile, String idHere) =>
      idInFile == idHere || isHere(idInFile) || isComing(idHere);

  /// [name] without its number, or null if the app can't have given that.
  String? bareOf(String name) => switch (_split(name)) {
    (final bare, final number)?
        when number >= 2 && number <= (_count[plainName(bare)] ?? 0) =>
      bare,
    _ => null,
  };

  /// Whether [a] and [b] are the same but for a number from the app.
  bool areRelated(String a, String b) {
    if (a == b) return true;
    final bareA = bareOf(a);
    final bareB = bareOf(b);
    return (bareA != null && (bareA == bareB || bareA == _short(b))) ||
        (bareB != null && bareB == _short(a));
  }
}

/// Gives a number to what comes with a name that something else has already.
final class _Names {
  _Names(
    this._numbers, {
    required Iterable<String> here,
    required Iterable<String> coming,
  }) : _here = {for (final name in here) plainName(name)},
       _coming = {for (final name in coming) plainName(name)};

  final _Numbers _numbers;
  final Set<String> _here;
  final Set<String> _coming;
  final _given = <String>{};
  final _next = <String, int>{};
  var hasNumbered = false;

  String free(String name) {
    if (!_here.contains(plainName(name))) return name;
    hasNumbered = true;
    final bare = _numbers.bareOf(name) ?? _short(name);
    final plainBare = plainName(bare);
    for (var i = _next[plainBare] ?? 2; ; i++) {
      final other = '$bare ($i)';
      final plain = plainName(other);
      if (!_here.contains(plain) &&
          !_coming.contains(plain) &&
          _given.add(plain)) {
        _next[plainBare] = i + 1;
        return other;
      }
    }
  }
}

final _number = RegExp(r' \(([1-9][0-9]{0,8})\)$');

/// What stands before the number, as [_short] leaves it, and the number.
(String, int)? _split(String name) {
  final match = _number.firstMatch(name);
  if (match == null) return null;
  final bare = name.substring(0, match.start);
  return hasVisible(bare) ? (_short(bare), int.parse(match[1]!)) : null;
}

/// Leaves room for the longest number, always the same, so that a numbered name
/// can be told to come from the whole one.
String _short(String name) => nameForFile(name, most: longestName - 12);

/// The same for all names that [_Numbers.areRelated] may find related: [name]
/// without all numbers at its end. It goes over the name once, however many
/// there are.
String _rootOf(String name) {
  final shown = firstVisible(name);
  var end = name.length;
  while (true) {
    final start = _numberBefore(name, end);
    if (start == null || start < shown) break;
    end = start;
  }
  return name.substring(0, math.min(end, 1000));
}

/// Where a number as in [_number] begins that ends at [end].
int? _numberBefore(String name, int end) {
  if (end < 4 || name[end - 1] != ')') return null;
  var i = end - 2;
  while (i >= 0 && end - 2 - i < 9 && _isDigit(name.codeUnitAt(i))) {
    i--;
  }
  final hasNumber = i < end - 2 && name[i + 1] != '0';
  return hasNumber && i >= 1 && name[i] == '(' && name[i - 1] == ' '
      ? i - 1
      : null;
}

bool _isDigit(int letter) => letter >= 0x30 && letter <= 0x39;

/// For each of [file] the one of [here] that is the same, by the id in the
/// file. None of [here] stands for two of them, unless that [isShared]. The same
/// is what has the same [contentOf], [fits], and has the same name but for a
/// number that the app may have given.
Map<String, T> _pair<T>(
  List<T> file,
  List<T> here, {
  required _Numbers numbers,
  required String Function(T it) idOf,
  required String Function(T it) nameOf,
  required String Function(T it) contentOf,
  required bool Function(T inFile, T here) fits,
  bool isShared = false,
}) {
  final byId = {for (final it in here) idOf(it): it};
  final pairs = <String, T>{};
  final used = <String>{};
  void pair(T it, T other) {
    pairs[idOf(it)] = other;
    if (!isShared) used.add(idOf(other));
  }

  for (final it in file) {
    final other = byId[idOf(it)];
    if (other != null &&
        contentOf(it) == contentOf(other) &&
        numbers.areRelated(nameOf(it), nameOf(other)) &&
        fits(it, other)) {
      pair(it, other);
    }
  }

  // Looked up and not searched for: there can be thousands with one name.
  final places = <Object, List<T>>{};
  // From the last to the first, as they are taken from the end.
  for (final it in here.reversed) {
    if (used.contains(idOf(it))) continue;
    final content = contentOf(it);
    final name = nameOf(it);
    final isComing = numbers.isComing(idOf(it));
    for (final place in [
      (content, name),
      (content, _short(name), false, isComing),
      if (numbers.bareOf(name) case final bare?)
        (content, bare, true, isComing),
    ]) {
      (places[place] ??= []).add(it);
    }
  }
  bool take(T it, Object place) {
    final all = places[place] ?? <T>[];
    for (var i = all.length - 1; i >= 0; i--) {
      final isUsed = used.contains(idOf(all[i]));
      if (!isUsed && !fits(it, all[i])) continue;
      final other = isShared ? all[i] : all.removeAt(i);
      if (isUsed) continue;
      pair(it, other);
      return true;
    }
    return false;
  }

  // Those with the very same name first, so that none takes another's place.
  for (final it in file) {
    if (!pairs.containsKey(idOf(it))) take(it, (contentOf(it), nameOf(it)));
  }
  for (final it in file) {
    if (pairs.containsKey(idOf(it))) continue;
    final content = contentOf(it);
    final name = nameOf(it);
    final bare = numbers.bareOf(name);
    [
      for (final isComing in [if (numbers.isHere(idOf(it))) false, true]) ...[
        (content, _short(name), true, isComing),
        if (bare != null) ...[
          (content, bare, true, isComing),
          (content, bare, false, isComing),
        ],
      ],
    ].any((place) => take(it, place));
  }
  return pairs;
}
