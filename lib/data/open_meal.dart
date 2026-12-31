// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import '../domain/grams.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/units.dart';
import 'app_database.dart';
import 'food.dart';
import 'nutrients.dart';
import 'store_exception.dart';
import 'tables.dart';

/// Any whole number of portions between these two.
const leastPortions = 1;
const mostPortions = 999;

/// How a pot is divided. [mealsPerDay] portions are eaten a day; null if it is
/// not cooked for several days.
typedef Division = ({int portions, int? mealsPerDay});

/// The columns of `recipe` for a pot divided like that. Both are always written
/// together: a number of meals a day that was chosen for other portions would
/// give a wrong number of days.
Map<String, Object?> divisionColumns(Division division) => {
  'portions': division.portions,
  'meals_per_day': division.mealsPerDay,
};

/// What goes into a meal: a food with its name and values, which are copied, and
/// how much of it. [foodSource] and [foodKey] as in docs/DATA_FORMAT.md.
typedef NewIngredient = ({
  String foodSource,
  String foodKey,
  String foodName,
  Nutrients per100Grams,
  double grams,
});

/// What a finished meal weighed, with [pot] in it ([OpenMeal.pot]).
typedef Weighing = ({double grams, String pot});

/// An ingredient as it is stored, with its own copy of the food's name and
/// values.
final class OpenIngredient {
  OpenIngredient({
    required this.id,
    required this.position,
    required this.foodSource,
    required this.foodKey,
    required this.foodName,
    required this.ingredient,
    this.entered,
  });

  final String id;
  final int position;
  final String foodSource;
  final String foodKey;

  /// The name at the time it was put in, in the language of that time.
  final String foodName;
  final Ingredient ingredient;

  /// How the amount was entered, or null if that was in grams.
  final Entered? entered;

  /// What counts, however it was entered.
  double get grams => ingredient.grams;

  /// The same food with another amount.
  OpenIngredient withAmount(double grams, Entered? entered) => OpenIngredient(
    id: id,
    position: position,
    foodSource: foodSource,
    foodKey: foodKey,
    foodName: foodName,
    ingredient: Ingredient(per100Grams: ingredient.per100Grams, grams: grams),
    entered: entered,
  );

  /// As much for [to] portions as this is for [from]. The grams are the same in
  /// all [units]; only how many cups or spoons that are is counted in them.
  OpenIngredient scaled({
    required int from,
    required int to,
    Units units = Units.standard,
  }) {
    if (from == to) return this;
    final many = entered?.scaled(from: from, to: to);
    return withAmount(switch ((entered, many)) {
      // Of a third of a piece the weight of one is the better number.
      (final one?, final many?) when one.count.thousandths % 10 != 0 =>
        math.max(
          leastGrams,
          gramsOfCount(many.count, gramsOfOne(one.count, grams)),
        ),
      _ => scaledGrams(grams, from: from, to: to),
    }, entered?.scaled(from: from, to: to, units: units));
  }
}

/// A meal as its pages show it: the unfinished one, a saved recipe, or the copy
/// in which a recipe is changed. All are rows of `recipe`
/// (docs/DATA_FORMAT.md).
final class OpenMeal {
  OpenMeal({
    required this.id,
    required this.portions,
    this.mealsPerDay,
    required this.ingredients,
    this.finishedGrams,
    this.folderId,
    this.note,
  });

  final String id;
  final int portions;

  /// How many portions somebody eats a day, never more than there are; null if
  /// the meal is not cooked for several days.
  final int? mealsPerDay;

  /// What the whole pot weighed after cooking, or null if nobody weighed it
  /// since the last change of its ingredients.
  final double? finishedGrams;

  /// The folder it is in, or null. That one may be in the bin or gone, and then
  /// it is in none.
  final String? folderId;

  /// What the user has written about it, or null. The numbers in it are only
  /// text, so they stay the same for other portions.
  final String? note;

  /// In the order in which they were put in.
  final List<OpenIngredient> ingredients;

