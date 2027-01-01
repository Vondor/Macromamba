-- SPDX-FileCopyrightText: 2026 Macromamba contributors
-- SPDX-License-Identifier: GPL-3.0-or-later
--
-- The tables of version 5, as SQLite keeps them. Checked by schema_test.dart and
-- never changed: a change of the data format is a new version with a new file.
CREATE INDEX day_entry_day ON day_entry (day);

CREATE INDEX day_entry_pot_change ON day_entry (pot_change_id);

CREATE INDEX pot_change_pot ON pot_change (pot_id);

CREATE INDEX recipe_ingredient_food
  ON recipe_ingredient (food_source, food_key);

CREATE INDEX recipe_ingredient_recipe ON recipe_ingredient (recipe_id);

CREATE INDEX unit_weight_food ON unit_weight (food_source, food_key);

CREATE TABLE body_data (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  age INTEGER CHECK (age IS NULL OR (typeof(age) = 'integer' AND age BETWEEN 0 AND 150)),
  sex TEXT,
  height_cm REAL CHECK (height_cm IS NULL OR (typeof(height_cm) = 'real' AND height_cm > 0)),
  weight_kg REAL CHECK (weight_kg IS NULL OR (typeof(weight_kg) = 'real' AND weight_kg > 0)),
  wanted_weight_kg REAL CHECK (wanted_weight_kg IS NULL OR (typeof(wanted_weight_kg) = 'real' AND wanted_weight_kg > 0)),
  slim_weight_kg REAL CHECK (slim_weight_kg IS NULL OR (typeof(slim_weight_kg) = 'real' AND slim_weight_kg > 0)),
  activity TEXT,
  training TEXT
);

CREATE TABLE clock (
  seen_at INTEGER NOT NULL CHECK (seen_at IS NULL OR (typeof(seen_at) = 'integer')),
  doubted_at INTEGER CHECK (doubted_at IS NULL OR (typeof(doubted_at) = 'integer'))
);

CREATE TABLE day_entry (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  day TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND day IS date(day, '+0 days')),
  time TEXT NOT NULL CHECK (time GLOB '[0-2][0-9]:[0-5][0-9]' AND time < '24:00'),
  kind TEXT NOT NULL CHECK (kind IN ('basic', 'own', 'product', 'recipe', 'pot', 'number')),
  source_key TEXT,
  pot_change_id TEXT,
  name TEXT NOT NULL,
  amount REAL CHECK (amount IS NULL OR (typeof(amount) = 'real' AND amount >= 0)),
  unit TEXT NOT NULL,
  grams REAL CHECK (grams IS NULL OR (typeof(grams) = 'real' AND grams >= 0)),
  nutrients TEXT NOT NULL,
  whole_portions REAL CHECK (whole_portions IS NULL OR (typeof(whole_portions) = 'real' AND whole_portions > 0)),
  whole_grams REAL CHECK (whole_grams IS NULL OR (typeof(whole_grams) = 'real' AND whole_grams > 0))
);

CREATE TABLE device (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  name TEXT
);

CREATE TABLE erased (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) > 0),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  table_name TEXT NOT NULL,
  CHECK (deleted_at IS NOT NULL)
);

CREATE TABLE folder (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  name TEXT NOT NULL
);

CREATE TABLE food (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  name TEXT NOT NULL,
  barcode TEXT CHECK (barcode NOT GLOB '*[^0-9]*' AND length(barcode) NOT IN (0, 12)),
  copied_from_source TEXT,
  copied_from_key TEXT,
  nutrients TEXT NOT NULL
, values_per TEXT CHECK (values_per IS NULL OR values_per IN ('g', 'ml')));

CREATE TABLE own_device (
  device_id TEXT NOT NULL PRIMARY KEY CHECK (length(device_id) = 32),
  last_change_no INTEGER NOT NULL CHECK (last_change_no IS NULL OR (typeof(last_change_no) = 'integer' AND last_change_no >= 0)),
  is_retired INTEGER NOT NULL CHECK (is_retired IS NULL OR (typeof(is_retired) = 'integer' AND is_retired IN (0, 1)))
);

CREATE TABLE pot (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  recipe_id TEXT,
  name TEXT NOT NULL,
  cooked_on TEXT NOT NULL CHECK (cooked_on GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND cooked_on IS date(cooked_on, '+0 days')),
  portions REAL NOT NULL CHECK (portions IS NULL OR (typeof(portions) = 'real' AND portions > 0)),
  meals_per_day INTEGER CHECK (meals_per_day IS NULL OR (typeof(meals_per_day) = 'integer' AND meals_per_day > 0)),
  finished_weight_g REAL CHECK (finished_weight_g IS NULL OR (typeof(finished_weight_g) = 'real' AND finished_weight_g > 0)),
  ingredients TEXT NOT NULL
);

