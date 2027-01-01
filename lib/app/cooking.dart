// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/food.dart';
import '../data/loose_meal.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/store_exception.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/units.dart';

/// The meal that is being cooked, as all pages see it. A change shows once it
/// is stored, so what is on the screen is there after a restart too. Only the
/// number of portions counts at once, so that quick taps add up.
///
/// Changes run one after the other, in the order in which they were asked for.
/// They throw a [StoreException] if they could not be stored; nothing has
/// changed then, and the same call can be made again.
class Cooking extends ChangeNotifier {
  Cooking(AppDatabase store) : _meals = OpenMealStore(store);

  /// For [draft], the copy in which a recipe is changed. The meal of the tab
  /// Cook has nothing to do with it.
  Cooking.ofRecipe(AppDatabase store, OpenMeal draft)
    : _meals = OpenMealStore(store),
      _meal = draft,
      _isLoaded = true;

  /// For [meal], of which nothing is stored: a recipe with other amounts for
  /// one pot. It is gone with the page that asks for them.
  Cooking.loose(OpenMeal meal)
    : _meals = LooseMealStore(meal),
      _meal = meal,
      _isLoaded = true;

  final OpenMealStore _meals;
  OpenMeal? _meal;
  OpenMeal? _earlier;
  final _takenOut = <OpenIngredient>[];

  /// The weighing that a change of the pot has made useless.
  Weighing? _outdated;

  /// Whether the pot was empty since, or cooked for more or fewer people. What
  /// is in it then is another meal.
  var _isOtherPot = false;

  /// The meal before [cookFor] gave it other amounts, and what it was after
  /// that. As long as it still is that, the next number is worked out from what
  /// was there before, not from rounded amounts.
  ({OpenMeal before, String after})? _scaled;

  /// The portions the user has chosen, until they are stored.
  int? _portions;
  StoreProblem? _portionsProblem;
  StoreProblem? _readProblem;
  var _isReplacing = false;
  Future<void> _last = Future.value();
  var _isLoaded = false;
  var _isDisposed = false;

  /// Whether it is known if there is a meal.
  bool get isLoaded => _isLoaded;

  /// Why the meal could not be read.
  StoreProblem? get readProblem => _readProblem;

  /// Null if none was begun, or it was handed over. It can be without ingredients, after all of them
  /// were taken out.
  OpenMeal? get meal => switch (_portions) {
    final portions? => _meal?.withPortions(portions),
    null => _meal,
  };

  /// The unfinished meal to go back to, also after a restart. It always has
  /// foods or a note in it.
  OpenMeal? get earlier => _earlier;

  /// What was taken out and can be put back.
  List<OpenIngredient> get takenOut => List.unmodifiable(_takenOut);

  /// What the finished meal weighed before its ingredients were changed. It no
  /// longer counts, but the user may know that it still holds, for example
  /// after correcting a typing mistake. Null after a new weight, once the pot
  /// was empty, and if the same is in it again: then the weight counts again.
  double? get outdatedGrams => _isOtherPot ? null : _outdated?.grams;

  /// Why the number of portions is not stored. It counts nevertheless, and is
  /// stored with the next change that works.
  StoreProblem? get portionsProblem => _portionsProblem;

  /// Runs the changes strictly one after the other, so that each begins with
  /// what the one before has left. One that fails does not hold up the next.
  Future<T> _inTurn<T>(Future<T> Function() change) {
    final mine = _last.then((_) => change());
    _last = mine.then((_) {}, onError: (_) {});
    return mine;
  }

