// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart' show setEquals;

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import 'app_database.dart';
import 'nutrients.dart';
import 'open_meal.dart';
import 'pot_store.dart';
import 'store_exception.dart';
import 'tables.dart';

/// What the list of recipes shows at once. The calories and the protein come
/// later ([RecipeStore.readValues]). [folderId] is that of a folder that is there:
/// null if the recipe is in none, or if its folder was deleted.
typedef ListedRecipe = ({
  String id,
  String name,
  int portions,
  bool isChanged,
  String? folderId,
});

/// A saved recipe. [isChanged] says that somebody began to change it and has
/// not said yet whether to keep that; [meal] is the recipe without it.
typedef SavedRecipe = ({String name, OpenMeal meal, bool isChanged});

/// What was changed in a recipe, food by food. Nothing counts as changed that
/// was put back, whatever happened in between. A food that was put back with
/// other values per 100 g is another one than before: the recipe has a copy of
/// the values, and the food may have been corrected since.
final class RecipeChanges {
  RecipeChanges({required OpenMeal from, required OpenMeal to})
    : portions = from.portions == to.portions
          ? null
          : (before: from.portions, now: to.portions),
      mealsPerDay = from.mealsPerDay == to.mealsPerDay
          ? null
          : (now: to.mealsPerDay, days: to.days),
      finishedGrams = from.finishedGrams == to.finishedGrams
          ? null
          : (now: to.finishedGrams),
      note = from.note == to.note ? null : (before: from.note, now: to.note) {
    final before = _byFood(from);
    final now = _byFood(to);
    for (final MapEntry(key: food, value: its) in now.entries) {
      final old = before[food];
      if (old == null) {
        added.add(its.first);
      } else {
        final hasOtherAmounts = _amounts(old) != _amounts(its);
        if (hasOtherAmounts) otherAmounts.add(its.first);
        if (!setEquals(_values(old), _values(its)) ||
            // The same amounts and values, but no longer together.
            (!hasOtherAmounts && _both(old) != _both(its))) {
          otherValues.add(its.first);
        }
      }
    }
    for (final MapEntry(key: food, value: its) in before.entries) {
      if (!now.containsKey(food)) takenOut.add(its.first);
    }
  }

  /// If not, at least one of the others says what is different.
  bool get isEmpty =>
      added.isEmpty &&
      takenOut.isEmpty &&
      otherAmounts.isEmpty &&
      otherValues.isEmpty &&
      portions == null &&
      mealsPerDay == null &&
      finishedGrams == null &&
      note == null;

  final added = <OpenIngredient>[];
  final takenOut = <OpenIngredient>[];
  final otherAmounts = <OpenIngredient>[];

  /// Foods that have other values per 100 g now.
  final otherValues = <OpenIngredient>[];

  /// Null if they are the same.
  final ({int before, int now})? portions;

  /// Null if it is the same. In it null, if it is not for several days now.
  final ({int? now, int? days})? mealsPerDay;

  /// Null if it is the same. In it null, if there is no weight any more.
  final ({double? now})? finishedGrams;

  /// Null if it is the same. One of the two in it can be null.
  final ({String? before, String? now})? note;

  static Map<(String, String), List<OpenIngredient>> _byFood(OpenMeal meal) {
    final foods = <(String, String), List<OpenIngredient>>{};
    for (final it in meal.ingredients) {
      (foods[(it.foodSource, it.foodKey)] ??= []).add(it);
    }
    return foods;
  }

  static String _amounts(List<OpenIngredient> its) =>
      ([for (final it in its) _amountOf(it)]..sort()).join('; ');

  static Set<String> _values(List<OpenIngredient> its) => {
    for (final it in its) _valuesOf(it),
  };

  static String _both(List<OpenIngredient> its) => ([
    for (final it in its) '${_amountOf(it)} ${_valuesOf(it)}',
  ]..sort()).join();

  /// Also how it was entered: "2 tablespoons" and the same in grams read
  /// differently in the recipe.
  static String _amountOf(OpenIngredient it) =>
      '${it.grams} ${it.entered ?? 'g'}';

  /// One that is missing is the same as one that is unknown.
  static String _valuesOf(OpenIngredient it) =>
      '${[for (final nutrient in Nutrient.all) it.ingredient.per100Grams[nutrient]]}';
}

/// Reads and writes the saved recipes. As in [OpenMealStore] all of a change
/// happens or nothing, and all throw a StoreException.
///
/// A recipe is changed in a copy of its own, a `draft` whose `origin_id` is the
/// recipe. So the recipe stays as it is until the user keeps the changes, and a
/// killed app loses none of them. The open meal of the tab Cook is a `draft`
/// without `origin_id`; the two never meet.
final class RecipeStore {
  const RecipeStore(this._store);

