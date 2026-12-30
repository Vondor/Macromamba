// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/often_used.dart';
import 'app_database.dart';
import 'food.dart';

/// How often each food is an ingredient of the user's recipes and
/// unfinished meals, and when that last changed. An older version of a recipe
/// and the copy in which one is changed do not count, or each edit would. It is read from what is stored anyway.
Future<List<FoodUse>> readFoodUses(AppDatabase store) async => [
  for (final row in await store.select('''
SELECT food_source, food_key, COUNT(*) AS times, MAX(i.changed_at) AS last_used
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE i.deleted_at IS NULL AND r.deleted_at IS NULL AND r.kind <> 'older'
    AND (r.kind = 'saved' OR r.origin_id IS NULL)
  GROUP BY food_source, food_key'''))
    (
      code: foodCode(row['food_source']! as String, row['food_key']! as String),
      times: row['times']! as int,
      lastUsed: row['last_used']! as int,
    ),
];
