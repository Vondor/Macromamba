// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/open_meal.dart';
import '../data/store_exception.dart';

/// The meal that is being cooked, as all pages see it. A change shows once it
/// is stored, so what is on the screen is there after a restart too. Only the
/// number of portions counts at once, so that quick taps add up.
///
/// Changes throw a [StoreException] if they could not be stored; nothing has
/// changed then, and the same call can be made again.
class Cooking extends ChangeNotifier {
  Cooking(AppDatabase store) : _meals = OpenMealStore(store);

  final OpenMealStore _meals;
  OpenMeal? _meal;
  OpenMeal? _earlier;
  final _takenOut = <OpenIngredient>[];

  /// The portions the user has chosen, until they are stored.
  int? _portions;
  StoreProblem? _portionsProblem;
  StoreProblem? _readProblem;
  var _isStoringPortions = false;
  var _isLoaded = false;
  var _isDisposed = false;

  /// Whether it is known if there is a meal.
  bool get isLoaded => _isLoaded;

  /// Why the meal could not be read.
  StoreProblem? get readProblem => _readProblem;

  /// Null if none was begun. It can be without ingredients, after all of them
  /// were taken out.
  OpenMeal? get meal => switch (_portions) {
    final portions? => _meal?.withPortions(portions),
    null => _meal,
  };

  /// The meal that was open before this one, if it was not empty.
  OpenMeal? get earlier => _earlier;

  /// What was taken out and can be put back.
  List<OpenIngredient> get takenOut => List.unmodifiable(_takenOut);

  /// Why the number of portions is not stored. It counts nevertheless, and is
  /// stored with the next change that works.
  StoreProblem? get portionsProblem => _portionsProblem;

  Future<void> load() async {
    try {
      _meal = await _meals.read();
      _readProblem = null;
    } catch (error) {
      _readProblem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Begins a new meal. The one before can be brought back with [goToEarlier].
  Future<void> start(NewIngredient ingredient) =>
      _replace(() => _meals.start(ingredient, openPortions: _portions));

  Future<void> goToEarlier() async {
    final earlier = _earlier;
    if (earlier == null) return;
    await _replace(() => _meals.bringBack(earlier.id, openPortions: _portions));
  }

  Future<void> _replace(Future<OpenMeal> Function() action) async {
    // Otherwise a meal that could not be read would be put away unseen.
    if (_readProblem != null) {
      _meal = await _meals.read();
      _readProblem = null;
    }
    final before = meal;
    _meal = await action();
    _earlier = before == null || before.ingredients.isEmpty ? null : before;
    _portions = null;
    _portionsProblem = null;
    _readProblem = null;
    _takenOut.clear();
    notifyListeners();
  }

  Future<void> add(NewIngredient ingredient) =>
      _change((id, portions) => _meals.add(id, ingredient, portions: portions));

  Future<void> setGrams(OpenIngredient ingredient, double grams) => _change(
    (id, portions) =>
        _meals.setGrams(id, ingredient.id, grams, portions: portions),
  );

  Future<void> takeOut(OpenIngredient ingredient) async {
    await _change(
      (id, portions) => _meals.takeOut(id, ingredient.id, portions: portions),
      () {
        if (_takenOut.every((it) => it.id != ingredient.id)) {
          _takenOut.add(ingredient);
        }
      },
    );
  }

  Future<void> putBack(OpenIngredient ingredient) => _change(
    (id, portions) => _meals.putBack(id, ingredient.id, portions: portions),
    () => _takenOut.removeWhere((it) => it.id == ingredient.id),
  );

  /// Takes away what [putBack] could bring back, because its page was left.
  void forgetTakenOut() => _takenOut.clear();

  Future<void> _change(
    Future<OpenMeal> Function(String id, int? portions) action, [
    VoidCallback? andThen,
  ]) async {
    final portions = _portions;
    _meal = await action(_meal!.id, portions);
    andThen?.call();
    if (_portions == portions) _forgetPortions();
    notifyListeners();
  }

  /// Counts at once. Whether it could be stored says [portionsProblem].
  Future<void> setPortions(int portions) async {
    if (portions == meal?.portions) return;
    _portions = portions;
    notifyListeners();
    await _storePortions();
  }

  /// One at a time, and only the last number of several quick ones.
  Future<void> _storePortions() async {
    if (_isStoringPortions) return;
    _isStoringPortions = true;
    try {
      while (_portions != null) {
        final (id, portions) = (_meal!.id, _portions!);
        try {
          final stored = await _meals.setPortions(id, portions);
          if (_meal?.id != id) break;
          _meal = stored;
          if (_portions == portions) _forgetPortions();
        } catch (error) {
          if (_portions != portions) continue;
          _portionsProblem = asStoreException(error).problem;
          break;
        }
      }
    } finally {
      _isStoringPortions = false;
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