  final AppDatabase _store;

  static const _changesOf =
      "kind = 'draft' AND origin_id IS NOT NULL AND deleted_at IS NULL";

  /// All saved recipes, whatever folder they are in, in no order.
  Future<List<ListedRecipe>> readAll() async {
    final rows = await _store.select('''
SELECT r.id, r.name, r.portions, f.id AS folder_id FROM recipe r
  LEFT JOIN folder f ON f.id = r.folder_id AND f.deleted_at IS NULL
  WHERE r.kind = 'saved' AND r.deleted_at IS NULL''');
    final begun = await _store.select(
      'SELECT DISTINCT origin_id FROM recipe WHERE $_changesOf',
    );
    final changed = {
      for (final row in begun)
        if (await _isChanged(_store.select, row['origin_id']! as String))
          row['origin_id'],
    };
    return [
      for (final row in rows)
        (
          id: row['id']! as String,
          name: row['name'] as String? ?? '',
          portions: shownPortions(row['portions']! as num),
          isChanged: changed.contains(row['id']),
          folderId: row['folder_id'] as String?,
        ),
    ];
  }

  /// The calories and the protein of one portion of each of [recipes]. For some at a time: the
  /// values of all ingredients are read for it. The number of portions is read
  /// together with them, because that of the list may be an older one.
  Future<Map<String, Nutrients>> readValues(List<ListedRecipe> recipes) async {
    final rows = await _store.select(
      '''
SELECT r.id, r.portions, i.nutrients, i.grams
  FROM recipe r LEFT JOIN recipe_ingredient i
    ON i.recipe_id = r.id AND i.deleted_at IS NULL
  WHERE r.id IN (${recipes.map((_) => '?').join(', ')})
  ORDER BY i.position, i.id''',
      [for (final it in recipes) it.id],
    );
    final ingredients = <String, List<Ingredient>>{};
    final portions = <String, int>{};
    for (final row in rows) {
      final id = row['id']! as String;
      portions[id] = shownPortions(row['portions']! as num);
      final its = ingredients[id] ??= [];
      // An empty recipe has one row without an ingredient.
      if (row['nutrients'] == null) continue;
      its.add(
        Ingredient(
          per100Grams: decodeAmounts(row['nutrients']! as String),
          grams: (row['grams']! as num).toDouble(),
        ),
      );
    }
    return {
      // Also for one that is gone, or it would be asked for again and again.
      for (final it in recipes)
        it.id: _listedOf(
          Meal(ingredients[it.id] ?? const [])
              .portion(portions[it.id] ?? leastPortions),
        ),
    };
  }

  /// Only what a list shows, because it is kept for all recipes.
  static Nutrients _listedOf(Nutrients portion) => Nutrients({
    for (final it in const [Nutrient.calories, Nutrient.protein])
      it: portion[it],
  });

  Future<SavedRecipe> read(String id) => _read(_store.select, id);

  /// Makes the open meal [mealId] a recipe. Its page and the list have it from
  /// then on, and no meal is open. With [cookedOn] it is also a pot from then
  /// on: both happen or neither.
  Future<void> save(
    String mealId,
    String name, {
    int? portions,
    DateTime? cookedOn,
  }) => _store.write((change) async {
    await change.update(SyncedTable.recipe, mealId, {
      'kind': 'saved',
      'name': name,
      if (portions != null) ..._only(portions),
    });
    if (cookedOn != null) {
      await PotStore.cookStored(change, mealId, cookedOn: cookedOn);
    }
  });

  Future<void> rename(String id, String name) => _store.write(
    (change) => change.update(SyncedTable.recipe, id, {'name': name}),
  );

  /// Returns the id of the new recipe, which is in the same folder. Changes that
  /// nobody has kept yet are not in it.
  Future<String> copy(String id, String name) => _store.write((change) async {
    final recipe = await _row(change.select, id);
    final copy = await change.insert(SyncedTable.recipe, {
      'kind': 'saved',
      'origin_id': id,
      'name': name,
      for (final column in [..._copied, ..._place]) column: recipe[column],
    });
    await _copyIngredients(change, from: id, to: copy);
    return copy;
  });

  /// Makes [scaled], which is [recipe] for another number of portions, a recipe
  /// of its own, in the same folder, and returns its id.
  Future<String> saveScaled(OpenMeal recipe, OpenMeal scaled, String name) =>
      _store.write((change) async {
        await _checkSame(change.select, recipe);
        final row = await _row(change.select, recipe.id);
        final id = await change.insert(SyncedTable.recipe, {
          'kind': 'saved',
          'origin_id': recipe.id,
          'name': name,
          ..._scaledColumns(scaled),
          'note': row['note'],
          for (final column in _place) column: row[column],
        });
        final amounts = _amountsOf(scaled);
        for (final row in await _ingredients(change.select, recipe.id)) {
          await change.insert(SyncedTable.recipeIngredient, {
            ..._valuesOf(row),
            ...?amounts[row['id']],
            'recipe_id': id,
          });
        }
        return id;
      });

