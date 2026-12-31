// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import 'food.dart';
import 'open_meal.dart';
import 'own_food_store.dart';

/// One meal that is changed without storing any of it, so that the pages of a
/// meal can also ask what is different in one pot. It follows the same rules as
/// [OpenMealStore].
final class LooseMealStore implements OpenMealStore {
  LooseMealStore(this._meal)
    : _nextPosition =
          1 +
          _meal.ingredients.fold(
            -1,
            (last, it) => it.position > last ? it.position : last,
          );

  OpenMeal _meal;
  int _nextPosition;
  final _takenOut = <OpenIngredient>[];

  Future<OpenMeal> _become({
    List<OpenIngredient>? ingredients,
    int? portions,
    bool changesPot = false,
    Weighing? weighing,
  }) async {
    final before = portions == null ? _meal : _meal.withPortions(portions);
    OpenMeal made(double? grams) => OpenMeal(
      id: before.id,
      portions: before.portions,
      mealsPerDay: before.mealsPerDay,
      finishedGrams: grams,
      ingredients: ingredients ?? before.ingredients,
      note: before.note,
    );
    final after = made(before.finishedGrams);
    return _meal = !changesPot
        ? after
        : made(after.pot == weighing?.pot ? weighing!.grams : null);
  }

  static OpenIngredient _with(
    OpenIngredient it, {
    Food? food,
    String? name,
    (double, Entered?)? amount,
  }) => OpenIngredient(
    id: it.id,
    position: it.position,
    foodSource: food?.source ?? it.foodSource,
    foodKey: food?.key ?? it.foodKey,
    foodName: name ?? it.foodName,
    ingredient: Ingredient(
      per100Grams: food?.per100Grams ?? it.ingredient.per100Grams,
      grams: amount?.$1 ?? it.grams,
    ),
    entered: amount == null ? it.entered : amount.$2,
  );

  List<OpenIngredient> _replaced(
    String id,
    OpenIngredient Function(OpenIngredient it) change,
  ) => [for (final it in _meal.ingredients) it.id == id ? change(it) : it];

  /// Its new name and values count in this meal too. [before] is the food that
  /// it took the place of, if it is another one.
  void foodChanged(OwnFood food, {Food? before}) {
    final Food(:source, :key) = before ?? food;
    OpenIngredient changed(OpenIngredient it) =>
        it.foodSource == source && it.foodKey == key
        ? _with(it, food: food, name: food.name)
        : it;
    _become(ingredients: [..._meal.ingredients.map(changed)]).ignore();
    final out = [..._takenOut.map(changed)];
    _takenOut
      ..clear()
      ..addAll(out);
  }

  @override
  Future<OpenMeal> readAgain(String id) async => _meal;

  @override
  Future<OpenMeal> add(
    String id,
    NewIngredient ingredient, {
    Entered? entered,
    int? portions,
    Weighing? weighing,
  }) {
    final position = _nextPosition++;
    return _become(
      ingredients: [
        ..._meal.ingredients,
        OpenIngredient(
          id: '$id added $position',
          position: position,
          foodSource: ingredient.foodSource,
          foodKey: ingredient.foodKey,
          foodName: ingredient.foodName,
          ingredient: Ingredient(
            per100Grams: ingredient.per100Grams,
            grams: ingredient.grams,
          ),
          entered: entered,
        ),
      ],
      portions: portions,
      changesPot: true,
      weighing: weighing,
    );
  }

  @override
  Future<OpenMeal> setGrams(
    String id,
    String ingredientId,
    double grams, {
    Entered? entered,
    int? portions,
    Weighing? weighing,
  }) => _become(
    ingredients: _replaced(
      ingredientId,
      (it) => _with(it, amount: (grams, entered)),
    ),
    portions: portions,
    changesPot: true,
    weighing: weighing,
  );

  @override
  Future<OpenMeal> setFood(
    String id,
    String ingredientId,
    Food food,
    String name, {
    int? portions,
  }) => _become(
    ingredients: _replaced(
      ingredientId,
      (it) => _with(it, food: food, name: name),
    ),
    portions: portions,
  );

  @override
  Future<OpenMeal> takeOut(
    String id,
    String ingredientId, {
    int? portions,
    Weighing? weighing,
  }) {
    _takenOut.addAll(_meal.ingredients.where((it) => it.id == ingredientId));
    return _become(
      ingredients: [
        for (final it in _meal.ingredients)
          if (it.id != ingredientId) it,
      ],
      portions: portions,
      changesPot: true,
      weighing: weighing,
    );
  }

  @override
  Future<OpenMeal> putBack(
    String id,
    String ingredientId, {
    int? portions,
    Weighing? weighing,
  }) {
    final back = [..._takenOut.where((it) => it.id == ingredientId)];
    _takenOut.removeWhere((it) => it.id == ingredientId);
    return _become(
      ingredients: [..._meal.ingredients, ...back]
        ..sort((a, b) => a.position.compareTo(b.position)),
      portions: portions,
      changesPot: true,
      weighing: weighing,
    );
  }

  @override
  Future<OpenMeal> setPortions(String id, int portions) =>
      _become(portions: portions);

  @override
  Future<OpenMeal> setDivision(String id, Division division) async =>
      _meal = _meal.withDivision(division);

  @override
  Future<OpenMeal> setAmounts(
    String id,
    OpenMeal scaled, {
    Weighing? weighing,
  }) {
    _meal = _meal.withDivision((
      portions: scaled.portions,
      mealsPerDay: scaled.mealsPerDay,
    ));
    return _become(
      ingredients: scaled.ingredients,
      changesPot: true,
      weighing: weighing,
    );
  }

  @override
  Future<OpenMeal> setFinishedGrams(
    String id,
    double? grams, {
    int? portions,
  }) => _become(
    portions: portions,
    changesPot: true,
    weighing: grams == null ? null : (grams: grams, pot: _meal.pot),
  );

  /// A pot has no note of its own, so nobody can ask for that.
  @override
  Future<OpenMeal> setNote(String id, String? note, {int? portions}) =>
      throw UnsupportedError('a loose meal has no note');

  /// There is only the one meal, and it is never put away.
  static Never _onlyOne() => throw UnsupportedError('a loose meal is only one');

  @override
  Future<OpenMeal?> read() => _onlyOne();

  @override
  Future<OpenMeal?> readEarlier() => _onlyOne();

  @override
  Future<OpenMeal> start(
    NewIngredient ingredient, {
    int? openPortions,
    Entered? entered,
    String? folderId,
  }) => _onlyOne();

  @override
  Future<OpenMeal> bringBack(String id, {int? openPortions}) => _onlyOne();
}
