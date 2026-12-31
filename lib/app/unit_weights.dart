// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/food_uses.dart';
import '../data/product_store.dart';
import '../data/store_exception.dart';
import '../data/unit_weight_store.dart';
import '../domain/kitchen_unit.dart';
import 'own_foods.dart';

/// Where the weight of a piece or a spoon comes from.
enum WeightOrigin {
  /// Worked out from the USDA's data.
  source,

  /// Estimated by us.
  estimate,

  /// Typed in by the user.
  own,

  /// What an ingredient was put in with, if that is none of the others now.
  asPutIn,

  /// The same for something eaten.
  asLogged,
}

typedef UnitWeight = ({
  double grams,
  WeightOrigin origin,

  /// What one is, where that is not plain.
  List<SizeNote> size,
});

/// Those of [size] that hold for any weight of one, not only for ours.
List<SizeNote> sizeOfAny(List<SizeNote>? size) => [
  for (final it in size ?? const <SizeNote>[])
    if (it.isOfFood) it,
];

/// What one piece or spoon of each food weighs, as all pages see it: the user's
/// own weights first, then those of our list. A change throws a
/// [StoreException] if it could not be stored; nothing has changed then.
class UnitWeights extends ChangeNotifier {
  UnitWeights(AppDatabase store, this._foods)
    : _database = store,
      _store = UnitWeightStore(store);

  final AppDatabase _database;
  final UnitWeightStore _store;
  final OwnFoods _foods;

  var _own = <String, Map<KitchenUnit, double>>{};
  EntryHabits _habits = noHabits;
  StoreProblem? _problem;
  var _isDisposed = false;

  /// Why the user's own weights could not be read. Those of our list count
  /// then, which the page has to say.
  StoreProblem? get problem => _problem;

  Future<void> load() async {
    try {
      final own = <String, Map<KitchenUnit, double>>{};
      for (final it in await _store.readAll()) {
        (own[it.code] ??= {})[it.unit] = it.grams;
      }
      _own = own;
      _problem = null;
    } catch (error) {
      _problem = asStoreException(error).problem;
    }
    notifyListeners();
  }

  /// How the user has entered amounts so far. If it can't be read, what was
  /// known before is good enough.
  Future<void> loadHabits() async {
    try {
      _habits = await readEntryHabits(_database);
    } catch (_) {
      // See above.
    }
  }

  /// All units that the food with this [code] can be entered in, in the order
  /// of [KitchenUnit]. Empty if nobody knows what a piece of it weighs. [ours]
  /// says what would count without the weights that the user has given to this
  /// very food.
  Map<KitchenUnit, UnitWeight> of(
    FoodCatalogue basic,
    String code, {
    bool ours = false,
  }) {
    final found = <KitchenUnit, UnitWeight>{};
    for (final (i, its) in _kin(code).indexed) {
      for (final MapEntry(key: unit, value: grams)
          in (ours && i == 0 ? const <KitchenUnit, double>{} : ownOf(its))
              .entries) {
        found[unit] ??= (
          grams: grams,
          origin: WeightOrigin.own,
          size: sizeOfAny(basic.kitchenWeights.of(_kin(its).last)[unit]?.size),
        );
      }
      for (final MapEntry(key: unit, value: it)
          in basic.kitchenWeights.of(its).entries) {
        found[unit] ??= (
          grams: it.grams,
          origin: it.isFromSource ? WeightOrigin.source : WeightOrigin.estimate,
          size: it.size,
        );
      }
    }
    return {for (final unit in KitchenUnit.values) unit: ?found[unit]};
  }

  /// The food with this [code], and the ones it was copied from: a copy is as
  /// heavy as that food, also a copy of a copy.
  Iterable<String> _kin(String code) sync* {
    String? next = code;
    for (var i = 0; next != null && i < 20; i++) {
      yield next;
      final food = _foods.withCode(next);
      next = food?.copiedFromSource == null
          ? null
          : foodCode(food!.copiedFromSource!, food.copiedFromKey!);
    }
  }

  /// Those the user has given to this very food.
  Map<KitchenUnit, double> ownOf(String code) => _own[code] ?? const {};

  /// Whether the user has given one to a scanned product.
  bool get hasOfProducts => _own.entries.any(
    (it) =>
        it.value.isNotEmpty &&
        it.key.startsWith(foodCode(Product.sourceName, '')),
  );

  /// The unit in which the page of a food opens, null for grams: as the food
  /// was entered last. One that is new begins with grams if somebody lately
  /// weighed most of the foods that could have been entered otherwise, else
  /// with one of its likeliest unit.
  KitchenUnit? firstUnit(FoodCatalogue basic, String code) {
    final units = of(basic, code).keys;
    if (units.isEmpty) return null;
    if (_habits.last.containsKey(code)) {
      final unit = _habits.last[code];
      if (unit == null || units.contains(unit)) return unit;
    } else {
      final lately = _habits.lately
          .where((it) => of(basic, it.code).isNotEmpty)
          .take(_someFoods);
      final weighed = lately.where((it) => it.unit == null).length;
      if (weighed * 2 > lately.length) return null;
    }
    return _kin(code)
            .map(basic.kitchenWeights.firstOf)
            .where(units.contains)
            .firstOrNull ??
        KitchenUnit.likeliest(units);
  }

  /// So many foods say what somebody does lately.
  static const _someFoods = 5;

  /// Null takes a weight away. Refused as long as the user's own can't be read:
  /// nobody shall write over one without seeing it.
  Future<void> set(Food food, Map<KitchenUnit, double?> weights) async {
    if (_problem case final problem?) throw StoreException(problem);
    await _store.set(food, weights);
    final its = _own[food.code] ??= {};
    for (final MapEntry(key: unit, value: grams) in weights.entries) {
      if (grams == null) {
        its.remove(unit);
      } else {
        its[unit] = grams;
      }
    }
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
