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
const List<Migration> migrations = [_version1, _version2, _version3, _version4];

/// The columns of [syncColumns]; [id] is the rule for the id.
String _syncWith(String id) =>
    '''
  id TEXT NOT NULL PRIMARY KEY CHECK ($id),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  ${_integer('change_no', rule: '> 0')},
  ${_integer('changed_at')},
  ${_integer('deleted_at', optional: true)}''';

final _sync = _syncWith('length(id) = 32');

// Old versions of SQLite, 3.9 among them, check a value before they turn it into
// the column's type, new ones after that. So the rules ask for the type itself, and
// stored_values.dart hands over the right one.

/// A decimal number that, if there is one, meets [rule].
String _number(String column, String rule, {bool optional = false}) =>
    '$column REAL ${optional ? '' : 'NOT NULL '}CHECK ($column IS NULL '
    "OR (typeof($column) = 'real' AND $column $rule))";

/// A whole number that, if there is one, meets [rule].
String _integer(String column, {String rule = '', bool optional = false}) =>
    '$column INTEGER ${optional ? '' : 'NOT NULL '}CHECK ($column IS NULL '
    "OR (typeof($column) = 'integer'${rule == '' ? '' : ' AND $column $rule'}))";

/// One of [words].
String _word(String column, List<String> words) =>
    "$column TEXT NOT NULL CHECK ($column IN ('${words.join("', '")}'))";

/// A day that exists: date() turns February 30 into another day and nonsense
/// into nothing. The SQLite of a phone may give February 30 back as it is
/// unless there is something to add, hence the 0 days.
String _day(String column) =>
    '$column TEXT NOT NULL '
    "CHECK ($column GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' "
    "AND $column IS date($column, '+0 days'))";

/// Digits only, and never 12 of them: stored_values.dart puts a 0 before those.
const _barcode =
    "CHECK (barcode NOT GLOB '*[^0-9]*' AND length(barcode) NOT IN (0, 12))";

const _time =
    "time TEXT NOT NULL CHECK (time GLOB '[0-2][0-9]:[0-5][0-9]' "
    "AND time < '24:00')";

const _foodSources = ['basic', 'own', 'product'];

