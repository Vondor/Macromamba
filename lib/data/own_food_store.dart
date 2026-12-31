// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import 'app_database.dart';
import 'food.dart';
import 'nutrients.dart';
import 'product_store.dart';
import 'store_exception.dart';
import 'stored_values.dart';
import 'tables.dart';

/// A food of the user, a row of `food` (docs/DATA_FORMAT.md).
final class OwnFood implements Food {
  OwnFood._(
    this.id,
    this.name,
    this._nutrients, {
    this.barcode,
    this.copiedFromSource,
    this.copiedFromKey,
    this._valuesPer,
  });

  final String id;
  final String name;
  final String _nutrients;

  /// Of the package whose values it has, as it is stored. Null if it was not
  /// made after a scan.
  final String? barcode;

  /// The food it was copied from; both are null if it was typed in.
  final String? copiedFromSource;
  final String? copiedFromKey;

  static const sourceName = 'own';

  /// As in the column.
  final String? _valuesPer;

  /// Whether its values are those of a package, which has them for 100 g or,
  /// on a drink, for 100 ml.
  bool get isFromPackage =>
      barcode != null || copiedFromSource == Product.sourceName;

  @override
  bool? get isPer100Millilitres =>
      readsPerMillilitres(_valuesPer, isFromPackage: isFromPackage);

  @override
  String get source => sourceName;

  @override
  String get key => id;

  @override
  late final String code = foodCode(source, key);

  /// Read when asked for: a long list shows only some at a time.
  @override
  late final Nutrients per100Grams = decodeAmounts(_nutrients);
}

/// What a food is in: the names of the [recipes], and whether it is in the
/// open meal of the tab Cook. A recipe that somebody has begun to change counts
/// once, also if the food is only in the changes.
typedef FoodUsers = ({List<String> recipes, bool isInOpenMeal});

/// Reads and writes the user's own foods. All of a change happens or nothing,
/// and all throw a StoreException.
final class OwnFoodStore {
  const OwnFoodStore(this._store);

  final AppDatabase _store;

  static const _source = OwnFood.sourceName;

  /// All that are not in the bin, in no order.
  Future<List<OwnFood>> readAll() async => [
    for (final row in await _store.select('''
SELECT id, name, barcode, copied_from_source, copied_from_key, nutrients,
    values_per FROM food
  WHERE deleted_at IS NULL'''))
      OwnFood._(
        row['id']! as String,
        row['name']! as String,
        row['nutrients']! as String,
        barcode: row['barcode'] as String?,
        copiedFromSource: row['copied_from_source'] as String?,
        copiedFromKey: row['copied_from_key'] as String?,
        valuesPer: row['values_per'] as String?,
      ),
  ];

  /// If it [takesPlace], every ingredient made of [copyOf] is one of the new
  /// food from then on, as after a [change] of that. If nobody says for what the
  /// values are, that stays as it is known of [copyOf].
  Future<OwnFood> add(
    String name,
    Nutrients per100Grams, {
    Food? copyOf,
    String? barcode,
    bool takesPlace = false,
    bool? isPer100Millilitres,
  }) => _store.write((change) async {
    final nutrients = encodeAmounts(per100Grams);
    final from = await _originOf(change, copyOf);
    final valuesPer = storedPer(
      isPer100Millilitres ?? copyOf?.isPer100Millilitres,
      isFromPackage: barcode != null || from.source == Product.sourceName,
    );
    final id = await change.insert(SyncedTable.food, {
      'name': name,
      'nutrients': nutrients,
      'barcode': barcode,
      'copied_from_source': from.source,
      'copied_from_key': from.key,
      'values_per': valuesPer,
    });
    for (final MapEntry(key: unit, value: grams) in from.weights.entries) {
      await change.insert(SyncedTable.unitWeight, {
        'unit': unit,
        'food_source': _source,
        'food_key': id,
        'grams': grams,
      });
    }
    if (takesPlace && copyOf != null) {
      for (final row in await change.select(
        'SELECT id FROM recipe_ingredient '
        'WHERE food_source = ? AND food_key = ?',
        [copyOf.source, copyOf.key],
      )) {
        await change.copyFoodInto(
          row['id']! as String,
          food: (source: _source, key: id),
          foodName: name,
          nutrients: nutrients,
        );
      }
    }
    return OwnFood._(
      id,
      name,
      nutrients,
      barcode: barcode == null ? null : storedBarcode(barcode),
      copiedFromSource: from.source,
      copiedFromKey: from.key,
      valuesPer: valuesPer,
    );
  });

