// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/amount.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import 'app_database.dart';
import 'nutrients.dart';
import 'open_meal.dart';
import 'store_exception.dart';
import 'tables.dart';

/// What the list of recipes shows at once. The calories come later
/// ([RecipeStore.readCalories]).
typedef ListedRecipe = ({String id, String name, int portions, bool isChanged});

/// A saved recipe. [isChanged] says that somebody began to change it and has
/// not said yet whether to keep that; [meal] is the recipe without it.
typedef SavedRecipe = ({String name, OpenMeal meal, bool isChanged});

/// What was changed in a recipe, food by food. Nothing counts as changed that
/// was put back, whatever happened in between.
final class RecipeChanges {
  RecipeChanges({required OpenMeal from, required OpenMeal to})
    : isEmpty =
          from.pot == to.pot &&
          from.portions == to.portions &&
          from.finishedGrams == to.finishedGrams,
      portions = from.portions == to.portions
          ? null
          : (before: from.portions, now: to.portions),
      finishedGrams = from.finishedGrams == to.finishedGrams
          ? null
          : (now: to.finishedGrams) {
    final before = _byFood(from);
    final now = _byFood(to);
    for (final MapEntry(key: food, value: its) in now.entries) {
      final old = before[food];
      if (old == null) {
        added.add(its.first);
      } else if (_amounts(old) != _amounts(its)) {
        otherAmounts.add(its.first);
      }
    }
    for (final MapEntry(key: food, value: its) in before.entries) {
      if (!now.containsKey(food)) takenOut.add(its.first);
    }
  }

  final bool isEmpty;
  final added = <OpenIngredient>[];
  final takenOut = <OpenIngredient>[];
  final otherAmounts = <OpenIngredient>[];

  /// Null if they are the same.
  final ({int before, int now})? portions;

  /// Null if it is the same. In it null, if there is no weight any more.
  final ({double? now})? finishedGrams;

  static Map<(String, String), List<OpenIngredient>> _byFood(OpenMeal meal) {
    final foods = <(String, String), List<OpenIngredient>>{};
    for (final it in meal.ingredients) {
      (foods[(it.foodSource, it.foodKey)] ??= []).add(it);
    }
    return foods;
  }

  static String _amounts(List<OpenIngredient> its) =>
      ([for (final it in its) it.grams]..sort()).join(' ');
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

  /// All saved recipes, in no order.
  Future<List<ListedRecipe>> readAll() async {
    final rows = await _store.select('''
SELECT id, name, portions FROM recipe
  WHERE kind = 'saved' AND deleted_at IS NULL''');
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
        ),
    ];
  }

  /// The calories of one portion of each of [recipes]. For some at a time: the
  /// values of all ingredients are read for it.
  Future<Map<String, Amount>> readCalories(List<ListedRecipe> recipes) async {
    final rows = await _store.select(
      '''
SELECT recipe_id, nutrients, grams FROM recipe_ingredient
  WHERE deleted_at IS NULL
    AND recipe_id IN (${recipes.map((_) => '?').join(', ')})
  ORDER BY position, id''',
      [for (final it in recipes) it.id],
    );
    final ingredients = <String, List<Ingredient>>{};
    for (final row in rows) {
      (ingredients[row['recipe_id']! as String] ??= []).add(
        Ingredient(
          per100Grams: decodeAmounts(row['nutrients']! as String),
          grams: (row['grams']! as num).toDouble(),
        ),
      );
    }
    return {
      for (final it in recipes)
        it.id: Meal(ingredients[it.id] ?? const [])
            .portion(it.portions)[Nutrient.calories],
    };
  }

  Future<SavedRecipe> read(String id) => _read(_store.select, id);

  /// Makes the open meal [mealId] a recipe. Its page and the list have it from
  /// then on, and no meal is open.
  Future<void> save(String mealId, String name, {int? portions}) =>
      _store.write(
        (change) => change.update(SyncedTable.recipe, mealId, {
          'kind': 'saved',
          'name': name,
          'portions': ?portions,
        }),
      );

  Future<void> rename(String id, String name) => _store.write(
    (change) => change.update(SyncedTable.recipe, id, {'name': name}),
  );

  /// Returns the id of the new recipe. Changes that nobody has kept yet are not
  /// in it.
  Future<String> copy(String id, String name) => _store.write((change) async {
    final recipe = await _row(change.select, id);
    final copy = await change.insert(SyncedTable.recipe, {
      'kind': 'saved',
      'origin_id': id,
      'name': name,
      for (final column in _copied) column: recipe[column],
    });
    await _copyIngredients(change, from: id, to: copy);
    return copy;
  });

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
    final before = {
      for (final row in await _ingredients(change.select, id)) _place(row): row,
    };
    for (final row in await _ingredients(change.select, draftId)) {
      final old = before.remove(_place(row));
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
      'portions': portions ?? draft['portions'],
      'finished_weight_g': draft['finished_weight_g'],
    });
    await change.delete(SyncedTable.recipe, draftId);
  });

  /// The copy [draftId] goes to the bin, and the recipe stays as it is.
  Future<void> forget(String draftId) =>
      _store.write((change) => change.delete(SyncedTable.recipe, draftId));

  static const _copied = ['portions', 'meals_per_day', 'finished_weight_g'];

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
  static Object _place(Map<String, Object?> row) =>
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
