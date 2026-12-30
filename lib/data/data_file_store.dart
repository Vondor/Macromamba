// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/recipe_names.dart';
import 'app_database.dart';
import 'data_file.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'open_meal.dart' show Select;
import 'tables.dart';

/// How many there are of each.
typedef DataCounts = ({int recipes, int foods});

/// What [DataFileStore.add] did. [known] was on the phone already. [hasNumbered]
/// says that something got a number behind its name, because the phone has
/// something else with that name.
typedef AddedData = ({DataCounts added, DataCounts known, bool hasNumbered});

/// Takes the recipes and own foods out of the store and adds those of a file.
/// All throw a StoreException.
final class DataFileStore {
  const DataFileStore(this._store);

  final AppDatabase _store;

  /// The numbers of [readAll].
  Future<DataCounts> count() async {
    final rows = await _store.select('''
SELECT (SELECT COUNT(*) FROM recipe
    WHERE kind = 'saved' AND deleted_at IS NULL) AS recipes,
  (SELECT COUNT(*) FROM food WHERE deleted_at IS NULL) AS foods''');
    return (
      recipes: rows.single['recipes']! as int,
      foods: rows.single['foods']! as int,
    );
  }

  /// Everything that is not in the bin. Neither the unfinished meal nor changes
  /// of a recipe that nobody has kept yet.
  Future<DataFile> readAll({required DateTime today}) async => DataFile(
    savedOn: DateTime.utc(today.year, today.month, today.day),
    foods: await _readFoods(_store.select),
    recipes: await _readRecipes(_store.select),
  );

  /// Adds what the phone does not have yet: all of it or, if that fails,
  /// nothing. No row that is there is touched, not even one in the bin.
  ///
  /// Something is known if the phone has the same under the same id, or the
  /// same under another id that nothing else in the file stands for. So a file
  /// that is read again finds the copies it has made before.
  Future<AddedData> add(DataFile file) => _store.write((change) async {
    final foods = await _addFoods(change, file.foods);
    final recipes = await _addRecipes(change, file.recipes, foods);
    return (
      added: (recipes: recipes.added, foods: foods.added),
      known: (
        recipes: file.recipes.length - recipes.added,
        foods: file.foods.length - foods.added,
      ),
      hasNumbered: foods.names.hasNumbered || recipes.names.hasNumbered,
    );
  });

