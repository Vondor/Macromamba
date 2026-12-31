// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/recipe_note.dart';
import 'app_database.dart';
import 'clock.dart';
import 'open_meal.dart';
import 'tables.dart';

enum BinKind {
  recipe,

  /// An unfinished meal that was put away because another one was begun.
  meal,

  /// A food of the user's own.
  food,

  /// A cooked pot.
  pot,

  /// A folder of recipes, which are not in the bin with it.
  folder,
}

/// Something in the bin that can be brought back. An unfinished meal has no
/// [name]: it gets that of its first food, whose source and key are [firstFood],
/// and [others] is how many other foods are in it. Without foods it gets its note
/// in one line. Only a recipe has [portions]:
/// one that was replaced has the name of the one that took its place.
typedef BinThing = ({
  BinKind kind,
  String id,
  String name,
  (String source, String key)? firstFood,
  int others,
  int? portions,
  int daysLeft,
});

/// Reads what lies in the bin, and empties it. Bringing something back is up to
/// the store that it belongs to. All throw a StoreException.
final class BinStore {
  const BinStore(this._store, {this.now = DateTime.now});

  final AppDatabase _store;
  final DateTime Function() now;

  /// What went there last comes first. Left out is what nobody could miss and
  /// what goes with the rest: an unfinished meal without foods and note, and the
  /// copy in which a recipe was changed.
  Future<List<BinThing>> readAll() async {
    final rows = await _store.select('''
SELECT 'recipe' AS kind, id, name, portions, deleted_at, change_no,
    NULL AS note FROM recipe
  WHERE kind = 'saved' AND deleted_at IS NOT NULL
UNION ALL
SELECT 'meal', id, NULL, NULL, deleted_at, change_no, note FROM recipe r
  WHERE kind = 'draft' AND origin_id IS NULL AND deleted_at IS NOT NULL
    AND (note IS NOT NULL OR EXISTS (SELECT 1 FROM recipe_ingredient i
      WHERE i.recipe_id = r.id AND i.deleted_at IS NULL))
UNION ALL
SELECT 'food', id, name, NULL, deleted_at, change_no, NULL FROM food
  WHERE deleted_at IS NOT NULL
UNION ALL
SELECT 'pot', id, name, NULL, deleted_at, change_no, NULL FROM pot
  WHERE deleted_at IS NOT NULL
UNION ALL
SELECT 'folder', id, name, NULL, deleted_at, change_no, NULL FROM folder
  WHERE deleted_at IS NOT NULL
ORDER BY deleted_at DESC, change_no DESC, id''');
    final foods = <Object?, List<(String, String, String)>>{};
    for (final row in await _store.select('''
SELECT i.recipe_id, i.food_source, i.food_key, i.food_name
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE r.kind = 'draft' AND r.origin_id IS NULL AND r.deleted_at IS NOT NULL
    AND i.deleted_at IS NULL
  ORDER BY i.position, i.id''')) {
      (foods[row['recipe_id']] ??= []).add((
        row['food_source']! as String,
        row['food_key']! as String,
        row['food_name']! as String,
      ));
    }
    final at = now();
    final breaks = decodeBreaks(await _store.readSetting(SettingKey.breaks));
    return [
      for (final row in rows)
        if (foods[row['id']] case final its)
          (
            kind: BinKind.values.byName(row['kind']! as String),
            id: row['id']! as String,
            name:
                row['name'] as String? ??
                its?.first.$3 ??
                startOfNote(row['note'] as String? ?? ''),
            firstFood: its == null ? null : (its.first.$1, its.first.$2),
            // The same food twice is one.
            others: its == null
                ? 0
                : {for (final it in its) (it.$1, it.$2)}.length - 1,
            portions: switch (row['portions']) {
              final num portions => shownPortions(portions),
              _ => null,
            },
            daysLeft: daysLeft(row['deleted_at']! as int, at, breaks),
          ),
    ];
  }

  Future<void> empty() => _store.write((change) => change.emptyBin());
}