Future<void> _version1(Transaction db) async {
  for (final statement in [
    // On this phone only.
    '''
CREATE TABLE own_device (
  device_id TEXT NOT NULL PRIMARY KEY CHECK (length(device_id) = 32),
  ${_integer('last_change_no', rule: '>= 0')},
  ${_integer('is_retired', rule: 'IN (0, 1)')}
)''',
    '''
CREATE TABLE setting (
  name TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL,
  ${_integer('set_at')}
)''',
    // One row, written by clock.dart.
    '''
CREATE TABLE clock (
  ${_integer('seen_at')},
  ${_integer('doubted_at', optional: true)}
)''',
    '''
CREATE TABLE sync_state (
  device_id TEXT NOT NULL CHECK (length(device_id) = 32),
  area TEXT NOT NULL,
  ${_integer('change_no', rule: '>= 0')},
  ${_integer('last_success_at', optional: true)},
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
  barcode TEXT $_barcode,
  copied_from_source TEXT,
  copied_from_key TEXT,
  nutrients TEXT NOT NULL
)''',
    '''
CREATE TABLE product (
${_syncWith("id = 'product:' || barcode")},
  barcode TEXT NOT NULL $_barcode,
  name TEXT NOT NULL,
  source TEXT NOT NULL,
  ${_integer('fetched_at')},
  nutrients TEXT NOT NULL
)''',
    '''
CREATE TABLE unit_weight (
${_syncWith("id = 'unit_weight:' || unit || ':' || food_source || ':' || food_key")},
  ${_word('food_source', _foodSources)},
  food_key TEXT NOT NULL,
  unit TEXT NOT NULL CHECK (instr(unit, ':') = 0),
  ${_number('grams', '> 0')}
)''',
    'CREATE INDEX unit_weight_food ON unit_weight (food_source, food_key)',
    '''
CREATE TABLE recipe (
$_sync,
  ${_word('kind', ['saved', 'draft', 'older'])},
  origin_id TEXT,
  name TEXT,
  ${_number('portions', '> 0')},
  ${_integer('meals_per_day', rule: '> 0', optional: true)},
  ${_number('finished_weight_g', '> 0', optional: true)},
  is_shared INTEGER NOT NULL DEFAULT 0 CHECK (is_shared IN (0, 1)),
  edited_by TEXT NOT NULL CHECK (length(edited_by) = 32),
  ${_integer('edited_no', rule: '> 0')},
  ${_integer('edited_at')}
)''',
    '''
CREATE TABLE recipe_ingredient (
$_sync,
  recipe_id TEXT NOT NULL REFERENCES recipe (id) ON DELETE CASCADE
    DEFERRABLE INITIALLY DEFERRED,
  ${_integer('position', rule: '>= 0')},
  ${_word('food_source', _foodSources)},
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
  ${_day('cooked_on')},
  ${_number('portions', '> 0')},
  ${_integer('meals_per_day', rule: '> 0', optional: true)},
  ${_number('finished_weight_g', '> 0', optional: true)},
  ingredients TEXT NOT NULL
)''',
    '''
CREATE TABLE pot_change (
$_sync,
  pot_id TEXT NOT NULL,
  ${_word('kind', ['eaten', 'given', 'thrown', 'corrected'])},
  ${_number('portions', 'IS NOT NULL')},
  ${_day('day')},
  $_time,
  ${_number('counted', '>= 0', optional: true)},
  ${_integer('counted_at', optional: true)},
  CHECK (kind = 'corrected' OR portions > 0),
  CHECK ((kind = 'corrected') = (counted IS NOT NULL)),
  CHECK ((kind = 'corrected') = (counted_at IS NOT NULL))
)''',
    'CREATE INDEX pot_change_pot ON pot_change (pot_id)',
    '''
CREATE TABLE day_entry (
$_sync,
  ${_day('day')},
  $_time,
  ${_word('kind', ['basic', 'own', 'product', 'recipe', 'pot', 'number'])},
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
${_syncWith("id = 'target:' || valid_from")},
  ${_day('valid_from')},
  ${_word('goal', ['weight', 'muscle', 'lean', 'none'])},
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
  ${_integer('age', rule: 'BETWEEN 0 AND 150', optional: true)},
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
${_syncWith("length(id) > 0")},
  table_name TEXT NOT NULL,
  CHECK (deleted_at IS NOT NULL)
)''',
  ]) {
    await db.execute(statement);
  }
}

/// Folders for recipes. A phone's SQLite may or may not test the rows that are
/// there against the rules of a new column; empty ones pass both ways.
Future<void> _version2(Transaction db) async {
  for (final statement in [
    '''
CREATE TABLE folder (
$_sync,
  name TEXT NOT NULL
)''',
    'ALTER TABLE recipe ADD COLUMN '
        'folder_id TEXT CHECK (folder_id IS NULL OR length(folder_id) = 32)',
    'ALTER TABLE recipe ADD COLUMN '
        '${_integer('folder_set_at', optional: true)}',
  ]) {
    await db.execute(statement);
  }
}

/// Whether the values of a food are for 100 g or for 100 ml. Empty: nobody has
/// said it, as for all packages that were stored before. An own food without a
/// package was typed in under the words "per 100 g". One that was copied from
/// a package, or from a food that is gone, can have the values of a drink.
Future<void> _version3(Transaction db) async {
  for (final table in ['food', 'product']) {
    await db.execute(
      'ALTER TABLE $table ADD COLUMN values_per TEXT '
      "CHECK (values_per IS NULL OR values_per IN ('g', 'ml'))",
    );
  }
  await db.execute('''
UPDATE food SET values_per = 'g' WHERE id NOT IN (
  WITH RECURSIVE package (id) AS (
    SELECT id FROM food
      WHERE barcode IS NOT NULL OR copied_from_source = 'product'
        OR copied_from_source = 'own'
          AND copied_from_key NOT IN (SELECT id FROM food)
    UNION
    SELECT f.id FROM food f JOIN package p
      ON f.copied_from_source = 'own' AND f.copied_from_key = p.id
  ) SELECT id FROM package
)''');
}

/// The user's own words about a recipe. Empty has one form only.
Future<void> _version4(Transaction db) => db.execute(
  'ALTER TABLE recipe ADD COLUMN '
  'note TEXT CHECK (note IS NULL OR length(note) > 0)',
);