  static Future<_Foods> _addFoods(Change change, List<FileFood> foods) async {
    final here = await _readFoods(change.select);
    final result = _Foods(
      here: {for (final it in here) it.id: it},
      taken: await _takenIds(change, SyncedTable.food),
      names: _Names(
        here: here.map((it) => it.name),
        coming: foods.map((it) => it.name),
      ),
    );
    final known = _pair(
      foods,
      here,
      idOf: (it) => it.id,
      nameOf: (it) => it.name,
      isSame: _isSameFood,
    );
    final missing = <FileFood>[];
    for (final it in foods) {
      final own = known[it.id];
      if (own == null) missing.add(it);
      result.places[it.id] = (
        id: own?.id ?? (result.taken.contains(it.id) ? newId() : it.id),
        nameInFile: it.name,
        name: own?.name ?? result.names.free(it.name),
      );
    }
    for (final it in missing) {
      final place = result.places[it.id]!;
      await change.insertWhole(SyncedTable.food, place.id, {
        'name': place.name,
        'barcode': it.barcode,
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
  ) async {
    final here = await _readRecipes(change.select);
    final taken = await _takenIds(change, SyncedTable.recipe);
    final names = _Names(
      here: here.map((it) => it.name),
      coming: recipes.map((it) => it.name),
    );
    final known = _pair(
      recipes,
      here,
      idOf: (it) => it.id,
      nameOf: (it) => it.name,
      isSame: _isSameRecipe,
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
              'unit': 'g',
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

  static Future<List<FileFood>> _readFoods(Select select) async => [
    for (final row in await select(
      'SELECT * FROM food WHERE deleted_at IS NULL ORDER BY id',
    ))
      FileFood(
        id: row['id']! as String,
        name: row['name']! as String,
        nutrients: row['nutrients']! as String,
        barcode: row['barcode'] as String?,
        copiedFromSource: row['copied_from_source'] as String?,
        copiedFromKey: row['copied_from_key'] as String?,
      ),
  ];

  static Future<List<FileRecipe>> _readRecipes(Select select) async {
    const saved = "r.kind = 'saved' AND r.deleted_at IS NULL";
    final recipes = await select('''
SELECT id, name, origin_id, portions, meals_per_day, finished_weight_g
  FROM recipe r WHERE $saved ORDER BY id''');
    final ingredients = <Object?, List<FileIngredient>>{};
    for (final row in await select('''
SELECT i.recipe_id, i.food_source, i.food_key, i.food_name, i.nutrients,
    i.amount, i.grams
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE $saved AND i.deleted_at IS NULL
  ORDER BY i.recipe_id, i.position, i.id''')) {
      (ingredients[row['recipe_id']] ??= []).add(
        FileIngredient(
          source: row['food_source']! as String,
          key: row['food_key']! as String,
          name: row['food_name']! as String,
          nutrients: row['nutrients']! as String,
          amount: (row['amount'] as num?)?.toDouble(),
          grams: (row['grams']! as num).toDouble(),
        ),
      );
    }
    return [
      for (final row in recipes)
        FileRecipe(
          id: row['id']! as String,
          name: row['name'] as String? ?? '',
          originId: row['origin_id'] as String?,
          portions: (row['portions']! as num).toDouble(),
          mealsPerDay: row['meals_per_day'] as int?,
          finishedGrams: (row['finished_weight_g'] as num?)?.toDouble(),
          ingredients: ingredients[row['id']] ?? const [],
        ),
    ];
  }
}

const _own = 'own';

/// Where the own foods of the file are now.
final class _Foods {
  _Foods({required this.here, required this.taken, required this.names});

  /// Those of the phone that are not in the bin.
  final Map<String, FileFood> here;
  final Set<Object?> taken;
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
            _hasSameValues(mine.nutrients, part.nutrients));
    return {
      'food_key': isFree ? part.key : _gone[part.key] ??= newId(),
      'food_name': part.name,
    };
  }
}

/// Gives a number to what comes with a name that something else has already.
final class _Names {
  _Names({required Iterable<String> here, required Iterable<String> coming})
    : _here = {for (final name in here) plainName(name)},
      _coming = {for (final name in coming) plainName(name)};

  final Set<String> _here;
  final Set<String> _coming;
  final _given = <String>{};
  final _next = <String, int>{};
  var hasNumbered = false;

  String free(String name) {
    if (!_here.contains(plainName(name))) return name;
    hasNumbered = true;
    final bare = _withoutNumber(name);
    for (var i = _next[bare] ?? 2; ; i++) {
      final other = '$bare ($i)';
      final plain = plainName(other);
      if (!_here.contains(plain) &&
          !_coming.contains(plain) &&
          _given.add(plain)) {
        _next[bare] = i + 1;
        return other;
      }
    }
  }
}

final _number = RegExp(r' \([0-9]{1,9}\)$');

String _withoutNumber(String name) => name.replaceFirst(_number, '');

/// For each of [file] the one of [here] that is the same, by the id in the
/// file. None of [here] stands for two of them.
Map<String, T> _pair<T>(
  List<T> file,
  List<T> here, {
  required String Function(T it) idOf,
  required String Function(T it) nameOf,
  required bool Function(T a, T b) isSame,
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
    if (other != null && isSame(it, other)) pair(it, other);
  }
  final byName = <String, List<T>>{};
  for (final it in here) {
    if (!used.contains(idOf(it))) {
      (byName[_withoutNumber(nameOf(it))] ??= []).add(it);
    }
  }
  // Those with the very same name first, so that none takes another's place.
  for (final isExact in [true, false]) {
    for (final it in file) {
      if (pairs.containsKey(idOf(it))) continue;
      for (final other in byName[_withoutNumber(nameOf(it))] ?? <T>[]) {
        if (used.contains(idOf(other)) ||
            (isExact && nameOf(it) != nameOf(other)) ||
            !isSame(it, other)) {
          continue;
        }
        pair(it, other);
        break;
      }
    }
  }
  return pairs;
}

bool _isSameName(String a, String b) => _withoutNumber(a) == _withoutNumber(b);

bool _isSameFood(FileFood a, FileFood b) =>
    _isSameName(a.name, b.name) &&
    a.barcode == b.barcode &&
    _hasSameValues(a.nutrients, b.nutrients);

bool _isSameRecipe(FileRecipe a, FileRecipe b) =>
    _isSameName(a.name, b.name) &&
    a.portions == b.portions &&
    a.mealsPerDay == b.mealsPerDay &&
    a.finishedGrams == b.finishedGrams &&
    a.ingredients.length == b.ingredients.length &&
    a.ingredients.indexed.every(
      (it) => _isSamePart(it.$2, b.ingredients[it.$1]),
    );

/// Which own food it is does not matter if name and values are the same: that
/// food may have got another id here.
bool _isSamePart(FileIngredient a, FileIngredient b) =>
    a.source == b.source &&
    (a.source == _own
        ? _isSameName(a.name, b.name)
        : a.key == b.key && a.name == b.name) &&
    a.grams == b.grams &&
    a.amount == b.amount &&
    _hasSameValues(a.nutrients, b.nutrients);

/// A value that is not there is unknown, like one that says so.
bool _hasSameValues(String a, String b) {
  if (a == b) return true;
  final one = decodeNutrients(a);
  final other = decodeNutrients(b);
  return {...one.keys, ...other.keys}.every(
    (code) =>
        (one[code] ?? NutrientValue.unknown) ==
        (other[code] ?? NutrientValue.unknown),
  );
}
