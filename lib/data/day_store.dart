// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/eaten.dart';
import '../domain/nutrition/nutrients.dart';
import 'app_database.dart';
import 'nutrients.dart';

/// Where something eaten came from. The names are the words in `day_entry.kind`.
enum DayEntryKind { basic, own, product, recipe, pot, number }

/// Something eaten, a row of `day_entry` (docs/DATA_FORMAT.md). It is a copy:
/// whatever happens to the recipe, food or pot, it stays as it is.
typedef DayEntry = ({
  String id,

  /// The user's own time of day when it was logged, such as 18:30.
  String time,
  DayEntryKind kind,
  String name,

  /// As entered, in [unit]; for something from a pot that is
  /// `PotStore.portionUnit`.
  num? amount,
  String unit,

  /// What was eaten, not the whole that it is a part of.
  Nutrients nutrients,
});

/// What was eaten on one calendar day.
final class Day {
  Day(this.entries, {required this.hasOthers});

  /// In the order of their times.
  final List<DayEntry> entries;

  /// Whether something was eaten on any other day.
  final bool hasOthers;

  /// Unknown for a day without entries, and at least what is known if a value
  /// is missing in one of them. Never a silent 0.
  late final Nutrients total = Nutrients.sum(entries.map((it) => it.nutrients));
}

/// Reads what was eaten. `PotStore` writes what comes out of a pot.
final class DayStore {
  const DayStore(this._store);

  final AppDatabase _store;

  /// The [day] as `storedDay` writes it. It is compared as it was written, so an
  /// entry stays on its day wherever the phone is now. Throws if anything of it
  /// can't be read: a day without one of its meals would look like a true one.
  Future<Day> read(String day) async {
    final rows = await _store.select(
      '''
SELECT id, time, kind, name, amount, unit, grams, nutrients,
    whole_portions, whole_grams
  FROM day_entry WHERE day = ? AND deleted_at IS NULL
  ORDER BY time, changed_at, change_no, id''',
      [day],
    );
    final others = await _store.select(
      '''
SELECT EXISTS (
  SELECT 1 FROM day_entry WHERE day <> ? AND deleted_at IS NULL
) AS has_others''',
      [day],
    );
    return Day([
      for (final row in rows) _entryOf(row),
    ], hasOthers: others.single['has_others'] == 1);
  }

  static DayEntry _entryOf(Map<String, Object?> row) {
    final kind = DayEntryKind.values.byName(row['kind']! as String);
    final amount = row['amount'] as num?;
    final whole = decodeAmounts(row['nutrients']! as String);
    return (
      id: row['id']! as String,
      time: row['time']! as String,
      kind: kind,
      name: row['name']! as String,
      amount: amount,
      unit: row['unit']! as String,
      nutrients: kind == DayEntryKind.number
          ? whole
          : eatenOf(
              whole,
              grams: row['grams'] as num?,
              wholeGrams: row['whole_grams'] as num?,
              portions: amount,
              wholePortions: row['whole_portions'] as num?,
            ),
    );
  }
}
