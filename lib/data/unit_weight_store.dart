// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/kitchen_unit.dart';
import 'app_database.dart';
import 'food.dart';
import 'tables.dart';

/// A weight of the user's own: what one [unit] of the food with this [code]
/// ([foodCode]) weighs.
typedef OwnWeight = ({String code, KitchenUnit unit, double grams});

/// Reads and writes the user's own weights of pieces and spoons, the rows of
/// `unit_weight` (docs/DATA_FORMAT.md). No meal changes with them: each has its
/// own grams. All throw a StoreException.
final class UnitWeightStore {
  const UnitWeightStore(this._store);

  final AppDatabase _store;

  /// All that are in use. A unit that this version does not know is left out.
  Future<List<OwnWeight>> readAll() async => [
    for (final row in await _store.select(
      'SELECT unit, food_source, food_key, grams FROM unit_weight '
      'WHERE deleted_at IS NULL',
    ))
      if (KitchenUnit.named(row['unit']! as String) case final unit?)
        (
          code: foodCode(
            row['food_source']! as String,
            row['food_key']! as String,
          ),
          unit: unit,
          grams: (row['grams']! as num).toDouble(),
        ),
  ];

  /// Null takes a weight away, so that the one of our list counts again. All of
  /// them are stored, or none.
  Future<void> set(Food food, Map<KitchenUnit, double?> weights) =>
      _store.write((change) async {
        for (final MapEntry(key: unit, value: grams) in weights.entries) {
          final columns = {
            'unit': unit.name,
            'food_source': food.source,
            'food_key': food.key,
          };
          final id = SyncedTable.unitWeight.naturalId(columns);
          final isThere = (await change.select(
            'SELECT 1 FROM unit_weight WHERE id = ? AND deleted_at IS NULL',
            [id],
          )).isNotEmpty;
          if (grams == null) {
            if (isThere) await change.delete(SyncedTable.unitWeight, id);
          } else if (isThere) {
            await change.update(SyncedTable.unitWeight, id, {'grams': grams});
          } else {
            await change.insert(SyncedTable.unitWeight, {
              ...columns,
              'grams': grams,
            });
          }
        }
      });
}