CREATE TABLE pot_change (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  pot_id TEXT NOT NULL,
  kind TEXT NOT NULL CHECK (kind IN ('eaten', 'given', 'thrown', 'corrected')),
  portions REAL NOT NULL CHECK (portions IS NULL OR (typeof(portions) = 'real' AND portions IS NOT NULL)),
  day TEXT NOT NULL CHECK (day GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND day IS date(day, '+0 days')),
  time TEXT NOT NULL CHECK (time GLOB '[0-2][0-9]:[0-5][0-9]' AND time < '24:00'),
  counted REAL CHECK (counted IS NULL OR (typeof(counted) = 'real' AND counted >= 0)),
  counted_at INTEGER CHECK (counted_at IS NULL OR (typeof(counted_at) = 'integer')), entry_id TEXT CHECK (entry_id IS NULL OR length(entry_id) = 32),
  CHECK (kind = 'corrected' OR portions > 0),
  CHECK ((kind = 'corrected') = (counted IS NOT NULL)),
  CHECK ((kind = 'corrected') = (counted_at IS NOT NULL))
);

CREATE TABLE product (
  id TEXT NOT NULL PRIMARY KEY CHECK (id = 'product:' || barcode),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  barcode TEXT NOT NULL CHECK (barcode NOT GLOB '*[^0-9]*' AND length(barcode) NOT IN (0, 12)),
  name TEXT NOT NULL,
  source TEXT NOT NULL,
  fetched_at INTEGER NOT NULL CHECK (fetched_at IS NULL OR (typeof(fetched_at) = 'integer')),
  nutrients TEXT NOT NULL
, values_per TEXT CHECK (values_per IS NULL OR values_per IN ('g', 'ml')));

CREATE TABLE recipe (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  kind TEXT NOT NULL CHECK (kind IN ('saved', 'draft', 'older')),
  origin_id TEXT,
  name TEXT,
  portions REAL NOT NULL CHECK (portions IS NULL OR (typeof(portions) = 'real' AND portions > 0)),
  meals_per_day INTEGER CHECK (meals_per_day IS NULL OR (typeof(meals_per_day) = 'integer' AND meals_per_day > 0)),
  finished_weight_g REAL CHECK (finished_weight_g IS NULL OR (typeof(finished_weight_g) = 'real' AND finished_weight_g > 0)),
  is_shared INTEGER NOT NULL DEFAULT 0 CHECK (is_shared IN (0, 1)),
  edited_by TEXT NOT NULL CHECK (length(edited_by) = 32),
  edited_no INTEGER NOT NULL CHECK (edited_no IS NULL OR (typeof(edited_no) = 'integer' AND edited_no > 0)),
  edited_at INTEGER NOT NULL CHECK (edited_at IS NULL OR (typeof(edited_at) = 'integer'))
, folder_id TEXT CHECK (folder_id IS NULL OR length(folder_id) = 32), folder_set_at INTEGER CHECK (folder_set_at IS NULL OR (typeof(folder_set_at) = 'integer')), note TEXT CHECK (note IS NULL OR length(note) > 0), begun_by TEXT CHECK (begun_by IS NULL OR length(begun_by) = 32), begun_no INTEGER CHECK (begun_no IS NULL OR (typeof(begun_no) = 'integer' AND begun_no > 0)));

CREATE TABLE recipe_ingredient (
  id TEXT NOT NULL PRIMARY KEY CHECK (length(id) = 32),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  recipe_id TEXT NOT NULL REFERENCES recipe (id) ON DELETE CASCADE
    DEFERRABLE INITIALLY DEFERRED,
  position INTEGER NOT NULL CHECK (position IS NULL OR (typeof(position) = 'integer' AND position >= 0)),
  food_source TEXT NOT NULL CHECK (food_source IN ('basic', 'own', 'product')),
  food_key TEXT NOT NULL,
  food_name TEXT NOT NULL,
  nutrients TEXT NOT NULL,
  amount REAL CHECK (amount IS NULL OR (typeof(amount) = 'real' AND amount >= 0)),
  unit TEXT NOT NULL,
  grams REAL NOT NULL CHECK (grams IS NULL OR (typeof(grams) = 'real' AND grams >= 0))
);