  /// Whether there is something in it that somebody could miss.
  bool get hasContent => ingredients.isNotEmpty || note != null;

  late final _pot = Meal(ingredients.map((i) => i.ingredient));

  /// Everything in the pot. Without ingredients all of it is unknown, not 0.
  Nutrients get total => _pot.total;
  Nutrients get portion => portionIf(portions);

  /// One portion if the pot is divided into [portions].
  Nutrients portionIf(int portions) => _pot.portion(portions);

  /// What [mealsPerDay] portions have, or null without that number.
  Nutrients? get perDay => switch (mealsPerDay) {
    final meals? => _pot.perDay(mealsPerDay: meals, portions: portions),
    null => null,
  };

  /// How many days the pot lasts, or null if the portions make no whole number
  /// of days.
  int? get days => switch (mealsPerDay) {
    final meals? when portions % meals == 0 => portions ~/ meals,
    _ => null,
  };

  /// 100 g of the finished meal if the pot weighs [finishedGrams]; unknown
  /// without a weight.
  Nutrients per100GramsIf(double? finishedGrams) =>
      _pot.per100GramsFinished(finishedGrams);

  /// [grams] of the finished meal if the pot weighs [finishedGrams].
  Nutrients plateIf(double finishedGrams, {required double grams}) =>
      _pot.plate(grams: grams, finishedGrams: finishedGrams);

  /// What all ingredients weigh together.
  double get ingredientGrams => sumOfGrams(ingredients.map((it) => it.grams));

  /// Whether the finished meal can weigh [grams].
  bool canWeigh(double grams) => _pot.canWeigh(grams);

  /// Each food and its amount, whatever the order. The same for two meals only
  /// if the same is in both.
  late final String pot = ([
    for (final it in ingredients) '${it.foodSource} ${it.foodKey} ${it.grams}',
  ]..sort()).join('\n');

  /// Not for several days, as when they are stored.
  OpenMeal withPortions(int portions) =>
      withDivision((portions: portions, mealsPerDay: null));

  OpenMeal withDivision(Division division) => OpenMeal(
    id: id,
    portions: division.portions,
    mealsPerDay: division.mealsPerDay,
    ingredients: ingredients,
    finishedGrams: finishedGrams,
    folderId: folderId,
    note: note,
  );

  /// The same meal for another number of portions, with as much more of
  /// everything, so that a portion stays as it is. Always worked out from this
  /// one, so nothing adds up when it is asked for one number after the other.
  /// What the finished meal weighed was another amount.
  OpenMeal scaledTo(Division division, {Units units = Units.standard}) =>
      division.portions == portions
      ? withDivision(division)
      : OpenMeal(
          id: id,
          portions: division.portions,
          mealsPerDay: division.mealsPerDay,
          ingredients: [
            for (final it in ingredients)
              it.scaled(from: portions, to: division.portions, units: units),
          ],
          folderId: folderId,
          note: note,
        );

  /// With the amounts of [ingredients], which are for the same places.
  OpenMeal withIngredients(List<OpenIngredient> ingredients) => OpenMeal(
    id: id,
    portions: portions,
    mealsPerDay: mealsPerDay,
    ingredients: ingredients,
    finishedGrams: finishedGrams,
    folderId: folderId,
    note: note,
  );
}

/// Reads and writes the unfinished meal: the `draft` without `origin_id`. With
/// the id of a recipe's copy (RecipeStore) it changes that one. Each change is on the disk before it
/// is reported as done, and returns the meal as it is stored then: either all
/// of it happened or nothing. All throw a StoreException.
///
/// A change of the ingredients takes the finished weight away, unless they are
/// again those of the `weighing` it is given.
///
/// `LooseMealStore` does the same without the disk.
interface class OpenMealStore {
  const OpenMealStore(this._store);

  final AppDatabase _store;

  static const _open = "kind = 'draft' AND origin_id IS NULL";

