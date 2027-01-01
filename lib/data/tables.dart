// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/sync/content.dart' show SyncKind;

/// The columns that every row that can be synced has (docs/DATA_FORMAT.md).
/// Only [Change] in app_database.dart writes them.
const syncColumns = [
  'id',
  'changed_by',
  'change_no',
  'changed_at',
  'deleted_at',
];

/// The columns of a recipe that say who last edited it. A copy of new values
/// from a food is a change of the recipe, but not an edit.
const editColumns = ['edited_by', 'edited_no', 'edited_at'];

/// The columns that hold numbers with decimals, in whatever table.
const decimalColumns = {
  'grams',
  'portions',
  'finished_weight_g',
  'amount',
  'counted',
  'whole_portions',
  'whole_grams',
  'kcal_min',
  'kcal_max',
  'protein_min_g',
  'protein_max_g',
  'meal_kcal',
  'meal_protein_g',
  'height_cm',
  'weight_kg',
  'wanted_weight_kg',
  'slim_weight_kg',
};

/// The columns that hold whole numbers, in whatever table, without
/// [syncColumns] and [editColumns]. All others hold text.
const wholeNumberColumns = {
  'fetched_at',
  'is_shared',
  'meals_per_day',
  'position',
  'counted_at',
  'is_own',
  'age',
  'folder_set_at',
  'begun_no',
};

/// The tables whose rows the app writes and that can be synced. What the
/// columns mean is in docs/DATA_FORMAT.md, their SQL in migrations.dart.
enum SyncedTable {
  device,
  food,
  product.natural(null, ['barcode']),
  unitWeight.natural('unit_weight', ['unit', 'food_source', 'food_key']),
  folder,
  recipe,
  recipeIngredient.part(
    'recipe_ingredient',
    partOf: recipe,
    parentColumn: 'recipe_id',
  ),
  pot,
  potChange('pot_change'),
  dayEntry('day_entry'),
  target.natural(null, ['valid_from']),
  bodyData('body_data');

  const SyncedTable([this._sqlName])
    : partOf = null,
      parentColumn = null,
      keyColumns = const [];

  const SyncedTable.part(this._sqlName, {this.partOf, this.parentColumn})
    : keyColumns = const [];

  const SyncedTable.natural(this._sqlName, this.keyColumns)
    : partOf = null,
      parentColumn = null;

  final String? _sqlName;

  /// A row of this table is a part of a row there. A change of the part is a
  /// change of the whole, which devices take over whole or not at all.
  final SyncedTable? partOf;
  final String? parentColumn;

  /// The columns that name the one thing a row is about. Its id is made of
  /// them, so that two devices never hold two rows for the same thing. Empty
  /// if the id is random.
  final List<String> keyColumns;

  /// The id made of [keyColumns], with [values] as storedValues() returns
  /// them; the tables check the same rule.
  String naturalId(Map<String, Object?> values) =>
      [sqlName, for (final column in keyColumns) values[column]].join(':');

  String get sqlName => _sqlName ?? name;

  /// What the rules for several devices call it, or null for a part of something
  /// else.
  SyncKind? get kind => partOf == null ? SyncKind.values.byName(name) : null;

  static SyncedTable of(SyncKind kind) => values.byName(kind.name);
}

/// What stays on this phone. A step that needs another setting adds it here
/// and to docs/DATA_FORMAT.md. Never: pregnancy, passwords, sign-in keys,
/// other people's addresses.
enum SettingKey {
  view,
  units,
  language,
  look,
  chart,
  daily,
  start,

  /// Not chosen by the user: written and read by clock.dart.
  breaks,

  /// Nor this: what cloud_sync.dart has to remember.
  cloud,
}