  /// Gives [recipe] the portions and amounts of [scaled]. As it was before, it
  /// is a recipe in the bin, from where it can be brought back beside this one, in
  /// the same folder.
  Future<void> replace(OpenMeal recipe, OpenMeal scaled) => _store.write((
    change,
  ) async {
    final id = recipe.id;
    final row = await _row(change.select, id);
    final draft = await _changes(change.select, id);
    // Changes that somebody has begun are of the amounts before.
    if (row['deleted_at'] != null || await _isChanged(change.select, id)) {
      throw const StoreException(StoreProblem.other);
    }
    await _checkSame(change.select, recipe);
    // Nothing was changed in it yet, but it has the amounts from before too.
    if (draft != null) await _forget(change, draft);
    final before = await change.insert(SyncedTable.recipe, {
      'kind': 'saved',
      'origin_id': id,
      'name': row['name'],
      for (final column in [..._copied, ..._place]) column: row[column],
    });
    await _copyIngredients(change, from: id, to: before);
    await change.delete(SyncedTable.recipe, before);
    for (final MapEntry(key: ingredient, value: amount) in _amountsOf(
      scaled,
    ).entries) {
      await change.update(SyncedTable.recipeIngredient, ingredient, amount);
    }
    await change.update(SyncedTable.recipe, id, _scaledColumns(scaled));
  });

  static Map<String, Object?> _scaledColumns(OpenMeal scaled) => {
    ...divisionColumns((
      portions: scaled.portions,
      mealsPerDay: scaled.mealsPerDay,
    )),
    'finished_weight_g': scaled.finishedGrams,
  };

  static Map<String, Map<String, Object?>> _amountsOf(OpenMeal scaled) => {
    for (final it in scaled.ingredients)
      it.id: amountColumns(it.grams, it.entered),
  };

  /// Fails if the recipe is no longer the one that somebody has looked at: the
  /// amounts were worked out from that.
  static Future<void> _checkSame(Select select, OpenMeal seen) async {
    final now = await readMeal(select, seen.id);
    if (!RecipeChanges(from: seen, to: now).isEmpty) {
      throw const StoreException(StoreProblem.other);
    }
  }

  /// The recipe [id] and the copy in which it is changed. If somebody began to
  /// change it before, it goes on there.
  Future<({SavedRecipe recipe, OpenMeal draft})> change(String id) =>
      _store.write((change) async {
        final recipe = await _read(change.select, id);
        var draft = await _changes(change.select, id);
        if (draft == null) {
          final row = await _row(change.select, id);
          draft = await change.insert(SyncedTable.recipe, {
            'kind': 'draft',
            'origin_id': id,
            for (final column in _copied) column: row[column],
            // No version of the recipe that this phone knows is newer.
            'begun_by': row['edited_by'],
            'begun_no': row['edited_no'],
          });
          await _copyIngredients(change, from: id, to: draft);
        }
        return (recipe: recipe, draft: await readMeal(change.select, draft));
      });

  /// The recipe becomes what its copy [draftId] is, and the copy goes to the
  /// bin. Only the ingredients that differ are written.
  Future<void> keep(String draftId, {int? portions}) => _store.write((
    change,
  ) async {
    final draft = await _row(change.select, draftId);
    final id = draft['origin_id'] as String?;
    if (id == null) throw const StoreException(StoreProblem.other);
    if ((draft['begun_by'], draft['begun_no']) case (
      final String by,
      final int no,
    )) {
      await change.beginFrom(id, (by: by, no: no));
    }
    final before = {
      for (final row in await _ingredients(change.select, id)) _spot(row): row,
    };
    for (final row in await _ingredients(change.select, draftId)) {
      final old = before.remove(_spot(row));
      if (old == null) {
        await change.insert(SyncedTable.recipeIngredient, {
          ..._valuesOf(row),
          'recipe_id': id,
        });
      } else if (_columns.any((column) => row[column] != old[column])) {
        await change.update(
          SyncedTable.recipeIngredient,
          old['id']! as String,
          _valuesOf(row),
        );
      }
    }
    for (final row in before.values) {
      await change.delete(SyncedTable.recipeIngredient, row['id']! as String);
    }
    await change.update(SyncedTable.recipe, id, {
      'portions': draft['portions'],
      'meals_per_day': draft['meals_per_day'],
      if (portions != null) ..._only(portions),
      'finished_weight_g': draft['finished_weight_g'],
      'note': draft['note'],
    });
    await _forget(change, draftId);
  });