  /// The meal that was open last, or null.
  Future<OpenMeal?> read() async {
    final rows = await _store.select('''
SELECT id FROM recipe WHERE $_open AND deleted_at IS NULL
  ORDER BY edited_at DESC, edited_no DESC LIMIT 1''');
    final id = rows.firstOrNull?['id'] as String?;
    return id == null ? null : readMeal(_store.select, id);
  }

  /// The unfinished meal to go back to: the one that was put away last and
  /// has any foods or a note. Neither a restart nor an empty meal hides it.
  Future<OpenMeal?> readEarlier() async {
    final rows = await _store.select('''
SELECT id FROM recipe r WHERE $_open AND deleted_at IS NOT NULL
  AND (note IS NOT NULL OR EXISTS (SELECT 1 FROM recipe_ingredient i
    WHERE i.recipe_id = r.id AND i.deleted_at IS NULL))
  ORDER BY deleted_at DESC, change_no DESC LIMIT 1''');
    final id = rows.firstOrNull?['id'] as String?;
    return id == null ? null : readMeal(_store.select, id);
  }

  /// Begins a new meal of one portion with [ingredient] in it. The one
  /// that was open goes to the bin, with [openPortions] if they are given.
  ///
  /// [entered] says how the amount was entered, if not in grams, here and in
  /// the other changes. In the folder [folderId] it is in that one as a recipe
  /// too; one that is not there any more counts as none.
  Future<OpenMeal> start(
    NewIngredient ingredient, {
    int? openPortions,
    String? folderId,
    Entered? entered,
  }) => _store.write((change) async {
    await _putAway(change, openPortions);
    final id = await change.insert(SyncedTable.recipe, {
      'kind': 'draft',
      // Not a guess such as 4, which nobody would notice.
      'portions': leastPortions,
    });
    if (folderId != null) {
      final folder = await change.select(
        'SELECT 1 FROM folder WHERE id = ? AND deleted_at IS NULL',
        [folderId],
      );
      if (folder.isNotEmpty) await change.moveRecipe(id, folderId);
    }
    await _insert(change, id, ingredient, entered);
    return readMeal(change.select, id);
  });

  /// Puts [ingredient] into the meal [id], behind all others.
  Future<OpenMeal> add(
    String id,
    NewIngredient ingredient, {
    Entered? entered,
    int? portions,
    Weighing? weighing,
  }) => _change(id, portions, (change) async {
    await _insert(change, id, ingredient, entered);
    await _checkWeight(change, id, weighing);
  });

  Future<OpenMeal> setGrams(
    String id,
    String ingredientId,
    double grams, {
    Entered? entered,
    int? portions,
    Weighing? weighing,
  }) => _changeIngredient(
    id,
    ingredientId,
    portions,
    (change) => change.update(
      SyncedTable.recipeIngredient,
      ingredientId,
      amountColumns(grams, entered),
    ),
    changesPot: true,
    weighing: weighing,
  );

  /// Makes an ingredient one of [food], with the same amount. The same is in the
  /// pot as before, only with other values, so a finished weight still counts.
  Future<OpenMeal> setFood(
    String id,
    String ingredientId,
    Food food,
    String name, {
    int? portions,
  }) => _changeIngredient(
    id,
    ingredientId,
    portions,
    (change) => change.update(SyncedTable.recipeIngredient, ingredientId, {
      'food_source': food.source,
      'food_key': food.key,
      'food_name': name,
      'nutrients': encodeAmounts(food.per100Grams),
    }),
  );

  /// The meal [id] as it is stored now.
  Future<OpenMeal> readAgain(String id) => readMeal(_store.select, id);

  /// The ingredient goes to the bin; [putBack] brings it to its old place.
  Future<OpenMeal> takeOut(
    String id,
    String ingredientId, {
    int? portions,
    Weighing? weighing,
  }) => _changeIngredient(
    id,
    ingredientId,
    portions,
    (change) => change.delete(SyncedTable.recipeIngredient, ingredientId),
    changesPot: true,
    weighing: weighing,
  );