  Future<void> load() => _inTurn(() async {
    try {
      final meal = await _meals.read();
      _earlier = await _meals.readEarlier();
      _meal = meal;
      _readProblem = null;
    } catch (error) {
      _readProblem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  });

  /// Begins a new meal. The one before can be brought back with [goToEarlier].
  /// [entered] says how the amount was entered, if not in grams, here and in
  /// the other changes. With [folderId] it goes in that folder once it is saved.
  Future<void> start(
    NewIngredient ingredient, {
    Entered? entered,
    String? folderId,
  }) => _replace(
    (portions) => _meals.start(
      ingredient,
      entered: entered,
      openPortions: portions,
      folderId: folderId,
    ),
  );

  Future<void> goToEarlier() => _replace(
    (portions) => switch (_earlier) {
      final earlier? => _meals.bringBack(earlier.id, openPortions: portions),
      null => throw const StoreException(StoreProblem.other),
    },
  );

  /// Brings the unfinished meal [id] back from the bin. The one that is open
  /// goes there.
  Future<void> bringBack(String id) =>
      _replace((portions) => _meals.bringBack(id, openPortions: portions));

  /// The bin was emptied, so there is nothing to go back to and nothing to put
  /// back.
  Future<void> binEmptied() => _inTurn(() async {
    _earlier = null;
    _takenOut.clear();
    notifyListeners();
  });

  Future<void> _replace(Future<OpenMeal> Function(int? portions) action) =>
      _inTurn(() async {
        _isReplacing = true;
        try {
          // Otherwise a meal that could not be read would be put away unseen.
          if (_readProblem != null) {
            _meal = await _meals.read();
            _readProblem = null;
          }
          final before = meal;
          _meal = await action(_portions);
          _earlier = await _readEarlierAfter(before);
          _forgetPortions();
          _takenOut.clear();
          _outdated = null;
        } finally {
          _isReplacing = false;
        }
        notifyListeners();
      });

  /// Runs [action], after which the meal is no longer the open one, for example
  /// because it became a recipe. It gets the meal's id, and the portions if they
  /// are not stored yet.
  Future<T> handOver<T>(Future<T> Function(String id, int? portions) action) =>
      _inTurn(() async {
        _isReplacing = true;
        final T result;
        try {
          result = await action(_meal!.id, _portions);
          _meal = null;
          _forgetPortions();
          _takenOut.clear();
          _outdated = null;
        } finally {
          _isReplacing = false;
        }
        notifyListeners();
        return result;
      });

  /// The new meal is stored already, so a failure here must not look like one
  /// of the change.
  Future<OpenMeal?> _readEarlierAfter(OpenMeal? before) async {
    try {
      return await _meals.readEarlier();
    } catch (_) {
      if (before != null && before.hasContent) return before;
      return _earlier?.id == _meal?.id ? null : _earlier;
    }
  }

  Future<void> add(NewIngredient ingredient, {Entered? entered}) => _change(
    (id, portions, weighing) => _meals.add(
      id,
      ingredient,
      entered: entered,
      portions: portions,
      weighing: weighing,
    ),
  );

  Future<void> setGrams(
    OpenIngredient ingredient,
    double grams, {
    Entered? entered,
  }) => _change(
    (id, portions, weighing) => _meals.setGrams(
      id,
      ingredient.id,
      grams,
      entered: entered,
      portions: portions,
      weighing: weighing,
    ),
  );

  /// Makes [ingredient] one of [food], with the same amount.
  Future<void> setFood(OpenIngredient ingredient, Food food, String name) =>
      _change(
        (id, portions, _) =>
            _meals.setFood(id, ingredient.id, food, name, portions: portions),
      );

  /// The store has given the ingredients made of [food] its new name and
  /// values. [before] is the food that it took the place of, if it is another
  /// one.
  Future<void> foodChanged(OwnFood food, {Food? before}) => _inTurn(() async {
    final Food(:source, :key) = before ?? food;
    for (final (i, it) in _takenOut.indexed) {
      if (it.foodSource != source || it.foodKey != key) continue;
      _takenOut[i] = OpenIngredient(
        id: it.id,
        position: it.position,
        foodSource: food.source,
        foodKey: food.key,
        foodName: food.name,
        ingredient: Ingredient(per100Grams: food.per100Grams, grams: it.grams),
        entered: it.entered,
      );
    }
    if (_outdated case final weighing? when before != null) {
      // The same is in the pot, only by another name.
      final old = '$source $key ';
      _outdated = (
        grams: weighing.grams,
        pot: ([
          for (final it in weighing.pot.split('\n'))
            it.startsWith(old)
                ? '${food.source} ${food.key} ${it.substring(old.length)}'
                : it,
        ]..sort()).join('\n'),
      );
    }
    if (_meals case final LooseMealStore loose) {
      loose.foodChanged(food, before: before);
    }
    if (_meal case final before?) _meal = await _meals.readAgain(before.id);
    notifyListeners();
  });

  Future<void> takeOut(OpenIngredient ingredient) async {
    await _change(
      (id, portions, weighing) => _meals.takeOut(
        id,
        ingredient.id,
        portions: portions,
        weighing: weighing,
      ),
      () {
        if (_takenOut.every((it) => it.id != ingredient.id)) {
          _takenOut.add(ingredient);
        }
      },
    );
  }

  Future<void> putBack(OpenIngredient ingredient) => _change(
    (id, portions, weighing) => _meals.putBack(
      id,
      ingredient.id,
      portions: portions,
      weighing: weighing,
    ),
    () => _takenOut.removeWhere((it) => it.id == ingredient.id),
  );

  /// What the whole pot weighs after cooking; null takes the weight away. Any
  /// change of the ingredients does so too ([outdatedGrams]).
  Future<void> setFinishedGrams(double? grams) => _change(
    (id, portions, _) => _meals.setFinishedGrams(id, grams, portions: portions),
    () => _outdated = null,
  );

  /// What the user has written about the meal, as `tidyNote` makes it; null takes
  /// the note away.
  Future<void> setNote(String? note) => _change(
    (id, portions, _) => _meals.setNote(id, note, portions: portions),
  );

  /// Takes away what [putBack] could bring back, because its page was left.
  void forgetTakenOut() => _takenOut.clear();

  Future<void> _change(
    Future<OpenMeal> Function(String id, int? portions, Weighing? weighing)
    action, [
    VoidCallback? andThen,
  ]) => _inTurn(() async {
    final portions = _portions;
    // The meal that is open now, not the one when this was asked for.
    final before = _meal!;
    final weighing = switch (before.finishedGrams) {
      final grams? => (grams: grams, pot: before.pot),
      null => _outdated,
    };
    final after = _meal = await action(before.id, portions, weighing);
    _outdated = after.finishedGrams == null ? weighing : null;
    _isOtherPot =
        after.ingredients.isEmpty ||
        (_isOtherPot && before.finishedGrams == null);
    andThen?.call();
    if (_portions == portions) _forgetPortions();
    notifyListeners();
  });

  /// Counts at once. Whether it could be stored says [portionsProblem]. Does
  /// nothing while another meal is taking the place of this one.
  Future<void> setPortions(int portions) async {
    if (_isReplacing || _meal == null || portions == meal?.portions) return;
    _portions = portions;
    notifyListeners();
    await _inTurn(_storePortions);
  }

  /// Shows once it is stored, unlike [setPortions]: the page that asks for it
  /// has a button.
  /// A number from before that could not be stored no longer counts then.
  Future<void> setDivision(Division division) =>
      _change((id, _, _) => _meals.setDivision(id, division));

  /// Cooks for another number of portions: as much more or less of everything,
  /// and a portion stays as it is. The page that asks for it has a button.
  Future<void> cookFor(Division division, {Units units = Units.standard}) {
    late ({OpenMeal before, String after}) scaled;
    return _change(
      (id, _, weighing) {
        final now = meal!;
        final before = switch (_scaled) {
          (:final before, :final after) when after == _amounts(now) => before,
          _ => now,
        };
        final amounts = {
          for (final it in before.scaledTo(division, units: units).ingredients)
            it.id: it,
        };
        final next = now.withDivision(division).withIngredients([
          for (final it in now.ingredients)
            it.withAmount(amounts[it.id]!.grams, amounts[it.id]!.entered),
        ]);
        scaled = (before: before, after: _amounts(next));
        return _meals.setAmounts(id, next, weighing: weighing);
      },
      () {
        _scaled = scaled;
        _isOtherPot = _meal!.finishedGrams == null;
        // They would come back with the amounts for the other number.
        _takenOut.clear();
      },
    );
  }

  static String _amounts(OpenMeal meal) => [
    meal.portions,
    for (final it in meal.ingredients) '${it.id} ${it.grams} ${it.entered}',
  ].join('\n');

  /// The last number of several quick ones; for the others there is nothing
  /// left to do then.
  Future<void> _storePortions() async {
    final portions = _portions;
    if (portions == null) return;
    try {
      _meal = await _meals.setPortions(_meal!.id, portions);
      if (_portions == portions) _forgetPortions();
    } catch (error) {
      if (_portions == portions) {
        _portionsProblem = asStoreException(error).problem;
      }
    }
    notifyListeners();
  }

  void _forgetPortions() {
    _portions = null;
    _portionsProblem = null;
  }

  @override
  void notifyListeners() {
    // The store may answer after the page is gone.
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
