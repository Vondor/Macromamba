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
/// it was entered in [last], null for grams, and what somebody put in by hand
/// [lately], the last one first.
typedef EntryHabits = ({
  Map<String, KitchenUnit?> last,
  List<({String code, KitchenUnit? unit})> lately,
});

const EntryHabits noHabits = (last: {}, lately: []);

/// No version of the app before this moment had anything but grams, so what was
/// entered earlier says nothing about what somebody likes.
final _firstUnits = DateTime.utc(2026, 12, 30, 22).millisecondsSinceEpoch;

/// Read from the same recipes and meals as [readFoodUses].
Future<EntryHabits> readEntryHabits(AppDatabase store) async {
  String codeOf(Map<String, Object?> row) =>
      foodCode(row['food_source']! as String, row['food_key']! as String);
  // By hand, a food comes alone. A copy of a recipe, or one from a file, brings
  // several in one change, whose amounts can be from long ago.
  const byHand = '''
(SELECT changed_by AS device, change_no AS number FROM recipe_ingredient
      GROUP BY changed_by, change_no HAVING COUNT(*) = 1)
    ON device = i.changed_by AND number = i.change_no''';
  // In both, SQLite takes the unit from the row with the largest changed_at.
  final last = await store.select(
    '''
SELECT food_source, food_key, unit, MAX(i.changed_at) AS last_used
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  LEFT JOIN $byHand
  WHERE $_counts
    AND (i.unit <> 'g' OR (device IS NOT NULL AND i.changed_at >= ?))
  GROUP BY food_source, food_key''',
    [_firstUnits],
  );
  final lately = await store.select(
    '''
SELECT food_source, food_key, unit, MAX(i.changed_at) AS last_used
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  JOIN $byHand
  WHERE $_counts AND i.changed_at >= ?
  GROUP BY food_source, food_key ORDER BY last_used DESC LIMIT 100''',
    [_firstUnits],
  );
  return (
    last: {
      for (final row in last)
        codeOf(row): KitchenUnit.named(row['unit']! as String),
    },
    lately: [
      for (final row in lately)
        (code: codeOf(row), unit: KitchenUnit.named(row['unit']! as String)),
    ],
  );
}
