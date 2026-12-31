// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/targets/daily_target.dart';
import '../domain/targets/energy_need.dart';
import '../domain/targets/target_suggestion.dart';
import 'app_database.dart';
import 'tables.dart';

/// Reads and writes the targets, each from a day on, and what the user said
/// about the body: the rows of `target` and `body_data` (docs/DATA_FORMAT.md).
/// Whether somebody is pregnant is in neither. All throw a StoreException.
final class TargetStore {
  const TargetStore(this._store);

  final AppDatabase _store;

  /// The goal from the day on which a target was removed.
  static const _none = 'none';

  /// What counts from each day on, the first day in front, null from a day on
  /// which the target was removed.
  Future<List<(String, DailyTarget?)>> readAll() async => [
    for (final row in await _store.select(
      'SELECT * FROM target WHERE deleted_at IS NULL ORDER BY valid_from',
    ))
      (row['valid_from']! as String, _target(row)),
  ];

  static DailyTarget? _target(Map<String, Object?> row) {
    final goal = _named(TargetGoal.values, row['goal']);
    if (goal == null) return null;
    double? number(String column) => (row[column] as num?)?.toDouble();
    TargetAmount? amount(String from, String to) =>
        switch ((number(from), number(to))) {
          (final from?, final to?) => (from: from, to: to),
          // Only one of the two, as another version might write it.
          (final one?, null) || (null, final one?) => (from: one, to: one),
          _ => null,
        };
    return DailyTarget(
      goal: goal,
      isOwn: row['is_own'] == 1,
      calories: amount('kcal_min', 'kcal_max'),
      protein: amount('protein_min_g', 'protein_max_g'),
      mealCalories: number('meal_kcal'),
      mealProtein: number('meal_protein_g'),
    );
  }

  /// Nothing in it if nobody said anything.
  Future<BodyData> readBody() async {
    final row = (await _store.select(
      'SELECT * FROM body_data WHERE deleted_at IS NULL '
      'ORDER BY changed_at DESC, change_no DESC LIMIT 1',
    )).firstOrNull;
    if (row == null) return const BodyData();
    double? number(String column) => (row[column] as num?)?.toDouble();
    return BodyData(
      age: row['age'] as int?,
      formula: _named(EnergyFormula.values, row['sex']),
      heightCm: number('height_cm'),
      weightKg: number('weight_kg'),
      wantedKg: number('wanted_weight_kg'),
      slimKg: number('slim_weight_kg'),
      activity: _named(DailyActivity.values, row['activity']),
      training: _named(Training.values, row['training']),
    );
  }

  /// The store takes any word, so one that this version does not know is none.
  static T? _named<T extends Enum>(List<T> all, Object? name) =>
      all.where((it) => it.name == name).firstOrNull;

  /// [target] counts from the day [from] on, or none if it is null. Earlier days
  /// keep theirs. With [body], that is stored in the same step.
  ///
  /// A target for a day to come was set while the phone's clock was ahead. It
  /// must not take the place of this newer one one day, so it becomes the same.
  Future<void> set(
    DailyTarget? target, {
    required String from,
    BodyData? body,
  }) => _store.write((change) async {
    final values = {
      'goal': target?.goal.name ?? _none,
      'is_own': (target?.isOwn ?? false) ? 1 : 0,
      'kcal_min': target?.calories?.from,
      'kcal_max': target?.calories?.to,
      'protein_min_g': target?.protein?.from,
      'protein_max_g': target?.protein?.to,
      'meal_kcal': target?.mealCalories,
      'meal_protein_g': target?.mealProtein,
    };
    final there = [
      for (final row in await change.select(
        'SELECT id, valid_from FROM target '
        'WHERE valid_from >= ? AND deleted_at IS NULL',
        [from],
      ))
        (id: row['id']! as String, day: row['valid_from']! as String),
    ];
    for (final it in there) {
      await change.update(SyncedTable.target, it.id, values);
    }
    if (!there.any((it) => it.day == from)) {
      await change.insert(SyncedTable.target, {'valid_from': from, ...values});
    }
    if (body != null) await _setBody(change, body);
  });

  /// One row is enough: what was said before is written over, not kept.
  Future<void> _setBody(Change change, BodyData body) async {
    final values = {
      'age': body.age,
      'sex': body.formula?.name,
      'height_cm': body.heightCm,
      'weight_kg': body.weightKg,
      'wanted_weight_kg': body.wantedKg,
      'slim_weight_kg': body.slimKg,
      'activity': body.activity?.name,
      'training': body.training?.name,
    };
    final rows = await change.select(
      'SELECT id FROM body_data WHERE deleted_at IS NULL',
    );
    for (final row in rows) {
      await change.update(SyncedTable.bodyData, row['id']! as String, values);
    }
    if (rows.isEmpty && !body.isEmpty) {
      await change.insert(SyncedTable.bodyData, values);
    }
  }

  /// Nothing of what the user said about the body is left in the store then.
  Future<void> forgetBody() =>
      _store.write((change) => _setBody(change, const BodyData()));
}