  /// What a copy of [food] takes from it, so that it still knows its pieces and
  /// spoons when that one is erased: the user's own weights by unit, and as its
  /// origin the basic food or the product at the end of all copies. If there is
  /// none, the origin is [food] itself.
  static Future<({String? source, String? key, Map<String, Object?> weights})>
  _originOf(Change change, Food? food) async {
    final weights = <String, Object?>{};
    var (source, key) = (food?.source, food?.key);
    for (var i = 0; source == _source && i < 20; i++) {
      for (final row in await change.select(
        'SELECT unit, grams FROM unit_weight '
        'WHERE food_source = ? AND food_key = ? AND deleted_at IS NULL',
        [source, key],
      )) {
        weights.putIfAbsent(row['unit']! as String, () => row['grams']);
      }
      // Also from the bin.
      final row = (await change.select(
        'SELECT copied_from_source, copied_from_key FROM food WHERE id = ?',
        [key],
      )).firstOrNull;
      source = row?['copied_from_source'] as String?;
      key = row?['copied_from_key'] as String?;
    }
    final isOther = source != null && source != _source;
    return (
      source: isOther ? source : food?.source,
      key: isOther ? key : food?.key,
      weights: weights,
    );
  }

  /// Every ingredient made of the food takes over the new name and values, also
  /// those in the bin, which can come back. That is no edit of their recipes,
  /// and their amounts and finished weights stay. If nobody says for what the
  /// values are, that stays as it is known.
  Future<OwnFood> change(
    OwnFood food,
    String name,
    Nutrients per100Grams, {
    bool? isPer100Millilitres,
  }) => _store.write((change) async {
    final rows = await change.select(
      'SELECT nutrients FROM food WHERE id = ? AND deleted_at IS NULL',
      [food.id],
    );
    if (rows.isEmpty) throw const StoreException(StoreProblem.other);
    final nutrients = encodeNutrients({
      // What a later version may have stored and this one does not know.
      for (final MapEntry(:key, :value) in decodeNutrients(
        rows.single['nutrients']! as String,
      ).entries)
        if (Nutrient.withCode(key) == null) key: value,
      ...decodeNutrients(encodeAmounts(per100Grams)),
    });
    final valuesPer = storedPer(
      isPer100Millilitres ?? food.isPer100Millilitres,
      isFromPackage: food.isFromPackage,
    );
    await change.update(SyncedTable.food, food.id, {
      'name': name,
      'nutrients': nutrients,
      'values_per': valuesPer,
    });
    for (final row in await change.select(
      '''
SELECT id FROM recipe_ingredient WHERE food_source = ? AND food_key = ?
  AND (food_name <> ? OR nutrients <> ?)''',
      [_source, food.id, name, nutrients],
    )) {
      await change.copyFoodInto(
        row['id']! as String,
        foodName: name,
        nutrients: nutrients,
      );
    }
    return OwnFood._(
      food.id,
      name,
      nutrients,
      barcode: food.barcode,
      copiedFromSource: food.copiedFromSource,
      copiedFromKey: food.copiedFromKey,
      valuesPer: valuesPer,
    );
  });

  /// Into the bin. What it is in keeps its own copy of the name and values.
  Future<void> delete(OwnFood food) =>
      _store.write((change) => change.delete(SyncedTable.food, food.id));

  Future<void> restore(OwnFood food) => bringBack(food.id);

  /// With the name it had, also if another food has taken that meanwhile. But if
  /// another one stands for its package by now, it comes back without the
  /// barcode: only one can be what a scan finds, and that stays the newer one.
  Future<void> bringBack(String id) => _store.write((change) async {
    final isTaken = (await change.select(
      '''
SELECT 1 FROM food f JOIN food o ON o.barcode = f.barcode AND o.id <> f.id
  WHERE f.id = ? AND o.deleted_at IS NULL''',
      [id],
    )).isNotEmpty;
    if (isTaken) await change.update(SyncedTable.food, id, {'barcode': null});
    await change.restore(SyncedTable.food, id);
  });

  /// Nothing that lies in the bin counts. Also for a product.
  Future<FoodUsers> usersOf(Food food) async {
    final rows = await _store.select(
      '''
SELECT DISTINCT IFNULL(o.id, r.id) AS id, IFNULL(o.name, r.name) AS name,
    r.kind = 'draft' AND r.origin_id IS NULL AS is_open
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  LEFT JOIN recipe o ON r.kind = 'draft' AND o.id = r.origin_id
  WHERE i.food_source = ? AND i.food_key = ? AND i.deleted_at IS NULL
    AND r.deleted_at IS NULL AND r.kind <> 'older' AND o.deleted_at IS NULL''',
      [food.source, food.key],
    );
    return (
      recipes: [
        for (final row in rows)
          if (row['is_open'] == 0) row['name'] as String? ?? '',
      ],
      isInOpenMeal: rows.any((row) => row['is_open'] == 1),
    );
  }
}