  Future<OpenMeal> putBack(
    String id,
    String ingredientId, {
    int? portions,
    Weighing? weighing,
  }) => _changeIngredient(
    id,
    ingredientId,
    portions,
    (change) => change.restore(SyncedTable.recipeIngredient, ingredientId),
    changesPot: true,
    weighing: weighing,
  );

  /// The meal is then no longer cooked for several days, as with every number of
  /// portions that is given to the other changes: this number of portions was
  /// chosen without a number of days.
  Future<OpenMeal> setPortions(String id, int portions) =>
      _change(id, portions, (_) async {});

  Future<OpenMeal> setDivision(String id, Division division) => _change(
    id,
    null,
    (change) =>
        change.update(SyncedTable.recipe, id, divisionColumns(division)),
  );

  /// Gives every ingredient the amount that it has in [scaled], and the meal its
  /// portions.
  Future<OpenMeal> setAmounts(
    String id,
    OpenMeal scaled, {
    Weighing? weighing,
  }) => _change(id, null, (change) async {
    for (final it in scaled.ingredients) {
      await change.update(
        SyncedTable.recipeIngredient,
        it.id,
        amountColumns(it.grams, it.entered),
      );
    }
    await change.update(
      SyncedTable.recipe,
      id,
      divisionColumns((
        portions: scaled.portions,
        mealsPerDay: scaled.mealsPerDay,
      )),
    );
    await _checkWeight(change, id, weighing);
  });

  /// What the whole pot weighs after cooking; null takes the weight away.
  Future<OpenMeal> setFinishedGrams(
    String id,
    double? grams, {
    int? portions,
  }) => _change(
    id,
    portions,
    (change) =>
        change.update(SyncedTable.recipe, id, {'finished_weight_g': grams}),
  );

  /// What the user has written about the meal; null takes the note away.
  Future<OpenMeal> setNote(String id, String? note, {int? portions}) => _change(
    id,
    portions,
    (change) => change.update(SyncedTable.recipe, id, {'note': note}),
  );

  /// Brings the meal [id] back from the bin; the open one goes there, with
  /// [openPortions] if they are given.
  Future<OpenMeal> bringBack(String id, {int? openPortions}) =>
      _store.write((change) async {
        await _putAway(change, openPortions);
        await change.restore(SyncedTable.recipe, id);
        return readMeal(change.select, id);
      });

  /// [portions], if given, are stored together with what [action] does.
  Future<OpenMeal> _change(
    String id,
    int? portions,
    Future<void> Function(Change change) action,
  ) => _store.write((change) async {
    if (portions != null) {
      await change.update(SyncedTable.recipe, id, _only(portions));
    }
    await action(change);
    return readMeal(change.select, id);
  });

  /// If the pot was weighed with other ingredients in it, all values per 100 g
  /// would be wrong without a word.
  static Future<void> _checkWeight(
    Change change,
    String id,
    Weighing? weighing,
  ) async {
    final meal = await readMeal(change.select, id);
    final isSame = meal.pot == weighing?.pot;
    await change.update(SyncedTable.recipe, id, {
      'finished_weight_g': isSame ? weighing!.grams : null,
    });
  }

  /// Fails if the ingredient belongs to another meal: that one may be in the
  /// bin by now, and nobody would see the change.
  Future<OpenMeal> _changeIngredient(
    String id,
    String ingredientId,
    int? portions,
    Future<void> Function(Change change) action, {
    bool changesPot = false,
    Weighing? weighing,
  }) => _change(id, portions, (change) async {
    final found = await change.select(
      'SELECT 1 FROM recipe_ingredient WHERE id = ? AND recipe_id = ?',
      [ingredientId, id],
    );
    if (found.isEmpty) throw const StoreException(StoreProblem.other);
    await action(change);
    if (changesPot) await _checkWeight(change, id, weighing);
  });

