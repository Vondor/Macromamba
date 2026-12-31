// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import '../domain/kitchen_unit.dart';
import '../domain/recipe_names.dart';
import 'app_database.dart';
import 'data_file.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'open_meal.dart' show Select;
import 'product_store.dart';
import 'tables.dart';

/// How many there are of each. [weights] are the user's own ones of pieces and
/// spoons, and [products] the scanned packages, also those that an own food has
/// corrected.
typedef DataCounts = ({
  int recipes,
  int foods,
  int products,
  int weights,
  int folders,
});

/// What [DataFileStore.add] did. [known] was on the phone already. [hasNumbered]
/// says that something got a number behind its name, because the phone has
/// something else with that name. [keptWeights] is how many weights of the file
/// count for nothing, because somebody has set something else on this phone, and
/// [keptProducts] the same for packages that have other values here.
typedef AddedData = ({
  DataCounts added,
  DataCounts known,
  bool hasNumbered,
  int keptWeights,
  int keptProducts,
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
  (SELECT COUNT(*) FROM folder WHERE deleted_at IS NULL) AS folders''');
    return (
      recipes: rows.single['recipes']! as int,
      foods: rows.single['foods']! as int,
      products: rows.single['products']! as int,
      folders: rows.single['folders']! as int,
      weights: (await _readWeights(_store.select)).length,
    );
  }

  /// Everything that is not in the bin. Neither the unfinished meal nor changes
  /// of a recipe that nobody has kept yet.
  Future<DataFile> readAll({required DateTime today}) async => DataFile(
    savedOn: DateTime.utc(today.year, today.month, today.day),
    foods: await _readFoods(_store.select),
    recipes: await _readRecipes(_store.select),
    weights: await _readWeights(_store.select),
    products: await _readProducts(_store.select),
    folders: await _readFolders(_store.select),
  );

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
        final used = {
          for (final it in recipes)
            for (final it in it.ingredients) (it.source, it.key),
        };
        final foods = [
          for (final it in await _readFoods(select))
            if (used.contains((_own, it.id))) it.toSend(),
        ];
        final originals = {
          for (final it in foods)
            if (it.copiedFromSource == Product.sourceName) it.copiedFromKey,
        };
        return DataFile(
          savedOn: DateTime.utc(today.year, today.month, today.day),
          folders: folders,
          recipes: recipes,
          foods: foods,
          weights: [
            for (final it in await _readWeights(select))
              // Of a basic food none is needed: the recipe has the grams.
              if (it.source != 'basic' && used.contains((it.source, it.key)))
                it,
          ],
          products: [
            for (final it in await _readProducts(select))
              if (used.contains((Product.sourceName, it.key)) ||
                  originals.contains(it.key))
                it.toSend(),
          ],
        );
      });

  /// Adds what the phone does not have yet: all of it or, if that fails,
  /// nothing. No row that is there is touched, not even one in the bin.
  ///
  /// Something is known if the phone has the same under the same id, or the
  /// same under another id that nothing else in the file stands for. So a file
  /// that is read again finds the copies it has made before.
  Future<AddedData> add(DataFile file) => _store.write((change) async {
    // Before those of the file are among them.
    final scanned = {
      for (final it in await _readProducts(change.select)) it.barcode,
    };
    final products = await _addProducts(change, file.products);
    final folders = await _addFolders(change, file.folders);
    final foods = await _addFoods(change, file, scanned);
    final recipes = await _addRecipes(
      change,
      file.recipes,
      foods,
      folders.places,
    );
    final weights = await _addWeights(change, file.weights, foods);
    return (
      added: (
        recipes: recipes.added,
        foods: foods.added,
        products: products.added,
        weights: weights.added,
        folders: folders.added,
      ),
      known: (
        recipes: file.recipes.length - recipes.added,
        foods: file.foods.length - foods.added,
        products: file.products.length - products.added - products.kept,
        weights: file.weights.length - weights.added - weights.kept,
        folders: file.folders.length - folders.added,
      ),
      hasNumbered: foods.names.hasNumbered || recipes.names.hasNumbered,
      keptWeights: weights.kept,
      keptProducts: products.kept,
    );
  });

  /// One package is one row on every phone, so what this phone has of it counts
  /// here, whatever the file says. Those that differ are [kept].
  static Future<({int added, int kept})> _addProducts(
    Change change,
    List<FileProduct> products,
  ) async {
    final taken = await _takenIds(change, SyncedTable.product);
    final values = _Values();
    final here = {
      for (final it in await _readProducts(change.select)) it.key: it,
    };
    var added = 0;
    var kept = 0;
    for (final it in products) {
      if (!taken.add(it.key)) {
        final mine = here[it.key];
        final isSame =
            mine != null &&
            mine.name == it.name &&
            values.areSame(mine.nutrients, it.nutrients);
        if (!isSame) kept++;
        continue;
      }
      await change.insert(SyncedTable.product, {
        'barcode': it.barcode,
        'name': it.name,
        'source': it.source,
        'fetched_at': it.fetchedAt,
        'nutrients': it.nutrients,
      });
      added++;
    }
    return (added: added, kept: kept);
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
      ),
  ];

  /// A folder is known if the phone has it under the same id, whatever it is
  /// called there, or else one with the same name. No folder stands for two of
  /// the file, also if somebody gave it the name of another one. [places] says
  /// for each id in the file which folder that is here.
  static Future<({int added, Map<String, String> places})> _addFolders(
    Change change,
    List<FileFolder> folders,
  ) async {
    final here = await _readFolders(change.select);
    final ids = {for (final it in here) it.id};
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
    final places = <String, String>{};
    var added = 0;
    for (final it in folders) {
      final named = byName[plainName(it.name)] ?? [];
      final known = ids.contains(it.id)
          ? it.id
          : named.isEmpty
          ? null
          : named.removeAt(0);
      final place = known ?? (taken.contains(it.id) ? newId() : it.id);
      places[it.id] = place;
      if (known != null) continue;
      await change.insertWhole(SyncedTable.folder, place, {'name': it.name});
      added++;
    }
    return (added: added, places: places);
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
  /// and so does that one was taken away here. Those that differ are [kept].
  static Future<({int added, int kept})> _addWeights(
    Change change,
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
    var added = 0;
    var kept = 0;
    for (final it in weights) {
      final columns = {
        'unit': it.unit.name,
        'food_source': it.source,
        'food_key': it.source == _own ? foods.places[it.key]!.id : it.key,
      };
      final id = SyncedTable.unitWeight.naturalId(columns);
      if (!taken.add(id)) {
        if (here[id] != it.grams) kept++;
        continue;
      }
      await change.insert(SyncedTable.unitWeight, {
        ...columns,
        'grams': it.grams,
      });
      added++;
    }
    return (added: added, kept: kept);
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
    Change change,
    DataFile file,
    Set<String> scanned,
  ) async {
    final here = await _readFoods(change.select);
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
          inFile.barcode == here.barcode ||
          (inFile.barcode == null || here.barcode == null) &&
              (inFile.id == here.id ||
                  barcodes.contains(inFile.barcode) ||
                  shared.contains(inFile.barcode)),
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
      final barcode = missingById[food]!.barcode;
      if (barcode != null && !barcodes.contains(barcode)) {
        standsFor[barcode] ??= food;
      }
    }
    for (final it in missing) {
      final place = result.places[it.id]!;
      await change.insertWhole(SyncedTable.food, place.id, {
        'name': place.name,
        'barcode': standsFor[it.barcode] == it.id ? it.barcode : null,
        'copied_from_source': it.copiedFromSource,
        'copied_from_key': it.copiedFromSource == _own
            ? result.places[it.copiedFromKey]?.id ?? it.copiedFromKey
            : it.copiedFromKey,
        'nutrients': it.nutrients,
      });
    }
    result.added = missing.length;
    return result;
  }

  static Future<({int added, _Names names})> _addRecipes(
    Change change,
    List<FileRecipe> recipes,
    _Foods foods,
    Map<String, String> folders,
  ) async {
    final here = await _readRecipes(change.select);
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
    );
    final ids = {
      for (final it in recipes)
        it.id: known[it.id]?.id ?? (taken.contains(it.id) ? newId() : it.id),
    };
    var added = 0;
    for (final it in recipes) {
      if (known.containsKey(it.id)) continue;
      added++;
      await change.insertWhole(
        SyncedTable.recipe,
        ids[it.id]!,
        {
          'kind': 'saved',
          'origin_id': ids[it.originId] ?? it.originId,
          'name': names.free(it.name),
          'portions': it.portions,
          'meals_per_day': it.mealsPerDay,
          'finished_weight_g': it.finishedGrams,
          'folder_id': folders[it.folderId],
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
    return (added: added, names: names);
  }

  /// All ids that a new row can't have, also of what lies in the bin or was
  /// erased from there.
  static Future<Set<Object?>> _takenIds(
    Change change,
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
    Change change,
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
    Change change,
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

  static Future<List<FileFood>> _readFoods(Select select) async {
    final products = await _productIds(select);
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
        ),
    ];
  }

  static Future<List<FileRecipe>> _readRecipes(
    Select select, {
    String where = '1',
    List<Object?> arguments = const [],
  }) async {
    final saved = "r.kind = 'saved' AND r.deleted_at IS NULL AND $where";
    final recipes = await select('''
SELECT r.id, r.name, r.origin_id, r.portions, r.meals_per_day,
    r.finished_weight_g, f.id AS folder_id
  FROM recipe r LEFT JOIN folder f
    ON f.id = r.folder_id AND f.deleted_at IS NULL
  WHERE $saved ORDER BY r.id''', arguments);
    final products = await _productIds(select);
    final corrections = await _deletedCorrections(select);
    final ingredients = <Object?, List<FileIngredient>>{};
    for (final row in await select('''
SELECT i.recipe_id, i.food_source, i.food_key, i.food_name, i.nutrients,
    i.amount, i.unit, i.grams
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE $saved AND i.deleted_at IS NULL
  ORDER BY i.recipe_id, i.position, i.id''', arguments)) {
      final amount = row['amount'] as num?;
      final entered = Entered.ofStored(amount, row['unit']! as String);
      final food = _foodInFile(
        row['food_source'],
        row['food_key']! as String,
        products,
        corrections,
      );
      (ingredients[row['recipe_id']] ??= []).add(
        FileIngredient(
          source: food.source,
          key: food.key,
          name: nameForFile(row['food_name']! as String),
          nutrients: row['nutrients']! as String,
          amount: (entered?.count.number ?? amount)?.toDouble(),
          unit: entered?.unit,
          grams: (row['grams']! as num).toDouble(),
        ),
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
          ingredients: ingredients[row['id']] ?? const [],
        ),
    ];
  }
}

const _own = 'own';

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
  final places = <String, ({String id, String nameInFile, String name})>{};
  final _gone = <String, String>{};
  var added = 0;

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

/// The same for all names that [_Numbers.areRelated] may find related.
String _rootOf(String name) => switch (_split(name)) {
  (final bare, _)? => _rootOf(bare),
  _ => name.length > 1000 ? name.substring(0, 1000) : name,
};

/// For each of [file] the one of [here] that is the same, by the id in the
/// file. None of [here] stands for two of them. The same is what has the same
/// [contentOf], [fits], and has the same name but for a number that the app may
/// have given.
Map<String, T> _pair<T>(
  List<T> file,
  List<T> here, {
  required _Numbers numbers,
  required String Function(T it) idOf,
  required String Function(T it) nameOf,
  required String Function(T it) contentOf,
  required bool Function(T inFile, T here) fits,
}) {
  final byId = {for (final it in here) idOf(it): it};
  final pairs = <String, T>{};
  final used = <String>{};
  void pair(T it, T other) {
    pairs[idOf(it)] = other;
    used.add(idOf(other));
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
      final other = all.removeAt(i);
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
