// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

/// Changes the tables from one version to the next. It runs in a transaction
/// that openDatabaseFile() starts, and leaves `user_version` alone.
typedef Migration = Future<void> Function(Transaction db);

/// `migrations[n]` leads from version n to version n + 1; 0 is an empty file.
///
/// The oldest phones we support bring SQLite 3.9, so no newer SQL: no upsert,
/// STRICT, RETURNING, RENAME COLUMN, DROP COLUMN or JSON functions. A
/// migration that people already have is never edited.
const List<Migration> migrations = [_version1];

/// The columns of [syncColumns].
const _sync = '''
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no > 0),
  changed_at INTEGER NOT NULL,
  deleted_at INTEGER''';

/// The type of a number column whose value, if there is one, meets [rule].
/// SQLite would take a text in it without the check.
String _number(String column, String rule, {bool optional = false}) =>
    '$column REAL ${optional ? '' : 'NOT NULL '}CHECK ($column IS NULL '
    "OR (typeof($column) = 'real' AND $column $rule))";

const _day = "GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]'";
const _time = "GLOB '[0-9][0-9]:[0-9][0-9]'";

Future<void> _version1(Transaction db) async {
  for (final statement in [
    // On this phone only.
    '''
CREATE TABLE own_device (
  device_id TEXT NOT NULL PRIMARY KEY CHECK (length(device_id) = 32),
  last_change_no INTEGER NOT NULL CHECK (last_change_no >= 0)
)''',
    '''
CREATE TABLE setting (
  name TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL,
  set_at INTEGER NOT NULL
)''',
    '''
CREATE TABLE sync_state (
  device_id TEXT NOT NULL CHECK (length(device_id) = 32),
  area TEXT NOT NULL,
  change_no INTEGER NOT NULL CHECK (change_no >= 0),
  last_success_at INTEGER,
  last_error TEXT,
  PRIMARY KEY (device_id, area)
)''',

    // Can be synced.
    '''
CREATE TABLE device (
$_sync,
  name TEXT
)''',
    '''
CREATE TABLE food (
$_sync,
  name TEXT NOT NULL,
  barcode TEXT,
  copied_from_source TEXT,
  copied_from_key TEXT,
  nutrients TEXT NOT NULL
)''',
    '''
CREATE TABLE product (
$_sync,
  barcode TEXT NOT NULL,
  name TEXT NOT NULL,
  source TEXT NOT NULL,
  fetched_at INTEGER NOT NULL,
  nutrients TEXT NOT NULL
)''',
    'CREATE INDEX product_barcode ON product (barcode)',
    '''
CREATE TABLE unit_weight (
$_sync,
  food_source TEXT NOT NULL,
  food_key TEXT NOT NULL,
  unit TEXT NOT NULL,
  ${_number('grams', '> 0')}
)''',
    'CREATE INDEX unit_weight_food ON unit_weight (food_source, food_key)',
    '''
CREATE TABLE recipe (
$_sync,
  kind TEXT NOT NULL,
  origin_id TEXT,
  name TEXT,
  ${_number('portions', '> 0')},
  ${_number('finished_weight_g', '> 0', optional: true)},
  is_shared INTEGER NOT NULL DEFAULT 0 CHECK (is_shared IN (0, 1))
)''',
    '''
CREATE TABLE recipe_ingredient (
$_sync,
  recipe_id TEXT NOT NULL REFERENCES recipe (id) ON DELETE CASCADE
    DEFERRABLE INITIALLY DEFERRED,
  position INTEGER NOT NULL,
  food_source TEXT NOT NULL,
  food_key TEXT NOT NULL,
  food_name TEXT NOT NULL,
  nutrients TEXT NOT NULL,
  ${_number('amount', '>= 0', optional: true)},
  unit TEXT NOT NULL,
  ${_number('grams', '>= 0')}
)''',
    'CREATE INDEX recipe_ingredient_recipe ON recipe_ingredient (recipe_id)',
    '''
CREATE INDEX recipe_ingredient_food
  ON recipe_ingredient (food_source, food_key)''',
    '''
CREATE TABLE pot (
$_sync,
  recipe_id TEXT,
  name TEXT NOT NULL,
  cooked_on TEXT NOT NULL CHECK (cooked_on $_day),
  ${_number('portions', '> 0')},
  ${_number('finished_weight_g', '> 0', optional: true)},
  ingredients TEXT NOT NULL
)''',
    '''
CREATE TABLE pot_change (
$_sync,
  pot_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  ${_number('portions', '<> 0')},
  day TEXT NOT NULL CHECK (day $_day),
  time TEXT NOT NULL CHECK (time $_time)
)''',
    'CREATE INDEX pot_change_pot ON pot_change (pot_id)',
    '''
CREATE TABLE day_entry (
$_sync,
  day TEXT NOT NULL CHECK (day $_day),
  time TEXT NOT NULL CHECK (time $_time),
  kind TEXT NOT NULL,
  source_key TEXT,
  pot_change_id TEXT,
  name TEXT NOT NULL,
  ${_number('amount', '>= 0', optional: true)},
  unit TEXT NOT NULL,
  ${_number('grams', '>= 0', optional: true)},
  nutrients TEXT NOT NULL,
  ${_number('whole_portions', '> 0', optional: true)},
  ${_number('whole_grams', '> 0', optional: true)}
)''',
    'CREATE INDEX day_entry_day ON day_entry (day)',
    '''
CREATE TABLE target (
$_sync,
  valid_from TEXT NOT NULL CHECK (valid_from $_day),
  goal TEXT NOT NULL,
  is_own INTEGER NOT NULL CHECK (is_own IN (0, 1)),
  ${_number('kcal_min', '>= 0', optional: true)},
  ${_number('kcal_max', '>= 0', optional: true)},
  ${_number('protein_min_g', '>= 0', optional: true)},
  ${_number('protein_max_g', '>= 0', optional: true)},
  ${_number('meal_kcal', '>= 0', optional: true)},
  ${_number('meal_protein_g', '>= 0', optional: true)}
)''',
    '''
CREATE TABLE body_data (
$_sync,
  age INTEGER,
  sex TEXT,
  ${_number('height_cm', '> 0', optional: true)},
  ${_number('weight_kg', '> 0', optional: true)},
  ${_number('wanted_weight_kg', '> 0', optional: true)},
  ${_number('slim_weight_kg', '> 0', optional: true)},
  activity TEXT,
  training TEXT
)''',
    // What is left of a row after its 28 days in the bin.
    '''
CREATE TABLE erased (
$_sync,
  table_name TEXT NOT NULL,
  CHECK (deleted_at IS NOT NULL)
)''',
  ]) {
    await db.execute(statement);
  }
}