  static Future<void> _putAway(Change change, int? portions) async {
    for (final row in await change.select(
      'SELECT id FROM recipe WHERE $_open AND deleted_at IS NULL',
    )) {
      final id = row['id']! as String;
      if (portions != null) {
        await change.update(SyncedTable.recipe, id, _only(portions));
      }
      await change.delete(SyncedTable.recipe, id);
    }
  }

  static Future<void> _insert(
    Change change,
    String id,
    NewIngredient ingredient,
    Entered? entered,
  ) async {
    // Also behind those in the bin, so that they keep their places.
    final last = await change.select(
      'SELECT MAX(position) AS last FROM recipe_ingredient WHERE recipe_id = ?',
      [id],
    );
    await change.insert(SyncedTable.recipeIngredient, {
      'recipe_id': id,
      'position': (last.single['last'] as int? ?? -1) + 1,
      'food_source': ingredient.foodSource,
      'food_key': ingredient.foodKey,
      'food_name': ingredient.foodName,
      'nutrients': encodeAmounts(ingredient.per100Grams),
      ...amountColumns(ingredient.grams, entered),
    });
  }

  static Map<String, Object?> _only(int portions) =>
      divisionColumns((portions: portions, mealsPerDay: null));
}

/// Reads with [AppDatabase.select] or [Change.select].
typedef Select = Future<List<Map<String, Object?>>> Function(
  String, [
  List<Object?>?,
]);

/// The stored number may have parts, but the pages know whole portions only.
int shownPortions(num stored) =>
    stored.round().clamp(leastPortions, mostPortions);

/// More meals a day than there are portions can come from elsewhere. That is no
/// day, and "per day" would be more than the pot has, so it does not count.
int? shownMealsPerDay(Object? stored, {required int portions}) =>
    switch (stored) {
      final int meals when meals >= 1 && meals <= portions => meals,
      _ => null,
    };

/// The row [id] of `recipe` with its ingredients, whatever kind it is.
Future<OpenMeal> readMeal(Select select, String id) async =>
    (await readMeals(select, [id])).single;

/// The same for several, which would take long one by one. In no order, and
/// without those that are gone.
Future<List<OpenMeal>> readMeals(Select select, List<String> ids) async {
  if (ids.isEmpty) return const [];
  final marks = List.filled(ids.length, '?').join(', ');
  final recipes = await select('''
SELECT id, portions, meals_per_day, finished_weight_g, folder_id, note
  FROM recipe
  WHERE id IN ($marks)''', ids);
  final ingredients = <Object?, List<OpenIngredient>>{};
  for (final row in await select('''
SELECT id, recipe_id, position, food_source, food_key, food_name, nutrients,
    amount, unit, grams
  FROM recipe_ingredient WHERE recipe_id IN ($marks) AND deleted_at IS NULL
  ORDER BY position, id''', ids)) {
    (ingredients[row['recipe_id']] ??= []).add(
      OpenIngredient(
        id: row['id']! as String,
        position: row['position']! as int,
        foodSource: row['food_source']! as String,
        foodKey: row['food_key']! as String,
        foodName: row['food_name']! as String,
        ingredient: Ingredient(
          per100Grams: decodeAmounts(row['nutrients']! as String),
          grams: (row['grams']! as num).toDouble(),
        ),
        entered: Entered.ofStored(
          row['amount'] as num?,
          row['unit']! as String,
        ),
      ),
    );
  }
  return [
    for (final row in recipes)
      if (shownPortions(row['portions']! as num) case final portions)
        OpenMeal(
          id: row['id']! as String,
          portions: portions,
          mealsPerDay: shownMealsPerDay(
            row['meals_per_day'],
            portions: portions,
          ),
          finishedGrams: (row['finished_weight_g'] as num?)?.toDouble(),
          folderId: row['folder_id'] as String?,
          note: row['note'] as String?,
          ingredients: ingredients[row['id']] ?? const [],
        ),
  ];
}