CREATE TABLE setting (
  name TEXT NOT NULL PRIMARY KEY,
  value TEXT NOT NULL,
  set_at INTEGER NOT NULL CHECK (set_at IS NULL OR (typeof(set_at) = 'integer'))
);

CREATE TABLE sync_state (
  device_id TEXT NOT NULL CHECK (length(device_id) = 32),
  area TEXT NOT NULL,
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no >= 0)),
  last_success_at INTEGER CHECK (last_success_at IS NULL OR (typeof(last_success_at) = 'integer')),
  last_error TEXT,
  PRIMARY KEY (device_id, area)
);

CREATE TABLE target (
  id TEXT NOT NULL PRIMARY KEY CHECK (id = 'target:' || valid_from),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  valid_from TEXT NOT NULL CHECK (valid_from GLOB '[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' AND valid_from IS date(valid_from, '+0 days')),
  goal TEXT NOT NULL CHECK (goal IN ('weight', 'muscle', 'lean', 'none')),
  is_own INTEGER NOT NULL CHECK (is_own IN (0, 1)),
  kcal_min REAL CHECK (kcal_min IS NULL OR (typeof(kcal_min) = 'real' AND kcal_min >= 0)),
  kcal_max REAL CHECK (kcal_max IS NULL OR (typeof(kcal_max) = 'real' AND kcal_max >= 0)),
  protein_min_g REAL CHECK (protein_min_g IS NULL OR (typeof(protein_min_g) = 'real' AND protein_min_g >= 0)),
  protein_max_g REAL CHECK (protein_max_g IS NULL OR (typeof(protein_max_g) = 'real' AND protein_max_g >= 0)),
  meal_kcal REAL CHECK (meal_kcal IS NULL OR (typeof(meal_kcal) = 'real' AND meal_kcal >= 0)),
  meal_protein_g REAL CHECK (meal_protein_g IS NULL OR (typeof(meal_protein_g) = 'real' AND meal_protein_g >= 0))
);

CREATE TABLE unit_weight (
  id TEXT NOT NULL PRIMARY KEY CHECK (id = 'unit_weight:' || unit || ':' || food_source || ':' || food_key),
  changed_by TEXT NOT NULL CHECK (length(changed_by) = 32),
  change_no INTEGER NOT NULL CHECK (change_no IS NULL OR (typeof(change_no) = 'integer' AND change_no > 0)),
  changed_at INTEGER NOT NULL CHECK (changed_at IS NULL OR (typeof(changed_at) = 'integer')),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  food_source TEXT NOT NULL CHECK (food_source IN ('basic', 'own', 'product')),
  food_key TEXT NOT NULL,
  unit TEXT NOT NULL CHECK (instr(unit, ':') = 0),
  grams REAL NOT NULL CHECK (grams IS NULL OR (typeof(grams) = 'real' AND grams > 0))
);

CREATE TABLE version (
  table_name TEXT NOT NULL,
  id TEXT NOT NULL CHECK (length(id) > 0),
  part TEXT NOT NULL CHECK (part IN ('content', 'return', 'move')),
  written_by TEXT NOT NULL CHECK (length(written_by) = 32),
  written_no INTEGER NOT NULL CHECK (written_no IS NULL OR (typeof(written_no) = 'integer' AND written_no > 0)),
  written_at INTEGER NOT NULL CHECK (written_at IS NULL OR (typeof(written_at) = 'integer')),
  is_in_row INTEGER NOT NULL DEFAULT 0 CHECK (is_in_row IN (0, 1)),
  content TEXT,
  folder_id TEXT CHECK (folder_id IS NULL OR length(folder_id) = 32),
  deleted_at INTEGER CHECK (deleted_at IS NULL OR (typeof(deleted_at) = 'integer')),
  beaten_by TEXT,
  passed_at INTEGER CHECK (passed_at IS NULL OR (typeof(passed_at) = 'integer')),
  is_erased INTEGER NOT NULL DEFAULT 0 CHECK (is_erased IN (0, 1)),
  is_gone_with_pot INTEGER NOT NULL DEFAULT 0 CHECK (is_gone_with_pot IN (0, 1)),
  is_replaced INTEGER NOT NULL DEFAULT 0 CHECK (is_replaced IN (0, 1)),
  is_copy INTEGER NOT NULL DEFAULT 0 CHECK (is_copy IN (0, 1)),
  knew TEXT,
  CHECK (is_in_row = 0 OR content IS NULL),
  CHECK (part = 'move' OR folder_id IS NULL),
  PRIMARY KEY (table_name, id, part, written_by, written_no)
) WITHOUT ROWID;
