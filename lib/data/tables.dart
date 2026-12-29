// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The columns that every row that can be synced has (docs/DATA_FORMAT.md).
/// Only [Change] in app_database.dart writes them.
const syncColumns = [
  'id',
  'changed_by',
  'change_no',
  'changed_at',
  'deleted_at',
];

/// The tables whose rows the app writes and that can be synced. What the
/// columns mean is in docs/DATA_FORMAT.md, their SQL in migrations.dart.
enum SyncedTable {
  device,
  food,
  product,
  unitWeight('unit_weight'),
  recipe,
  recipeIngredient.part(
    'recipe_ingredient',
    partOf: recipe,
    parentColumn: 'recipe_id',
  ),
  pot,
  potChange('pot_change'),
  dayEntry('day_entry'),
  target,
  bodyData('body_data');

  const SyncedTable([this._sqlName]) : partOf = null, parentColumn = null;

  const SyncedTable.part(this._sqlName, {this.partOf, this.parentColumn});

  final String? _sqlName;

  /// A row of this table is a part of a row there. A change of the part is a
  /// change of the whole, which devices take over whole or not at all.
  final SyncedTable? partOf;
  final String? parentColumn;

  String get sqlName => _sqlName ?? name;
}

/// What stays on this phone. A step that needs another setting adds it here
/// and to docs/DATA_FORMAT.md. Never: pregnancy, passwords, sign-in keys,
/// other people's addresses.
enum SettingKey { view, language, look }
