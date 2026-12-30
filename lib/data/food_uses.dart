// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/kitchen_unit.dart';
import '../domain/often_used.dart';
import 'app_database.dart';
import 'food.dart';

const _counts = '''
i.deleted_at IS NULL AND r.deleted_at IS NULL AND r.kind <> 'older'
    AND (r.kind = 'saved' OR r.origin_id IS NULL)''';

/// How often each food is an ingredient of the user's recipes and
/// unfinished meals, and when that last changed. An older version of a recipe
/// and the copy in which one is changed do not count, or each edit would. It is read from what is stored anyway.
Future<List<FoodUse>> readFoodUses(AppDatabase store) async => [
  for (final row in await store.select('''
SELECT food_source, food_key, COUNT(*) AS times, MAX(i.changed_at) AS last_used
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE $_counts
  GROUP BY food_source, food_key'''))
    (
      code: foodCode(row['food_source']! as String, row['food_key']! as String),
      times: row['times']! as int,
      lastUsed: row['last_used']! as int,
    ),
];

/// How the user has entered amounts: for each food by its [foodCode] the unit
/// it was entered in last, null for grams, and whether most of the foods used
/// lately were weighed.
typedef EntryHabits = ({Map<String, KitchenUnit?> last, bool weighsMostly});

const EntryHabits noHabits = (last: {}, weighsMostly: false);

/// So many foods say what somebody does lately.
const _lately = 5;

/// Read from the same recipes and meals as [readFoodUses].
Future<EntryHabits> readEntryHabits(AppDatabase store) async {
  // SQLite takes the unit from the row with the largest changed_at.
  final rows = await store.select('''
SELECT food_source, food_key, unit, MAX(i.changed_at) AS last_used
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE $_counts
  GROUP BY food_source, food_key ORDER BY last_used DESC''');
  final units = {
    for (final row in rows)
      foodCode(row['food_source']! as String, row['food_key']! as String):
          KitchenUnit.named(row['unit']! as String),
  };
  final lately = units.values.take(_lately);
  final weighed = lately.where((unit) => unit == null).length;
  return (last: units, weighsMostly: weighed * 2 > lately.length);
}
