# The user's data: what is stored and how

Step M2.3 of [`BUILD_PLAN.md`](BUILD_PLAN.md). Everything the user makes lies in **one SQLite file** on the phone, `macromamba.db` in the app's database folder. This is **version 1** of the format; the number is SQLite's `user_version`. The SQL is in `lib/data/migrations.dart`; if this page and the code differ, the code is right.

The basic foods are not in it. They get a read-only file of their own (step M2.5).

## Never stored here

- Pregnancy: it is asked, used and forgotten.
- Passwords and sign-in keys: only in Android's secret store.
- Other people's addresses.

A test looks through the names of all tables, columns and settings for them. It cannot see what a later step writes into a text column, so each step keeps to this list. `sync_state.last_error` in particular holds the kind of an error, never its text, which may contain an address.

## Rules for all tables

- **Every row that can be synced has these five columns.** Only the class `Change` in `lib/data/app_database.dart` writes them.

  | Column | Meaning |
  |---|---|
  | `id` | 128 random bits, as 32 hexadecimal characters |
  | `changed_by` | id of the device that changed the row last |
  | `change_no` | that device's change number. It goes up by one with every write; all rows of one write share it |
  | `changed_at` | when. Decides only between two changes made without knowing of each other |
  | `deleted_at` | when it went to the bin; empty for a row in use |

- **Moments** are milliseconds since 1970 in UTC. **Days** are the user's own calendar day, `2026-03-01`, and times of day are `18:30`. Both stay as they are when the user travels.
- **Weights** are in grams, body weights in kg. The unit is part of the column's name except in `grams`, `amount` and `portions`.
- **Unknown is an empty field (`NULL`), never 0.** Number columns refuse text and impossible values.
- **`food_source` and `food_key`** together name a food: `basic` with the code of the food file, `own` with an id from `food`, `product` with an id from `product`. Such references, and those between recipes, pots and days, are not enforced by the database: the other row may be erased, or not have arrived yet, and the copy beside the reference is enough.

### `nutrients`

The values of a food, as JSON: nutrient code (from [`FOOD_DATA.md`](FOOD_DATA.md)) to value. The unit of each nutrient is the one listed there, for example mg for `FE`.

```json
{"NACL": 0.0, "FE": null, "VITD": "traces", "CHO": {"at_least": 3.2}, "PROT625": 13.175}
```

| Written | Meaning |
|---|---|
| a number, also 0 | the value |
| `null`, or the code is not there | unknown |
| `"traces"` | more than zero, too little to count |
| `{"at_least": n}` | a part is unknown, the true value may be higher |

**A new nutrient needs no migration**, only a new code. The list of nutrients is still open (Q-009).

## Tables that can be synced

Empty is allowed only where it says "or empty".

| Table | One row is | Columns besides the five |
|---|---|---|
| `device` | a device of the user | `name` or empty. `id` is the device's own id |
| `food` | an own food | `name`; `barcode` or empty; `copied_from_source` and `copied_from_key`, or empty if typed in; `nutrients` per 100 g |
| `product` | a packaged product from an outside list, kept apart because of its licence | `barcode`; `name`; `source`; `fetched_at`; `nutrients` per 100 g |
| `unit_weight` | the user's own weight of a piece, spoon or cup, for any food | `food_source`, `food_key`; `unit`; `grams` |
| `recipe` | a recipe | `kind`: `saved`, `draft` (an unfinished meal) or `older` (a version replaced by a newer one); `origin_id`: the recipe it was copied from, is a draft of or an older version of, or empty; `name` or empty; `portions`; `finished_weight_g` or empty; `is_shared`: 1 if in the shared collection |
| `recipe_ingredient` | an ingredient of a recipe | `recipe_id`; `position`; `food_source`, `food_key`; copies: `food_name`, `nutrients` per 100 g; as entered: `amount` or empty (for "some"), `unit`; `grams` |
| `pot` | a cooked pot | `recipe_id` or empty; copies: `name`, `ingredients` (a JSON list, each with the columns of `recipe_ingredient` from `position` on), `finished_weight_g` or empty; `cooked_on`; `portions` |
| `pot_change` | portions taken out of a pot | `pot_id`; `kind`: `eaten`, `given`, `thrown` or `corrected`; `portions` taken, below 0 if a correction puts some back; `day`, `time`. What is left is always computed |
| `day_entry` | something eaten | see below |
| `target` | a target from a day on | `valid_from`; `goal`: `weight`, `muscle`, `lean`, or `none` from the day the target was removed; `is_own`: 1 for the user's own numbers; or empty: `kcal_min`, `kcal_max`, `protein_min_g`, `protein_max_g` per day (both the same if it is one number), `meal_kcal`, `meal_protein_g` |
| `body_data` | what the user said about the body; the newest row counts | all or empty: `age`, `sex`, `height_cm`, `weight_kg`, `wanted_weight_kg`, `slim_weight_kg`, `activity`, `training` |
| `erased` | what is left of a row 28 days after it was deleted | `table_name`. Name, values and everything else are gone |