  /// The copy [draftId] goes to the bin, and the recipe stays as it is.
  Future<void> forget(String draftId) =>
      _store.write((change) => _forget(change, draftId));

  /// Without the version it was begun from, it does not come back with the
  /// recipe.
  static Future<void> _forget(Change change, String draftId) async {
    await change.update(SyncedTable.recipe, draftId, {
      'begun_by': null,
      'begun_no': null,
    });
    await change.delete(SyncedTable.recipe, draftId);
  }

  /// Into the bin, together with changes that nobody has kept yet. Nothing in it
  /// changes, so it comes back as it was.
  Future<void> delete(String id) => _store.write((change) async {
    for (final row in await change.select(
      'SELECT id FROM recipe WHERE $_changesOf AND origin_id = ?',
      [id],
    )) {
      await change.delete(SyncedTable.recipe, row['id']! as String);
    }
    await change.delete(SyncedTable.recipe, id);
  });

  /// Brings the recipe back from the bin, with the changes that went there
  /// together with it, but none that were kept or forgotten before.
  Future<void> bringBack(String id) => _store.write((change) async {
    for (final row in await change.select(
      '''
SELECT d.id FROM recipe d JOIN recipe r ON r.id = d.origin_id
  WHERE r.id = ? AND r.deleted_at IS NOT NULL
    AND d.kind = 'draft' AND d.deleted_at IS NOT NULL
    AND d.begun_by IS NOT NULL''',
      [id],
    )) {
      await change.restore(SyncedTable.recipe, row['id']! as String);
    }
    await change.restore(SyncedTable.recipe, id);
  });

  /// [portions] that could not be stored before. They came without days
  /// ([OpenMealStore.setPortions]).
  static Map<String, Object?> _only(int portions) =>
      divisionColumns((portions: portions, mealsPerDay: null));

  static const _copied = [
    'portions', 'meals_per_day', 'finished_weight_g', 'note', //
  ];

  /// Where a recipe is. Not for the copy in which it is changed: that one is in
  /// no folder, and keeping the changes leaves the recipe where it is.
  static const _place = ['folder_id'];

  /// What makes an ingredient, apart from the recipe it is in. Copied as it is
  /// stored, so that nothing is lost that this version does not know.
  static const _columns = [
    'position', 'food_source', 'food_key', 'food_name', 'nutrients', //
    'amount', 'unit', 'grams',
  ];

  static Map<String, Object?> _valuesOf(Map<String, Object?> row) => {
    for (final column in _columns) column: row[column],
  };

  /// The same in a recipe and its copy, which keeps all positions.
  static Object _spot(Map<String, Object?> row) =>
      (row['position'], row['food_source'], row['food_key']);

  static Future<Map<String, Object?>> _row(Select select, String id) async {
    final rows = await select('SELECT * FROM recipe WHERE id = ?', [id]);
    return rows.firstOrNull ?? (throw const StoreException(StoreProblem.other));
  }

  static Future<List<Map<String, Object?>>> _ingredients(
    Select select,
    String id,
  ) => select(
    '''
SELECT * FROM recipe_ingredient WHERE recipe_id = ? AND deleted_at IS NULL
  ORDER BY position, id''',
    [id],
  );

  static Future<void> _copyIngredients(
    Change change, {
    required String from,
    required String to,
  }) async {
    for (final row in await _ingredients(change.select, from)) {
      await change.insert(SyncedTable.recipeIngredient, {
        ..._valuesOf(row),
        'recipe_id': to,
      });
    }
  }

  static Future<SavedRecipe> _read(Select select, String id) async => (
    name: (await _row(select, id))['name'] as String? ?? '',
    meal: await readMeal(select, id),
    isChanged: await _isChanged(select, id),
  );

  /// The id of the copy in which the recipe [id] is being changed.
  static Future<String?> _changes(Select select, String id) async {
    final rows = await select(
      '''
SELECT id FROM recipe WHERE $_changesOf AND origin_id = ?
  ORDER BY edited_at DESC, edited_no DESC LIMIT 1''',
      [id],
    );
    return rows.firstOrNull?['id'] as String?;
  }

  /// Killed right after opening it, the copy is there without any change.
  static Future<bool> _isChanged(Select select, String id) async {
    final draft = await _changes(select, id);
    return draft != null &&
        !RecipeChanges(
          from: await readMeal(select, id),
          to: await readMeal(select, draft),
        ).isEmpty;
  }
}