**A day entry** holds a copy of what was eaten, so that a later change of a recipe or food changes no day and the amount can still be corrected: `day`, `time`; `kind`: `basic`, `own`, `product`, `recipe`, `pot` or `number`; `source_key` of that food, recipe or pot, or empty; `pot_change_id` or empty; `name`; `amount` or empty, and `unit`, as entered; `grams` or empty; `nutrients` **of the whole thing**; `whole_portions` and `whole_grams`, the size of that whole, or empty. What was eaten is

- `nutrients` x `grams` / `whole_grams` if `grams` is there (a single food has `whole_grams` 100),
- otherwise `nutrients` x `amount` / `whole_portions` (a recipe or pot),
- and just `nutrients` for a number.

**Whole recipes.** A recipe and its ingredients are one thing. A change of an ingredient also marks its recipe as changed. Devices must take over a recipe with all its ingredients or not at all, never single ingredients. Deleting a recipe marks only the recipe, so it comes back complete.

## Tables that stay on this phone

| Table | Holds |
|---|---|
| `own_device` | each id this database was written under on some phone, with the last change number given out: `device_id`, `last_change_no` |
| `setting` | `name`, `value`, `set_at`. Names so far: `view`, `language`, `look` |
| `sync_state` | what was read from which device, per area of data: `device_id`, `area`, `change_no` up to which everything is known, `last_success_at` or empty (the device's last contact), `last_error` or empty |

Android adds a table of its own, `android_metadata`.

## The device id

This phone's id also lies in the file `device_id` in Android's no-backup folder, which Android copies to no other phone. At every start the file and the database are compared. **If the file is missing, or the database does not know its id, the phone gets a new one.** So a new phone that received the data, or a phone whose data were replaced by another phone's, never writes under an id that somebody else uses.

For later steps: whoever replaces the data from a file (M4.7) must not turn `last_change_no` back for an id that goes on being used.

## Migrations

At the start the app compares the version of the file with its own:

1. **Newer file:** refused before anything opens it for writing. It stays unchanged.
2. **Damaged file:** refused and left alone. Android would otherwise delete it.
3. **Older file:** copied to `macromamba.db.v<version>.copy`. The copy is compared byte by byte and checked by SQLite. Without a good copy, for example on a full disk, no migration runs.
4. All missing migrations run in one transaction together with the new version number, so a kill leaves the old or the new version.
5. If one fails, the change is undone and the copy put back.

The copy of the last migration is kept for 28 days, as long as the bin. Emptying the bin (M3.4) and "delete everything" (M8.1) must delete it too.

**Adding a version:** append a function to `migrations` in `lib/data/migrations.dart`, never edit an old one, describe the change here, and test the step with a filled file of the version before. The oldest supported phones bring SQLite 3.9; newer SQL fails there although it works in the tests.

## Why all tables exist from the start

The steps M5.1 and M5.6 need tables but have no consent for the data format planned, and one agreed format is simpler than five. Until the first test version (M2.10) version 1 may still be changed in place; after that every change is a migration. Tables that nothing has written to yet are easy to replace.
