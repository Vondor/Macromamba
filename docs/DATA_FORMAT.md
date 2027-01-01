# The user's data: what is stored and how

Step M2.3 of [`BUILD_PLAN.md`](BUILD_PLAN.md). Everything the user makes lies in **one SQLite file** on the phone, `macromamba.db` in the app's database folder. This is **version 5** of the format; the number is SQLite's `user_version`. Version 2 (step M3.10) added [folders](#folders): the table `folder` and two columns in `recipe`. Version 3 (D-048) added `values_per` to `food` and `product`: [per 100 g or per 100 ml](#per-100-g-or-per-100-ml). Version 4 (D-053) added `note` to `recipe`: [the note of a recipe](#the-note-of-a-recipe). Version 5 (step M6.2, first part) added [who wrote what](#who-wrote-what): the table `version` and three columns. The SQL is in `lib/data/migrations.dart`; if this page and the code differ, the code is right.

The basic foods are not in it. They lie in a read-only file inside the app ([`FOOD_DATA.md`](FOOD_DATA.md#the-apps-food-file)).

**The format is for one person's own phone and own devices (up to M6).** It does not cover other people in a shared collection: it does not say which person changed something, or in which collection a thing lies. `recipe.is_shared` only keeps the user's wish. Step M7.1 brings the rest, as a change of the format with its own consent.

## Never stored here

- Pregnancy: it is asked, used and forgotten.
- Passwords and sign-in keys: only in Android's secret store. The password of a [saved file](#with-a-password) is nowhere at all, and of that of the files in the cloud only a few digits of a checksum of its key, to tell whether one is right.
- Other people's addresses.

A test looks through the names of all tables, columns and settings for them. It cannot see what a later step writes into a text column, so each step keeps to this list. `sync_state.last_error` in particular holds the kind of an error, never its text, which may contain an address.

## Rules for all tables

- **Every row that can be synced has these five columns.** Only the class `Change` in `lib/data/app_database.dart` writes them.

  | Column | Meaning |
  |---|---|
  | `id` | 128 random bits, as 32 hexadecimal characters, except in the three tables under [One thing, one id](#one-thing-one-id) |
  | `changed_by` | id of the device that changed the row last |
  | `change_no` | that device's change number. It goes up by one with every write; all rows of one write share it |
  | `changed_at` | when. Decides only between two changes made without knowing of each other |
  | `deleted_at` | when it went to the bin; empty for a row in use |

- **Moments** are milliseconds since 1970 in UTC. **Days** are the user's own calendar day, `2026-03-01`, and times of day are `18:30`. Both stay as they are when the user travels.
- **Weights** are in grams, body weights in kg. The unit is part of the column's name except in `grams`, `amount` and `portions`.
- **Unknown is an empty field (`NULL`), never 0.** Impossible values are refused: text or a negative number where neither can be, bytes or a number in a text column, a day or time that does not exist, an unknown word in a column whose words are listed below, `nutrients` or `ingredients` in another form. The `unit` of an ingredient is `g`, with the same number in `amount` and `grams`, or since step M3.2 a word of the kitchen weights: `piece`, `slice`, `clove`, `teaspoon`, `tablespoon`, `cup`, `can` or `pack` ([`FOOD_DATA.md`](FOOD_DATA.md#kitchen-weights)). See [Amounts as entered](#amounts-as-entered). The words of three columns are settled since M5.5 (`lib/domain/targets/energy_need.dart`), but the store still takes any text there, so whoever reads them must expect others: `sex` is `women` or `men` (which formula), `activity` `sitting`, `standing` or `physical`, `training` `none`, `low` (1 to 2 times a week), `medium` (3) or `high` (4 or more).
- **Whole numbers and decimals.** SQLite 3.9 checks a value before it converts it, newer versions after that. So `lib/data/stored_values.dart` makes every number in a decimal column a decimal before SQLite sees it, and refuses decimals in the others.
- **Barcodes** are digits only, and the tables refuse anything else. The same product can be read with 12 digits (UPC-A) or with 13, of which the first is a 0 (EAN-13). **Stored is always the form with 13**: a code of 12 digits gets a 0 before it. All other lengths stay as they are, also the codes of 8 digits. Whoever looks for a barcode (M4.1 to M4.3) brings it into this form first, with `storedBarcode` in `lib/data/stored_values.dart`.
- **`food_source` and `food_key`** together name a food: `basic` with the code of the food file, `own` with an id from `food`, `product` with an id from `product`. Such references, and those between recipes, pots and days, are not enforced by the database: the other row may be erased, or not have arrived yet, and the copy beside the reference is enough.

### One thing, one id

All other ids are random (`newId`), but that of a [package corrected again](#joining-several-devices) is also later than some others. Three tables hold at most one row for one thing. Their id is made of that thing, so two devices that never met make the same id, and later see two versions of one row instead of two rows. The tables refuse any other id.

| Table | Id | Example |
|---|---|---|
| `product` | `product:` barcode, as stored | `product:2900000000018` |
| `unit_weight` | `unit_weight:` unit `:` `food_source` `:` `food_key` | `unit_weight:tablespoon:basic:Q120000` |
| `target` | `target:` `valid_from` | `target:2026-03-01` |

A unit has no colon in it, so two things never make the same id. What makes the id cannot be changed: a target for another day is another row.

**How a deleted one comes back.** Either it is brought back from the bin, with its old values. Or the user sets the same thing again: then the row in the bin comes back into use under the same id with **only the new values**, nothing of the old ones is left over, and it counts as a new change. After the 28 days the same happens, and the entry in `erased` goes. For other devices (M6.1) the row and an entry in `erased` with the same id are two versions of one thing: the row made with knowledge of the erasing wins.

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

**A new nutrient needs no migration**, only a new code. The app's list is `Nutrient.all` in `lib/domain/nutrition/nutrient.dart` (Q-009); `encodeAmounts` and `decodeAmounts` in `lib/data/nutrients.dart` turn what the calculation uses into this text and back.

### Per 100 g or per 100 ml

`values_per` in `food` and `product` says for what the `nutrients` are on the package: `g`, `ml`, or empty if nobody has said it (Q-011). It is a word for the pages and changes no number: **100 ml count as 100 g everywhere,** and nothing is converted.

- A package that is looked up gets what the list says. **Empty always means that nobody knows it,** and the pages say "per 100 g or 100 ml".
- An own food that was typed in without a package gets `g`, as the form has always said. A copy gets what is known of its original. Losing the barcode, in a file or in the bin, changes nothing.
- The step to version 3 gives `g` to the own foods that were typed in: those without a barcode whose chain of copies does not lead to a package, nor to a food that is not in the table any more. All others and all products stay empty. A food that had lost its barcode in an earlier version, without being a copy, can't be told from a typed one; it counts as typed.
- The user says it in the form of an own food, or when a package that is on the phone is scanned again and the word is missing (`ProductStore.label`, `OwnFoods.label`).
- Copies in recipes, pots and days have no such word. The pages take it from the food.

## Tables that can be synced

Empty is allowed only where it says "or empty".

| Table | One row is | Columns besides the five |
|---|---|---|
| `device` | a device of the user | `name` or empty. `id` is the device's own id |
| `food` | an own food | `name`; `barcode` or empty; `copied_from_source` and `copied_from_key`, or empty if typed in; `nutrients` per 100 g; since version 3 [`values_per`](#per-100-g-or-per-100-ml) or empty |
| `product` | a packaged product from an outside list, kept apart because of its licence | `barcode`; `name`; `source`: `open_food_facts`; `fetched_at`: when the user said yes to it; `nutrients` per 100 g, of a drink those for 100 ml; since version 3 [`values_per`](#per-100-g-or-per-100-ml), which of them it is, or empty. Written by `ProductStore`; no page deletes one yet |
| `unit_weight` | the user's own weight of a piece, spoon or cup, for any food | `food_source`, `food_key`; `unit`; `grams` |
| `folder` | a [folder](#folders) for recipes | `name`. Since version 2 |
| `recipe` | a recipe | `kind`: `saved`, `draft` (an unfinished meal) or `older` (a version replaced by a newer one); `origin_id`: the recipe it was copied from, is a draft of or an older version of, or empty; `name` or empty; `portions`; `meals_per_day`: set only when cooking for several days, the days are `portions` divided by it, and a value above `portions` counts as empty; `finished_weight_g` or empty, in a draft emptied by every change of its ingredients that does not lead back to those of the weighing (D-020); `is_shared`: 1 if the user wants it in the shared collection; since version 2 `folder_id`: the [folder](#folders) it is in, or empty, and `folder_set_at`: when somebody last moved it, or empty; since version 4 [`note`](#the-note-of-a-recipe) or empty; `edited_by`, `edited_no`, `edited_at`: see [Changed and edited](#changed-and-edited); since version 5 `begun_by` and `begun_no`, only in a draft that changes a recipe: the [version](#who-wrote-what) of the recipe it was begun from, or empty |
| `recipe_ingredient` | an ingredient of a recipe | `recipe_id`; `position`; `food_source`, `food_key`; copies: `food_name`, `nutrients` per 100 g; as entered: `amount`, `unit`; `grams` |
| `pot` | a cooked pot | `recipe_id` or empty; copies: `name`, `ingredients` (a JSON list, each with the columns of `recipe_ingredient` from `position` on), `finished_weight_g` or empty; `cooked_on`; `portions`; `meals_per_day` as in `recipe` |
| `pot_change` | portions taken out of a pot | `pot_id`; `kind`: `eaten`, `given`, `thrown` or `corrected`; `portions` taken, above 0 except in a correction; `day`, `time`; only in a correction, and always there: `counted`, `counted_at`; since version 5 `entry_id`: the entry of a day that it was eaten with, or empty. See [What is left in a pot](#what-is-left-in-a-pot) |
| `day_entry` | something eaten | see below |
| `target` | a target from a day on | `valid_from`; `goal`: `weight`, `muscle`, `lean`, or `none` from the day the target was removed; `is_own`: 1 for the user's own numbers; or empty: `kcal_min`, `kcal_max`, `protein_min_g`, `protein_max_g` per day (both the same if it is one number), `meal_kcal`, `meal_protein_g`. Own numbers keep the goal of the target they came from, `weight` if there was none |
| `body_data` | what the user said about the body; there is one row with the same id on every device (`bodyId`, 32 zeros, since version 5), and the app writes over it; deleting the details empties it | all or empty: `age`, `sex`, `height_cm`, `weight_kg`, `wanted_weight_kg`, `slim_weight_kg`, `activity`, `training` |
| `erased` | what is left of a row 28 days after it was deleted | `table_name` and the five columns. Name and values are gone, but see [What stays after erasing](#what-stays-after-erasing) |

**A day entry** holds a copy of what was eaten, so that a later change of a recipe or food changes no day and the amount can still be corrected: `day`, `time`; `kind`: `basic`, `own`, `product`, `recipe`, `pot` or `number`; `source_key` of that food, recipe or pot, or empty; `pot_change_id` or empty; `name`; `amount` or empty, and `unit`, as entered; `grams` or empty; `nutrients` **of the whole thing**; `whole_portions` and `whole_grams`, the size of that whole, or empty. What was eaten is

- `nutrients` x `grams` / `whole_grams` if `grams` is there (a single food has `whole_grams` 100),
- otherwise `nutrients` x `amount` / `whole_portions` (a recipe or pot),
- and just `nutrients` for a number.

If the size of the whole or both amounts are missing, what was eaten is unknown, never 0 (`eatenOf`). `day` and `time` are the user's own when it was logged and are never converted, so an entry stays on its day after a trip and when the clocks change. Something logged later has the day it was eaten on (M5.4). `DayStore` reads a day by comparing `day` as text, in the order of `time`. It also writes everything but new portions of a pot, since M5.3; a number has its calories in `amount` too, with the `unit` `kcal`.

**Whole recipes.** A recipe and its ingredients are one thing. A change of an ingredient also marks its recipe as changed. Devices must take over a recipe with all its ingredients or not at all, never single ingredients. Deleting a recipe marks only the recipe, so it comes back complete.

### What is erased, and when

Only what carries a deletion mark is ever erased, at two occasions, each in one transaction:

- **When the app starts,** what was deleted more than 28 days ago, not counting the longest break since then ([how they are counted](#how-28-days-are-counted)). If that fails, everything stays and the app starts all the same; the next start tries again.
- **When the user empties the bin,** everything in it, whatever its date.

So far this concerns `folder`, `recipe`, `recipe_ingredient`, `food`, `pot`, `pot_change`, `day_entry` and `unit_weight`, the tables from which something can be deleted (`_erase` in `lib/data/app_database.dart`). A step that lets people delete something else adds its table there. A recipe goes with all its ingredients, a pot with all its changes but for the portions of entries that still stand on a day, an own food with the user's weights of its pieces and spoons, which count as deleted together with it. A weight that an ingredient gave to an own food after that was erased goes the same way at the next occasion. **What was eaten from a pot stays:** a `day_entry` has its own copy of everything. Its `pot_change` stays with it, since only that says for [another phone that still has the pot](#cooked-pots-and-days) whether a count had the portion already. It goes at the next occasion after the entry has left its day. The page Bin neither shows nor counts what nobody could miss: an ingredient that was taken out, an unfinished meal without foods and note, a portion that was taken back with "Undo" together with its day entry, a weight of a piece or spoon that the user has taken away, and the copy in which a recipe was changed.

**An own food can go at any time.** An ingredient has its own copy of the name and the values, also in a recipe that lies in the bin, so nothing needs the food any more. One thing stood only in the food: that it was a correction of a scanned product, whose source wants to be named. So when such a food is erased, its ingredients get the `food_source` `product` and the key of that product, and keep the corrected name and values. That is no change of the recipe, and nothing of the food itself stays: every device that erases it does the same.

Each folder, recipe, food, pot and own weight, and each portion taken back with its day entry, leaves an entry in `erased`, **with its five columns as they were when it was deleted.** Another device that brought the thing back in the meantime knew of the deletion, so its version wins. Ingredients leave no entry of their own: devices take over recipes only as a whole. Nor do the changes of an erased pot: a device drops every change whose pot is in `erased`, unless its entry still stands on a day. What [`version`](#who-wrote-what) has of an erased thing keeps its numbers, moments and marks, and loses its content; that of weights and of changes of an erased pot too, which have no entry in `erased`. An older version whose time is over goes at a start of the app in the same way. SQLite overwrites what is erased in the file (`secure_delete`). If a phone keeps a log beside the file (`-wal`), the app empties it after erasing.

### What stays after erasing

An entry in `erased` keeps the id of the row, so that other devices erase it too. A random id says nothing. The ids of [three tables](#one-thing-one-id) do: **the barcode of a deleted product, the unit and food of a deleted own weight (for a basic food its code) and the day from which a deleted target counted stay readable**, together with the time. Values and typed names never stay. In [the files of the cloud](#files-in-the-users-cloud) such an id is only in the file of its own area: the day of a deleted target in that of weight, age and target, the barcode of a deleted product in that of the recipes.

### Amounts as entered

An ingredient keeps how somebody entered it (`amount`, `unit`) **and** what that weighed (`grams`). Only the grams count; the rest is for reading: "2 tablespoons". They are the weight of one times the number, worked out in whole thousandths of a gram, when the ingredient is entered, and never again: neither a correction of our list nor another own weight changes what is stored. A `unit` that the app does not know, from a later version, is shown in grams and stays in the row.

**Cups and spoons are always the metric ones,** also if somebody uses US units (D-052): 1 US cup is stored as `amount` 0.946 with the `unit` `cup`, a US tablespoon as 0.986 of a `tablespoon` and a US teaspoon as 0.986 of a `teaspoon`. The grams beside it come from the exact size (a US cup has 236.5882365 ml), not from that rounded number. Ounces and pounds are stored as grams, with the `unit` `g`. So a reader needs to know nothing of the setting.

What one weighs comes, in this order, from `unit_weight` (the user's own), from [the list](FOOD_DATA.md#kitchen-weights), and for an own food that is a copy from the food it was copied from. `UnitWeightStore` writes `unit_weight`. **A copy of an own food** gets rows of its own with the weights of that food, and its `copied_from_...` name the basic food or product at the end of all copies, or the own food itself if none of them comes from a basic one. So it needs no other own food, which can be erased. Taking an own weight away marks it as deleted, and the one of the list counts again. There is no own weight for `g`.

### Changed and edited

When an own food is changed, the recipes that use it take over its new name and values. That **changes** the recipe, so that other devices fetch it, but nobody has **edited** it. The five columns tell of the last change; `edited_by`, `edited_no` and `edited_at` tell of the last edit by a person: the device, its change number and the moment. The store writes both itself. Since version 5 deleting a recipe and bringing it back are no edits either; before, they wrote these three too. For the other tables only [`version`](#who-wrote-what) tells the two apart. The same holds when a product is corrected: its ingredients become ones of the new own food, so their `food_source` and `food_key` change too. And it holds when a recipe is [moved](#folders). Only `Change.copyFoodInto` and `Change.moveRecipe` change without editing.

The rule ([how it was built](#joining-several-devices)):

- Two versions of a recipe are in conflict only if both were **edited** without knowing of each other. Only then does one of them go to the bin as "older version". `edited_at` decides between them.
- If only one side was edited, that version is used, whatever the other side copied in the meantime.
- After that, every ingredient of an own food takes the food's current name and values, and is written only if they differ. The food is synced as a row of its own, so all devices end with the same values.

### Folders

A recipe is in one folder or in none; no folder is inside another one. They have no order of their own and are sorted by name. Two may have the same name.

- **`folder_id` counts only while its folder is there.** If that is in the bin, erased or unknown, the recipe is in none. So deleting a folder writes nothing but its own row: no recipe is deleted or changed, and brought back it has its recipes again, except those that were moved, deleted or put into none since. After the 28 days it is erased, and the recipes keep an id that leads nowhere.
- **Moving a recipe is a change, not an [edit](#changed-and-edited).** It puts no older version into the bin, and the list of recipes says nothing of it. `folder_set_at` is the moment of the last move, so that an edit on one device does not undo a move on another: for M6.1, the newest move decides where the recipe is, apart from everything else in it. Whoever moves it while knowing of an earlier move writes a later moment, whatever the clock says. Moving it to where it is already is no move.
- **The copy in which a recipe is changed** has no folder. Keeping the changes leaves the recipe where it is, also if it was moved in the meantime. The open meal may be in a folder, and stays there when it is saved.
- **What is made of a recipe is beside it:** a copy, and one saved for another number of portions as a new recipe. If that takes the place of the old one, it stays in the folder, and the old version, which goes to the bin, keeps the same: brought back it is beside the other.

`FolderStore` in `lib/data/folder_store.dart` writes them.

### The note of a recipe

`note` in `recipe` is what the user wrote about the recipe, as plain text with line breaks (`\n`), or empty (D-053). `tidyNote` in `lib/domain/recipe_note.dart` makes the stored form: no empty lines around it, and per line what `honestName` does with a name. A note with nothing to see in it is empty.

- **At most 10,000 characters,** counted as the file counts them, where an emoji is two or more: about five printed pages, and at most 40 kB in the row, far below the 2 MB that Android hands over at a time. The page takes no text that would be longer, and the file is refused with one. Nothing shortens a note.
- **"Save everything" ends at 32 MiB,** the most that a file can have. That is somewhat below 3,300 recipes whose notes are all as long as possible; the app then says that it could not make the file. Nobody gets there in practice, so nothing is done about it.
- **It is part of the recipe.** Writing it is an [edit](#changed-and-edited); it is changed in the `draft` like everything else, and the `older` version has the note from before. A copy and a recipe saved for another number of portions take it along, word for word: numbers in it are text.
- **An unfinished meal can have one** and gives it to the recipe.
- **A cooked pot has none.** Its page leads to the recipe while that is there.

### What is left in a pot

What is left is never stored, always computed:

> `counted` of **the newest correction**, minus the `portions` of all changes that are not corrections and **not in that count yet**. Without a correction: `portions` of the pot, minus the `portions` of all changes. Older corrections no longer count.

**A change is in a count already** (`isInCount`) if

- the same device wrote it before the count: same `changed_by`, smaller `change_no`, or
- it was eaten before the count: its `day` and `time` are before those of the count. In the same minute it is after the count: rather one portion too few on the page than one that is not there.

Whoever counts sees what is there. What was eaten before is gone by then, so it takes nothing off any more if somebody logs it later, on another day's page, or corrects or removes it (step M5.4). What was eaten after the count is taken off, also if it is logged later. If the count is undone, everything counts again as before.

A correction is a count: the user says how many portions are there. It stores

- `counted`: the number the user gave, also 0,
- `counted_at`: the moment of the count,
- `portions`: what the pot would have left **without any correction**, minus `counted`. This can be 0, or below 0 if more is there than expected. Since step M5.4 nothing is computed from it; it says how far the count was off, and stays in the table.

The newest correction is the one in use with the latest `counted_at`, and with the greater id if two are the same. Whoever counts again while knowing of an earlier count writes a `counted_at` after it, even if the phone's clock says otherwise. So a wrong clock never makes an old count win over one made with knowledge of it.

Example: 14 portions, 5 eaten. The phone counts 8 (`portions` 1), the tablet, without internet and a little later, counts 7 (`portions` 2). Together 7 are left. Adding both differences would give 6. One more eaten: 6 left. One eaten the day before and logged only now: still 6.

**`day` and `time` of a `pot_change` say on which side of the last count it is.** They are those of the `day_entry`, except after a trip or a changed clock: `PotStore` compares the two as moments (`counted_at`, unless that is more than 26 hours away from the count's own day and time, because the clock was wrong), and if the texts would say something else, the `pot_change` gets the time of the count, or one minute before it. The `day_entry` always has the user's own day and time.

**Something eaten writes two rows in one transaction** (`PotStore`, since M5.1): the `pot_change` of the kind `eaten`, and the `day_entry` with its id in `pot_change_id`. That entry has the `kind` `pot`, the pot in `source_key`, the portions in `amount` with the `unit` `portion`, no `grams`, the `nutrients` of the whole pot, and its portions and finished weight in `whole_portions` and `whole_grams`. `given`, `thrown` and `corrected` write no day entry. "Undo" puts the deletion mark on both rows. If the portions of that entry are corrected later, its `pot_change` gets the deletion mark and a new one is written, whose id the entry has then. An entry removed from the day keeps its `pot_change` unless the portion is back in the pot. If a later count has the portion already, nobody is asked: the `pot_change` gets the deletion mark too, and what is left stays the same. Put back, it becomes a new `pot_change` with a time before that count.

**"Undo the last change"** takes the change that was made last. Those made on one device (`changed_by`) go by `change_no`, whatever its clock said; a change counts as made no earlier than the ones of the same device before it. Between devices this moment decides. It has no influence on what is left.

## Tables that stay on this phone

| Table | Holds |
|---|---|
| `own_device` | each id this database was written under on some phone, with the last change number given out: `device_id`, `last_change_no`; `is_retired`: 1 once a newer id has replaced it, and from the start for an id that only stands for [a phone in a file](#cooked-pots-and-days) |
| `clock` | one row for [How 28 days are counted](#how-28-days-are-counted): `seen_at`, `doubted_at` or empty |
| `setting` | `name`, `value`, `set_at`. Names so far: `view`: `simple` or `gym`; `language`: `phone` (as the phone is set), `de`, `en` or `pl`; `look`: `phone`, `light` or `dark`; `units`: `metric` or `us`, which changes only what is shown and typed; `chart`: `bar`, `plate`, `bowl` or `snake`; `daily`: `on` or `off`, whether amounts are compared with those for a day; `start`: `cook`, `recipes` or `day`, the tab the app opens with; `breaks`, which nobody chooses: the [breaks](#how-28-days-are-counted) as JSON, each `[start of the app, length]` in milliseconds. No row, or a value this version does not know, counts as `phone`, for `view` as `simple`, for `units` as `metric`, for `chart` as `bar`, for `daily` as `on`, for `start` as `cook`, for `breaks` as none. `cloud`, which nobody chooses either: what this phone has to remember about [the files in the cloud](#what-this-phone-remembers), as JSON; without it everything is read and written again |
| `version` | who wrote what, see [there](#who-wrote-what). Since version 5 |
| `sync_state` | what was read from which device, per area of data: `device_id`, `area`, `change_no` up to which everything is known, `last_success_at` or empty (when something new of it was last read from the cloud), `last_error` or empty (not used so far). The rows of this phone's own id say what it wrote itself, also after another device has replaced it |

Android adds a table of its own, `android_metadata`.

## The device id

This phone's id also lies in the file `device_id` in Android's no-backup folder, which Android copies to no other phone. At every start the file and the database are compared. **If the file is missing, or the database does not know its id or has retired it, the phone gets a new one.** That retires all older ids in the database, and a retired id is never used again, not even if the data return to the phone it came from. So a new phone that received the data, or a phone whose data were replaced by another phone's, never writes under an id that somebody else uses.

For later steps: whoever replaces the data by an older state must retire all ids in it, because the numbers given out since then are not known there. Putting a copy back after a loss does that, and **"replace" in M4.7 must do it too: the phone takes a new id afterwards**, also when going back.

## How 28 days are counted

Deleted things and the copy made before a migration are kept for 28 days of 24 hours, so summer time changes nothing. A phone's clock can be wrong, so at every start of the app `lib/data/clock.dart` decides whether the clock is believed. **Nothing is erased for its age at a start where it is not.**

- The clock is believed if it is at most 29 days away from the last start at which it was believed (`seen_at`), before or after it.
- A longer step in either direction is doubted, and the moment noted (`doubted_at`). The clock is believed again at once when it is back in the first range, or once it stands 7 to 180 days after that moment. If it stands before that moment or more than 180 days after it, this is another step, and the 7 days begin again.
- A copy dated in the future was made while the clock was wrong; its 28 days count from now on. Of something deleted that holds only for a date more than 29 days ahead. A nearer one stays: perhaps the clock is behind now, and with a new date the thing would go too early. **While the clock is in doubt, no date is changed either.**
- A copy or a file set aside gets its date only at a start at which the clock is believed. Until then it carries the year 2037.
- **Something deleted** gets that year as `deleted_at` too if the clock is wrong at that moment (`dateForBin`): it was doubted at the last start, stands before the last believed one or more than 29 days after it. So something deleted while the clock is a year behind does not go as soon as the clock is right. At the next believed start `deleted_at` becomes the time of that start, and the other columns stay, because nobody edited anything.
- **Breaks, for deleted things only.** If the clock is behind by a few days while something is deleted, nobody notices: when it is put right, that looks like days on which the app was not opened. So every believed start more than a day after the last one is noted as a break, with its length (`setting`, `breaks`), and **the longest break since the deletion does not count**, up to 29 days. Whoever opens the app daily has things for 28 days, once a week for 35, after three weeks of holiday for 49, and never for more than 57 by this rule. The page Bin counts the same way, so after a holiday it shows more days again.

So turning the clock a year forward and back erases nothing, nor does a start in 1970 after the battery was empty, and somebody who was away for months keeps deleted things a week longer. A clock that was wrong for so long that it was believed is doubted for a week when it is put right, then believed. A wrong step of less than 29 days cannot be told from a holiday and is believed, and so is a wrong clock that goes on for a week. **What the rules don't catch:** a clock that is wrong by less than a day, or moved forward in several steps on different days, can cost a deleted thing the part that the longest break does not cover; and one that was believed while it was wrong by more than 29 days costs it more. For copies breaks do not count, so a clock that was behind by some days when a copy got its date makes it go that much earlier. The day, and the 7, 29 and 180 days, are our own choice.

## The file to take along

"Save the file" and "Get data from a file" on the page "Save or get data" (D-029, an early part of steps M4.6 and M4.7; cooked pots and days since D-048). The code is `lib/data/data_file.dart` for the form and `lib/data/data_file_store.dart` for what comes in and out. The file has all saved recipes, own foods, scanned products and [folders](#folders) that are not in the bin, the user's own weights of pieces and spoons, except those of own foods in the bin, the cooked pots with everything taken out of them, and all that was eaten. It does **not** have the unfinished meal, changes of a recipe that nobody has kept, the bin, the settings, or any device id. **Anyone who gets the file can read it, unless it was saved [with a password](#with-a-password).**

It is one JSON object in UTF-8, by default called `Macromamba-2026-12-27.json`:

```json
{
  "format": "macromamba-data",
  "version": 5,
  "saved_on": "2026-12-27",
  "folders": [
    {"id": "11223344556677889900aabbccddeeff", "name": "Breakfast"}
  ],
  "products": [
    {
      "barcode": "2900000000018",
      "name": "Example oats",
      "source": "open_food_facts",
      "licence": "ODbL-1.0",
      "fetched_at": 1798372800000,
      "values_per": "g",
      "nutrients": {"ENERCC": 370.0, "PROT625": 13.5}
    }
  ],
  "foods": [
    {
      "id": "0f1e2d3c4b5a69788796a5b4c3d2e1f0",
      "name": "Example skyr",
      "copied_from_source": "basic",
      "copied_from_key": "X000001",
      "nutrients": {"ENERCC": 63.0, "FAT": "traces", "NACL": {"at_least": 0.1}, "FE": null}
    }
  ],
  "unit_weights": [
    {"unit": "tablespoon", "food_source": "basic", "food_key": "X000002", "grams": 12.0}
  ],
  "recipes": [
    {
      "id": "00112233445566778899aabbccddeeff",
      "name": "Bowl",
      "folder_id": "11223344556677889900aabbccddeeff",
      "portions": 4.0,
      "meals_per_day": 2,
      "finished_weight_g": 1900.5,
      "note": "Slice the onion.\nStir in 2 minutes before serving.",
      "ingredients": [
        {
          "food_source": "own",
          "food_key": "0f1e2d3c4b5a69788796a5b4c3d2e1f0",
          "food_name": "Example skyr",
          "amount": 200.0,
          "unit": "g",
          "grams": 200.0,
          "nutrients": {"ENERCC": 63.0, "FAT": "traces", "NACL": {"at_least": 0.1}, "FE": null}
        },
        {
          "food_source": "basic",
          "food_key": "X000003",
          "food_name": "Example onion",
          "amount": 0.5,
          "unit": "piece",
          "grams": 40.0,
          "nutrients": {"ENERCC": 30.0}
        },
        {
          "food_source": "product",
          "food_key": "product:2900000000018",
          "food_name": "Example oats",
          "amount": 50.0,
          "unit": "g",
          "grams": 50.0,
          "nutrients": {"ENERCC": 370.0, "PROT625": 13.5}
        }
      ]
    }
  ],
  "pots": [
    {
      "id": "aabbccddeeff00112233445566778899",
      "recipe_id": "00112233445566778899aabbccddeeff",
      "name": "Bowl",
      "cooked_on": "2026-12-26",
      "portions": 4.0,
      "meals_per_day": 2,
      "ingredients": [
        {
          "food_source": "basic",
          "food_key": "X000003",
          "food_name": "Example onion",
          "amount": 0.5,
          "unit": "piece",
          "grams": 40.0,
          "nutrients": 0
        }
      ],
      "changes": [
        {
          "id": "bbccddeeff00112233445566778899aa",
          "writer": 0,
          "kind": "eaten",
          "portions": 1.0,
          "day": "2026-12-26",
          "time": "18:30",
          "entry_id": "ccddeeff00112233445566778899aabb"
        },
        {
          "id": "ddeeff00112233445566778899aabbcc",
          "writer": 0,
          "kind": "corrected",
          "portions": 1.0,
          "day": "2026-12-27",
          "time": "08:00",
          "counted": 2.0,
          "counted_at": 1798354800000
        }
      ]
    }
  ],
  "removed_pots": [
    {
      "id": "eeff00112233445566778899aabbccdd",
      "changes": [
        {
          "id": "ff00112233445566778899aabbccddee",
          "writer": 1,
          "kind": "given",
          "portions": 2.0,
          "day": "2026-12-20",
          "time": "13:00"
        }
      ]
    }
  ],
  "eaten": [
    {
      "id": "ccddeeff00112233445566778899aabb",
      "day": "2026-12-26",
      "time": "18:30",
      "kind": "pot",
      "source_key": "aabbccddeeff00112233445566778899",
      "name": "Bowl",
      "amount": 1.0,
      "unit": "portion",
      "nutrients": 1,
      "whole_portions": 4.0
    },
    {
      "id": "eeff00112233445566778899aabbccdd",
      "day": "2026-12-27",
      "time": "12:15",
      "kind": "basic",
      "source_key": "X000003",
      "name": "Example onion",
      "amount": 50.0,
      "unit": "g",
      "grams": 50.0,
      "nutrients": 0,
      "whole_grams": 100.0
    }
  ],
  "nutrient_sets": [
    {"ENERCC": 30.0},
    {"ENERCC": 12.0}
  ]
}
```

- The fields have the names and the meaning of the columns above. `nutrients` is an object here, not a text. Ingredients stand in their order, which takes the place of `position`.
- **A product** has the barcode [as stored](#rules-for-all-tables), 1 to 14 digits, and its key is always `product:` with that barcode. `source` is `open_food_facts`, and `licence` names the licence of that database as SPDX does, so that whoever gets the file knows it; another source or licence needs another version of the file. `fetched_at` is a moment from 1970 to 2100. As in a lookup, at most 900 kcal and 100 g of anything per 100 g. The values are those of Open Food Facts; what the user corrected is an own food in `foods`, with the same `barcode` and `copied_from_source` `product`. **If that own food is deleted,** also if it is still in the bin, it is not in `foods`: an ingredient made of it has the `food_source` `product` and that product's key, but its own `food_name` and `nutrients`. So an ingredient whose name or values differ from those of its product has the user's correction.
- **What refers to a product or a folder** (`food_key`, `copied_from_key`, `folder_id`) must find it in the file. If a recipe has a product that the phone does not know any more, the ingredient says `own`, with the barcode filled up with zeros to 32 digits as its key. **So versions 1 and 2 write every product;** when read, it is like an ingredient whose own food was deleted. A recipe that has the product and one that has it in this way count as the same, and so do one with a correction and one whose correction was deleted.
- **A pot** has its ingredients as in the table, at least one, and its `changes` in the order in which they were written. `writer` numbers the phones that wrote them, from 0; it stands for the id of a device, which is not in the file, and is needed to know what [a count took in](#what-is-left-in-a-pot). `entry_id` is what was eaten with that portion. It can name an entry that is not in the file, because it was removed and the portion stayed taken; if the entry is there, it must be a portion of this pot.
- **Of a pot in the bin** the file has only what was taken out of it, and of an erased one only the portions of what still stands on a day: in `removed_pots` its `id` and its `changes`, at least one, in the form of those above. Its name and ingredients stay where they are. No pot stands in both lists.
- **What was eaten** stands in `eaten`, sorted by day, time and when it was logged, with the fields of a [day entry](#tables-that-can-be-synced). Only `pot_change_id` is missing, because the change says it.
- **`nutrient_sets`** has each set of values of pots and days once, and `nutrients` in them is its place in that list, from 0. The same breakfast on a thousand days would otherwise have its 30 values a thousand times.
- `saved_on` is the user's calendar day. May be left out: `values_per`, which then is not known; in a food `barcode` and the two `copied_from_...` (both or none); in a recipe `origin_id`, `folder_id`, `meals_per_day`, `finished_weight_g` and `note`. A field that is not there is empty.
- **There are five versions of a file without a password, and the app writes the oldest that can hold what there is,** so that an older app can read the file. Version 1 has no `unit_weights`, and its `unit` is always `g`. Version 2 (M3.2) is written for one other unit or one own weight. Version 3 (M3.10) has `products`, `folders`, `folder_id` and the `food_source` `product`; it is written if there is a product or a folder. Version 4 (D-048) has `pots`, `removed_pots`, `eaten`, `nutrient_sets` and `values_per`; it is written if there is something in one of the first three, a product with that word, or a food for which it says something else than an older file. Version 5 (D-053) has `note` in a recipe, and otherwise all that version 4 has; it is written if there is a note. **In versions 1 to 3 a food without the word means what the step to [version 3 of the store](#per-100-g-or-per-100-ml) makes of it:** typed in is for 100 g, and of a package, a copy of one and a copy of a food that is not in the file nobody knows it. So recipes with foods that were typed in stay readable for older apps. An older app then says, before it looks at anything else, that the file needs a newer Macromamba; it adds nothing.
- `food_source` is `basic`, `own` or, since version 3, `product`. In an ingredient `unit` is `g` or a word of the kitchen weights, which needs an `amount` from 0.001 to 99,999. In `unit_weights` it is one of these words, the `grams` are above 0 and at most 99,999, no unit of a food stands there twice, and an own food must be in the file too. At most 32 MiB, 90,000 weights, 10,000 each of recipes, foods, products, folders and pots, 100,000 entries in `eaten` and as many changes of all pots together, 10,000 `removed_pots`. **Pots and entries have a copy of their values each in the store,** where the file has them once. So a small file could become a huge row that no phone can read back: Android hands over 2 MB at a time. The ingredients of a pot that is cooked may therefore have 1,000,000 bytes as they are stored (`mostPotBytes`), enough for about 1,500 basic foods. In a file they may have 1,250,000, measured in the same way (`PotSize`): some numbers and keys are a little longer there, and whatever was cooked has to fit. And all pots and entries together 128 MiB, more than 100,000 entries with all their values. That is worked out before anything is written. Numbers are not below 0 and at most 1e16, portions and meals a day at most 999. A name has at most 4,000 characters, something to see in it, and no line break. Nothing is nested deeper than 32, and there are at most 4,000,000 values; both are looked at before anything is made of the file. **Signs that nobody sees or that turn the direction of a text are taken out of a name when it is read,** and a tab or another kind of space becomes a space (`honestName` in `lib/domain/recipe_names.dart`): a name could otherwise look like another one. The app counts 100 letters when somebody types one, and a letter can have any number of accents, so a longer name is shortened in the file; saving never fails because of a name. A `note` has at most 10,000, something to see in it, and may have line breaks.
- **One wrong or unknown field, and the whole file is refused.** So anything new in the file (a field, a unit, a source, a target) needs the next `version`. A later app still reads this one. An app that meets a higher `version` looks at nothing else and says that it needs an update. For that, every later form stays a JSON object with `format` and `version`, also one with a password, which is version 6. **So the next version of a file without one is 7.**

**Reading a file only adds.** No row on the phone is changed or deleted, not even one in the bin, and all of it happens in one transaction. Something that was deleted on the phone, or erased since, comes back out of an older file as a new thing, once; what lies in the bin stays there. For each recipe and food of the file:

1. The phone has the same under the same id: nothing happens. "The same" is what the user sees: name, values, amounts (also the unit), portions, meals a day, finished weight and note. A value that is not there is the same as an unknown one, and a number that the app itself may have put behind the name does not count (below). Which own food an ingredient belongs to does not matter if its name and values are the same.
2. The phone has the same under another id, and nothing else in the file stands for that one: nothing happens either. So the second reading finds the copies that the first one made.
3. Otherwise it is added, under its id from the file. If that id is taken, by something else or in the bin, it gets a new one. The id of a food is also taken if an ingredient on the phone still points to it with another name or other values: the food was deleted, and this one must not take over its recipes.

If something added has a name that a recipe (or food) on the phone has already, it gets a number: "Chili (2)". A name of nearly 4,000 characters is shortened for that. **A number that the user typed is part of the name:** "Cola (330)" and "Cola (500)" are two foods. The app's own is told from it by two signs. It is never higher than there are things with that name on the phone (also in the bin) and in the file, because the app counts from 2 and takes the first that is free. And the two have the same id, or one of these ids is in use on the other side too, because something added keeps its id unless that is taken. Things that were erased from the bin no longer count here. So after emptying it, "Chili (3)" may no longer be recognised as the "Chili" of an old file, which is then added once more; nothing is lost by that.

**A product of the file is added only if the phone has none with its barcode.** One package is one row everywhere, so what this phone has of it stays, name and values, and the page says so if the file has something else. The user's correction of a package is an own food with its barcode and is added like every own food; it has its barcode, and so stands for the package here too, only if this phone knew nothing of the package before. If it had the product or an own food with that barcode, also one in the bin, the correction comes without it, as a food beside them: what a scan finds here and what "Eaten before" offers stays the same. If several own foods of a file have one barcode, only the first by name keeps it, because that is the one a scan finds on the phone the file comes from. One in the bin does not stand in the way of the very same food (id, name and values), which one's own file brings back. An own food that has lost its barcode in that way, or [in the bin](ARCHITECTURE.md#scanning-a-package), is still the same one when a file is read again.

**A folder of the file is known** if the phone has one with its id, whatever it is called here, or else one with the same name (capital letters do not matter). No folder here stands for two of the file: if somebody has renamed one and the file has another with that name, that one is added beside it. Otherwise it is added, with a new id if its own is taken: a folder in the bin stays there, and recipes that lie in it do not follow a new one. Added recipes go into the folder that stands for theirs. **A recipe that is here already stays where it is.**

**An own weight of the file is added only if the phone has none for that unit of that food,** nor one that was taken away here: what somebody has set on this phone counts. That of an own food goes to the food that stands for the one in the file. That of a product counts for the same package. The page counts weights like recipes, foods and products, also in a file with nothing else, and says so if a weight of the file differs from what was set here.

An ingredient of an added recipe leads to the own food that stands for the one in the file. If the file does not have that food, because it was deleted, the ingredient has its copy of name and values, and never leads to another food of the phone that happens to have the id.

All these rows are written as changes and edits of this phone, with its own device id and the current time.

### With a password

Whoever saves the file may set a password (M4.8). It is off by default, and a file without one is written byte for byte as before. The code is `lib/data/locked_file.dart`; the key and the seal come from the package `cryptography` ([`THIRD_PARTY.md`](THIRD_PARTY.md)).

```json
{"format":"macromamba-data","version":6,"lock":{"key":"argon2id","memory_kib":32768,"rounds":2,"lanes":1,"salt":"AAAAAAAAAAAAAAAAAAAAAA==","cipher":"xchacha20-poly1305","nonce":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"},"sealed":"..."}
```

- **Inside `sealed`** is a whole file of one of the versions 1 to 5, as its bytes, and behind it the 16 bytes of the seal, all in Base64. A file with a password inside another one is refused.
- **The key** is made from the password with Argon2id (RFC 9106, version 1.3): 32 MiB of memory, 2 rounds, 1 lane, 32 bytes. OWASP asks for at least 19 MiB, 2 rounds and 1 lane. The salt has 16 bytes.
- **The seal** is XChaCha20-Poly1305 with a nonce of 24 bytes. Salt and nonce are new for every file, from the secure random numbers of the system. It covers the header too: every byte of the file before the content of `sealed` is bound into it.
- **The password** is brought into the form NFC of Unicode and then written as UTF-8. Otherwise an "ü" typed as one sign and one typed as "u" with two dots would be two passwords. Nothing else is changed: spaces and capital letters count. Any password with at least one sign is taken. Android makes the NFC form (`composed` in `UserFiles.kt`), because Dart has nothing for it.
- **The header is checked before anything is computed,** because anyone can write one: memory from 19,456 to 65,536 KiB, 2 or 3 rounds, 1 lane, these two methods only, salt and nonce of exactly these lengths. The whole file must be letter for letter as the app would write it, without another order, space or field. Anything else is damaged, without a question for the password. The limit of 32 MiB holds for the locked file, so about 24 MiB of data fit.
- **A wrong password and a changed file look the same** to the app, and it says so. Either way nothing is read.
- **Forgotten means gone.** There is no second way in.
- **What the file still tells:** that it is from Macromamba and has a password, about how much data it has (by its size), and the day in its name.
- **The work happens beside the page,** in an isolate of its own. The password is in memory until the file is written or read, and nowhere else. If Android ends the app while the place for the file is being picked, the app asks for the password again and writes nothing until there is one or the user says that none is wanted.
- An app before M4.8 says that the file needs a newer Macromamba.

A file that is [sent to somebody](#a-file-for-somebody-else) never has a password.

### Cooked pots and days

These follow other rules than recipes, since the same thing exists only once: a portion that was eaten was eaten once, whatever file brings it. **A pot, a change of a pot and a day entry are the same if they have the same id.** Names and values are never compared to find one (D-048):

1. **What is here stays as it is.** If somebody has corrected an entry on one of the two phones, this phone keeps its own version, and the page says that some are different in the file. The newer one does not win: the file does not say when an entry was changed, and nothing is replaced without a question.
2. **What was removed here does not come back,** neither from the bin nor after it was erased, and the page says so. That is other than for recipes, which come back from an older file as a new thing: an entry that was removed because it was wrong would otherwise count again.
3. **A pot that is here gets the changes that are missing.** So portions taken on either phone are gone from it on both, once each phone has got the file of the other. How many are left is worked out as always, so the newest count wins. The same holds for a pot in the bin, which stays there, and for changes from a pot that lies in the bin of the other phone: the pot here stays, with fewer portions. If this phone does not have that pot, these changes are left out. Name, ingredients and portions of the pot stay those of this phone.
4. **A portion never counts twice.** Correcting an entry takes back its change of the pot and makes a new one. So a change of the file is left out if this phone has its own change for the same entry, also one that was taken back.
5. **A change and its entry stay tied** (`pot_change_id`), as long as the change is in use here and belongs to no other entry. An entry can come without its change, because this phone did not have the pot. If a later file brings the pot and the change, they are tied then. If the entry was corrected here meanwhile, it takes its own amount out of the pot instead, as a new change of this phone. As long as its time is the same, that change stands where the one of the file does, before or after a count.
6. **An erased pot** stays erased. What was eaten from it comes with its portion, which is of use only to the next phone; what else was taken out does not. The other way round, a pot that was erased on the other phone stays here. What was eaten from it is gone from it here too: the portions of what still stands on a day are kept when a pot is erased, and are in `removed_pots`. If the file has an entry but nothing of its pot, because it comes from a phone that has never had it, the entry takes its amount out of the pot here, at its own time, as a new change of this phone. What somebody gave or threw away before erasing the pot is not known to anybody any more; it stays in the pot here until somebody counts.
7. **Foods and recipes that are gone** matter to nobody: pots and entries have their own copy of name and values. If the food or recipe is in the file, `source_key`, `food_key` and `recipe_id` lead to what stands for it here, which can have another id. If it is not, the reference stays as it was and leads nowhere, or, for a food whose id is taken here by another one, to a new id.

The rows are written in the order of the file, so what counts among entries of the same minute stays the same. **For each `writer` of the file this phone makes a new device id,** which it never writes with itself (`is_retired` from the start), and numbers the changes by their place in the file. That keeps apart what a count took in and what came after it, also in a file of a file. If this phone has earlier changes of the same pot by that writer, those that follow them in the file go on under the same id with higher numbers. So a count made in the same minute as the portion before it, or after the clock went back, leaves the same number on both phones. None of these ids are in any file.

**`values_per` of the file** comes along with a food or product that is added. Of one that is here already it is not taken over: a product here stays as it is. If one of the two does not know it, they count as the same. That an entry was logged from an own food and the file says a product, or the other way round, is no difference: it is so while a correction of the package lies in the bin. If they contradict each other, a product stays and the page says so, and an own food is added beside this one.

**How big and how slow:** 3 years with 8 entries a day are 8,760 entries and a file of 1.9 MB. On the computer that runs the tests it takes 0.2 s to read them out of the store, 0.2 s to write the file, 0.1 s to read it and 0.8 s to add them. Writing, reading and checking the file happen beside the pages. The store is read 500 rows at a time and written 100 at a time, and the pages never waited longer than 0.1 s for it. A test measures this (`test/data/data_file_days_test.dart`); nobody has measured it on a phone yet.

## Joining several devices

The rules (step M6.1, D-050) are in `lib/domain/sync/` and work in memory. Since version 5 the store writes down what they need with every change, see [Who wrote what](#who-wrote-what). [Files in the user's cloud](#files-in-the-users-cloud) carry them from one device to the other. **Nothing in the app does that yet:** no page calls `CloudSync`, there is no connection to a cloud, and nothing leaves the phone (M6.3 to M6.5).

Each device writes only its own state and reads those of the others. **Other than in the file to take along, all end up equal:** a newer version takes the place of an older one, and what was deleted goes everywhere. The order of reading does not matter, and reading the same again changes nothing.

- **Who knew what.** A state says for each area up to which change number of every device it knows everything (`sync_state` has that column). A version that one device has and the other does not is new to it if its number is higher, and was replaced knowingly if not. Clocks have no say in that.
- **A thing** is a recipe with its ingredients, a food, a pot, one change of a pot, an entry of a day and so on. It has its content, that somebody brought it back, and the last move, each with the number of its write. Deleting marks what the deleting device knew. So whatever it did not know, an edit, a move, a portion taken from the pot, keeps the thing in use.
- **Two edits that did not know of each other:** the newer one is used, the other lies in the bin as an older version for four weeks. The same content written twice is no conflict. Every older version can be used again (`useOlder`); the one used so far then lies in the bin instead. One of a recipe can also become a recipe beside it (`bringBackOlder`).
- **Out of a file** (`takeFromFile`), for example on a new phone: nobody knows what happened since it was saved, so it is marked. Whatever a user has written on any device goes before it, also an older edit, a move or a deletion. If the content differs, the one from the file lies in the bin as an older version. If the thing was deleted elsewhere, also long ago, it lies in the bin for four weeks from the moment this is noticed. If nobody has written or deleted anything, it is used, and of two files the one saved later. Changed, moved or brought back by the user it counts like any other change.
- **Moves** follow [Folders](#folders); ingredients of own foods follow [Changed and edited](#changed-and-edited): a recipe always says what the food says now.
- **A join never leaves a thing without content.** If each side claims to know all that the other has, both keep theirs. Devices that count properly never come to that, only a made-up number does.
- **What is left in a pot** is computed [as always](#what-is-left-in-a-pot). With one difference: a count has a list of the changes whose portions were gone when it was made, as far as the device knew. These are never taken off again, whatever the clocks say. Of the others only those are left out that were eaten at an earlier time than that of the count. A count without a list, from before there was one, goes by number and time as today. If two devices corrected one entry, each took its portions out; deleting one of these changes deletes all of that entry that the device knows.
- **The bin** is tidied after every reading. An erased thing leaves its id and marks, so a device that was away for months brings back nothing. If it changed the thing without knowing of the deletion, it has the content still, and the thing is there again.

**A package that is corrected again** after its first correction was erased: an ingredient of the erased one counts as one of the package, in the store and in the rules, so it becomes one of the new correction on every device. Three things see to that, without a new column: before two devices are joined, every ingredient of a correction that is erased on either of them is one of the package again; of two corrections in the same version of a recipe the one with the greater id is used; and the id of a correction comes after those of all own foods that are erased on this phone (`idAfter`, 96 of its 128 bits are random). If a correction was erased before another device ever saw it, that one still has the values from before in the recipe: then both take those whose text (`nutrients`, then `food_name`) is greater. That is no better than the other, but the same everywhere.

**What the rules don't catch:** if somebody corrects a package on one device while a recipe with it is edited on another, the edited recipe keeps the package as an ingredient, with its old values, until somebody picks the corrected food there; other recipes get it. If two devices correct the same portion around a count and one clock is wrong, the pot can show too few portions until the next count. Beside that, portions given away from a pot that was erased since are missing if another device's portion brings the pot back. If a used recipe comes back whose own food was erased in a newer version than that device had, the recipe shows its own copy of the food. And the caller has to give dates for the bin that a wrong clock has not touched (`dateForBin`).

### Who wrote what

Since version 5 (agreed by the maintainer on 2027-01-01) the phone remembers of each recipe, food, pot, entry of a day and so on which device changed, moved, brought back or deleted it, and when. Everything about that is in **one table, `version`**. It stays on this phone until the user switches on sharing with own devices, then the rows of the areas that are switched on go into [the files of the cloud](#files-in-the-users-cloud). It is not in a file to take along.

**One row is one write about a thing that still counts.** Usually a thing has one, its last edit. The table has no row for an ingredient (it belongs to its recipe), nor for a recipe that is not `saved`.

| Column | Meaning |
|---|---|
| `table_name`, `id` | the thing. Its own row may be erased |
| `part` | `content`: somebody wrote what the thing is. `return`: somebody brought it back. `move`: somebody put the recipe into a folder or into none |
| `written_by`, `written_no`, `written_at` | which device, its change number, and when. These three with `table_name`, `id` and `part` name the row, but for the moment. The moment of something out of a file is that at which the file was saved: the beginning of its day in UTC, as the file has only the day |
| `is_in_row` | 1: the content is the one that the thing's own row has. So the content that is used is stored once |
| `content` | otherwise the content, as JSON: `values`, the columns of the row without those that say who changed it, where it is and what only a draft has; and `parts`, the ingredients of a recipe, in the same way. Empty if it is in the row, erased or not needed any more. Besides older versions, a move or a return has one if the recipe was something else then |
| `folder_id` | of a move: the folder, or empty for none |
| `deleted_at` | when somebody who knew this row deleted the thing. A row without it keeps the thing in use |
| `passed_at` | since when this content lies in the bin because somebody went on with another one |
| `beaten_by` | since when it lies there because a newer one is used that did not know of it: JSON, a list of `[device, number, moment]` of the newer ones |
| `is_erased` | 1: its time in the bin is over |
| `is_gone_with_pot` | 1, of a change of a pot: somebody who knew it deleted the pot, or it was written when the pot was in the bin. It does not keep the pot in use |
| `is_replaced` | 1, of a move: the recipe was changed since, so what it was like then is not needed. Also if that is not known |
| `is_copy` | 1: it came out of a file, and no user of these devices wrote it |
| `knew` | of a count of a pot: JSON, the ids of the changes whose portions were gone when somebody counted. Empty if nobody wrote that down |

**Who writes it.** Only `Change`, in the same transaction as the change itself, with `VersionKeeper` (`lib/data/version_keeper.dart`). That does not decide anything: it gives the rules in `lib/domain/sync/` what the change is about, and stores what they say. So the store and the rules can't drift apart, and `test/data/shared_store_random_test.dart` compares them after every step of made-up histories.

**Who reads it.** `readShared` in `lib/data/shared_rows.dart` turns the whole database into the form of the rules, and `writeShared` writes back what came of reading others: rows, versions, what was erased, and in `sync_state` up to which number every known device is known, also those heard of through another one, and this phone itself. **That number is said per area:** the highest one of a device that this area still has, or that `sync_state` noted for it. The last number of this phone (`own_device`) is not used, because it goes up with every meal that is logged, and a file with only the recipes would tell that. The areas there are `kitchen`, `days` and `body`. A row that the rules take out of the bin or into it gets this device's stamp; otherwise the five columns are those of the version that is used. What stays on this phone, a draft or an ingredient in the bin, gets the name and values of an own food too.

**What the pages show is as before.** They read the same rows as in version 4. As long as no other device's days were read, what is left in a pot is computed from `changed_by`, `change_no` and the times, without `knew`. On one phone both give the same number, unless a pot with portions out of a file was counted while the clock was far behind: the page may then show fewer left than the rules with `knew`. Once the days of another device were read (`sync_state` has a row for them), `PotStore` asks the rules (`SharedView.leftInPot`), since only these know what each device had seen.

**A portion that is all that keeps a pot:** if another device had deleted the pot, putting that portion back puts the pot into the bin. "Undo" right after that brings back both.

**What older data get.** The step to version 5 writes what the tables knew, and leaves the rest empty:

- Each thing gets one content: that of its last edit for a recipe, that of its last change for the others. For something in the bin or brought back that can be the deleting or the bringing back, as nothing else is known. The date in the bin is that of the row.
- **Moves:** the last one, with the moment from `folder_set_at` and the device and number of the row's last change. Who moved it is not known, and neither is what the recipe was like then (`is_replaced`). A folder without a moment gets the moment 0, so that any real move counts as later.
- **Nobody is said to have brought something back,** and a count has no `knew`, so it goes by number and time as before.
- Changes, entries and pots whose writer only stands for [a phone in a file](#cooked-pots-and-days) are marked as out of a file, with the moment they were read, since that of the file is not known. **Recipes and foods out of a file can't be told from the user's own** and count as those.
- Changes of a pot that is not in use get `is_gone_with_pot`; `entry_id` comes from the entry that names the change.
- Every entry in `erased` gets an erased row.
- A draft that changes a recipe counts as begun from the recipe as it is: both were on this phone.

What the file to take along says about a count can be worked out from the order of the changes and their `writer`; the store does that when it reads one.

## Files in the user's cloud

Step M6.2. The code is `cloud_sync.dart` (when what is read and written), `cloud_file.dart` (the frame), `cloud_content.dart` (what is in it), `cloud_folder.dart` (what a cloud has to offer) and `cloud_state.dart`, all in `lib/data/`. No page uses it yet.

**One file per device and area.** The areas are switched on one by one: `kitchen` (folders, recipes, own foods, products, weights of pieces and spoons, names of devices), `days` (entries of the days, pots and their changes) and `body` (targets and body data). A file has its own area and nothing of the others; `SyncKind` in `lib/domain/sync/content.dart` says what belongs where. Each device writes only its own files and reads those of all others.

**The name** is `macromamba-<area>-<device>-<number>.cloud`: the area in small letters, the device id (32 hexadecimal digits) and a whole number from 1 to 12 digits without leading zeros. The number goes up with every file that the device writes, whatever the area, and none is used twice. A file is never written over: a newer one gets a new name, and the older one is deleted once the newer one was read back as it was sent. Only the newest good file of a device and area counts. Files with any other name are left alone.

### The form of a file

One line of text, and behind it bytes:

```json
{"format":"macromamba-cloud","version":1,"area":"kitchen","device":"00112233445566778899aabbccddeeff","number":7,"password_no":0,"password_by":"00000000000000000000000000000000","length":1234}
```

- **The first line** is a JSON object in ASCII, at most 2,048 bytes with the line feed (`0A`) that ends it. `area`, `device` and `number` are those of the name. `password_no` and `password_by` say [which password counts](#setting-changing-and-removing-the-password). `length` is the number of bytes behind the line. A file with a password also has `lock`, with the same seven fields and limits as in [a saved file](#with-a-password). Other fields are not allowed.
- **Without a password:** the content, packed with gzip (RFC 1952), and the 32 bytes of the SHA-256 of everything before them, the first line included. That finds a broken transfer. It does not stop somebody who changes the file on purpose.
- **With a password:** the packed content, locked with XChaCha20-Poly1305, and its seal of 16 bytes. The additional data are the bytes of the first line with its line feed. So area, device, number and everything else in the line are bound into the seal, and a file that is moved to another name or place does not open. The key comes from the password as in a saved file (Argon2id, 32 MiB, 2 rounds, password in NFC and UTF-8).
- **One key for all files of a password:** the device that sets it makes the salt, and all others use the same, so the key is computed once per start of the app. The nonce of 24 bytes is new and random for every file.
- **Neither kind is taken for the other.** A saved file begins with another `format`, is one JSON object without a line feed and seals another header. A cloud file is none of that, and the locked bytes of one in the frame of the other don't open, also under the same password.

**The content** is a JSON object in UTF-8 without spaces or line breaks:

```json
{"knowledge":{"<device>":12},"things":[{"table":"recipe","id":"<id>","content":[{"written_by":"<device>","written_no":12,"written_at":1800000000000,"content":{"values":{"name":"Chili"},"parts":[]}}],"return":[],"move":[]}]}
```

- `knowledge`: of each device the change number up to which this one knows everything in this area.
- `things`: everything of the area, also what lies in the bin and what is left of erased things. The app writes them in a fixed order; a reader must take any. `table` and `id` are as in the tables. `content`, `return` and `move` are lists of the versions of that `part`, as in [`version`](#who-wrote-what). `content` has at least one; the other two are left out if empty, and only a recipe has `move`.
- **A version** has the columns of the table `version` under their names: `written_by`, `written_no`, `written_at`, `content`, `folder_id`, `deleted_at`, `beaten_by` (`[[device, number, moment], …]`), `passed_at`, `is_erased`, `is_gone_with_pot`, `is_replaced`, `is_copy` and `knew`. What is empty is left out, and a mark is there only if it is set, as `true`. `is_in_row` is not there: `content` always has the content itself.
- **`content` of a version** has `values`, all columns of the table but `id`, `changed_by`, `change_no`, `changed_at` and `deleted_at`, and of a recipe also without `kind`, `folder_id`, `folder_set_at`, `edited_by`, `edited_no`, `edited_at`, `begun_by` and `begun_no`. A recipe with ingredients also has `parts`, each with `position`, `food_source`, `food_key`, `food_name`, `nutrients`, `amount`, `unit` and `grams`. All columns are there, also empty ones as `null`, and no others. JSON inside a column (`nutrients`, `ingredients`) stays a text.

The same data always give the same content, so a phone can tell that it has nothing new to write. **What is not in any file:** unfinished meals, settings, the bin of ingredients, the last change number of the phone, and anything of an area that is off. A change of this form gets a new `version`, also if a table gets a new column: the test that compares the columns fails then.

**What is refused:** more than 16 MiB, or more than 64 MiB unpacked (unpacking stops there); a first line that is not as above, which is looked at before anything is computed; more than 1,000 devices, 400,000 things or versions, 1,000 versions of one part or 10,000 ingredients; any unknown field, any value the tables would refuse, an id that does not fit to what it names; a version that the file's own `knowledge` does not cover; and a file that has a change of this phone that it has not made yet. One wrong field refuses the whole file. If a file only claims in `knowledge` to know more changes of this phone than there are, the claim is cut to the real number and the rest counts, because the other device can have that from a made-up file.

**Numbers that are not believed**, as after the highest one there is no other: a `password_no` above 1,000,000, or more than 1,000 above the one this phone knows (the first time: above 0, or above the lowest if all files are locked); such a file is `damaged`, and the one before is tried. And a file with this phone's own id and a higher number than it has given counts only if it is whole and at most 1,000,000 ahead.

### A round

`CloudSync.run(areas, password)` does one round. At most one runs at a time.

1. **List** the folder. Delete this phone's files of every area that is off, before anything else, also if the password is missing and if all areas are off. That is all files that are listed and all that this phone remembers to have begun, as the list may not show one yet. Then list again. Until every deletion has worked and a list shows none of them, that is reported (`notRemoved`) and tried again in the next round. So whoever switches an area off calls rounds until that note is gone.
2. **Read** the newest file of every other device and area that is on, if its number is higher than that of the last one read. If it is broken, the one before is tried, three at most. At most 20 devices, those known already first. Of a device of which no file was loaded, or one was of no use, the first line of its newest readable file of any area is looked at as well: it can say that there is a password. This is done once for each new file.
3. **Look at the password.** If one is needed and missing or wrong, the round ends here, and nothing but step 1 has been written or deleted.
4. **Join** everything with the data of this phone by [the rules](#joining-several-devices), in one transaction. If the user changes something meanwhile, it is joined again. Nothing is erased for its age here; that is done at the start of the app, by a clock that it believes.
5. **Write** each area whose content or password is another than that of this phone's last file, under a new number, and read it back. Only when one is there as it was sent are all other files of this phone in that area deleted, and deletions are only begun after the last area. If the cloud is full, the other areas are still tried.

So a stop at any point loses nothing: either the old file is there or the new one, or both. A half one has no right length or checksum and is passed over. One that was cut off on its way down, so that it has another length than listed, is loaded again in the next round; any other bad one is not loaded again until the app starts anew. Reading a file twice or an old one again changes nothing.

**How it ends** (`CloudOutcome`): `done`, `passwordNeeded`, `passwordWrong`, `filesAreOpen`, `passwordNotSet`, or what was wrong with the folder: `full`, `signInRefused` or `unreachable`.

**What is reported** (`CloudNote`, with the area and device): `damaged` (half, changed, swapped or hostile), `newerApp` (a higher `version` or an unknown area; not read, not touched), `older` (the newest file of a device is older than one read before), `otherPassword`, `stillOpen`, `tooMany`, `tooLarge`, `notWritten` and `notRemoved`. In all these cases the last good state stays in use, because it is already in this phone's data.

### Setting, changing and removing the password

Every file says which setting of the password it was written under: `password_no`, and the device that set it, `password_by`. The first is 0 with zeros, without a password. Whoever sets, changes or removes it writes the next higher number. The highest counts, and the greater device id if two devices did it at once.

**Whoever does it** first joins what the others have, then writes all own files anew, and only then deletes the old ones. If that is stopped, the next round goes on: the phone notes the new setting before it writes the first file.

**The others** find a file with a higher setting. With a password they end with `passwordNeeded` or `passwordWrong` until they have the right one, and write nothing. Then they write their own files anew and delete their old ones. So files without a password of a device that has not been opened since stay in the cloud until then, and that is reported (`stillOpen`). The same is reported of this phone's own open files as long as they are not deleted, for example because the cloud has no room for the locked ones.

**If the number can't go up any more** (1,000,000), setting a password ends with `passwordNotSet` and changes nothing. Only made-up files lead there; another folder helps.

**If the password was removed,** a phone that has one ends with `filesAreOpen` and writes nothing until somebody says that this is right (a round without a password) or sets one. Otherwise whoever runs the cloud could take the password away by putting an open file there.

### What is assumed of the folder

`CloudFolder` has four calls, all that Nextcloud (WebDAV) and Google Drive both offer:

- **list** gives the names and sizes of all files. It may be out of date: a new file may be missing and a deleted one still named. If a name is there more than once, as Drive allows, it is listed once, with the size of the file that `read` gives.
- **read** gives all bytes of a file, or nothing if it is not there. Of several with one name it takes the one made last. **A file must be found by its name right after it was written,** also if the list does not show it yet; otherwise every file would count as not written. It gives up if there are more than it was told to take at most.
- **write** puts a file under a name that was never used before. It may stop half-way and leave a part under that name. Nobody has to rename, lock or write over anything.
- **delete** removes all files of that name. It is done also if there is none any more, or the list has never shown it.

What goes wrong is one of three things, so that a page can say what to do: `full` (no room), `signInRefused` (sign in again) or `unreachable` (no internet, no answer, anything else). **Each call has to end after a while,** also if the cloud never answers, since nothing above it stops it. The order, times and owners of files are not used.

### What this phone remembers

The setting `cloud`: `device`, the id it belongs to; `number`, the last one given to a file; `password`, the setting that counts with its `lock` and `check`, four bytes of the SHA-256 of `macromamba-cloud` and the key; `own`, per area the number, size, checksum of the content and setting of the password of the last own file; `seen`, per area and device the number of the last file that was read; `looked`, per device the number of its newest file whose first line is known; `files`, per area the numbers of this phone's files that were begun and are not known to be gone, each with `open` if it has no password and `deleted` if only the list has to confirm it. What is empty is left out.

If the phone gets [a new id](#the-device-id), for example because its database was copied to a new phone, the files of the old one are those of another device from then on. **Switching an area off does not remove them,** because this phone can't know whether the old one still uses them. Somebody has to switch it off on the old phone, or delete the files in the cloud. The page for it (M6.5) has to say so.

### What the files still tell

- **Without a password** whoever can read the folder reads everything in the areas that are on, and whoever can write there can change it.
- **With one,** the names, first lines and sizes still tell: which areas are on, how many devices there are and their ids, how often and when they write, about how much is in them, and that there is a password.
- **With only the recipes switched on,** the numbers of the writes in it have gaps where the phone wrote something else. How many such writes lie between two changes of recipes can be seen, not what they were. Each change has its time too, and the files come one after the other, so this shows roughly how much was written when, for example that somebody logs every evening.
- **An older file** can only be told from a new one by a phone that has read the newer one. A new phone takes what is there. If all files of a device vanish, that is not reported.

## A file for somebody else

"Send to someone", "Send recipes" and "Send this folder" (M4.4, D-044) write the same form with less in it. There is no other format: the page for received files and "Get data from a file" read it like any other, and the oldest version that can hold it is written. The code is `DataFileStore.readPicked`. In it are:

- **the picked recipes** as they are saved, without changes that nobody has kept, with their note and the name, key, values and amount of every ingredient. The page shows the notes before anything is sent
- **the own foods in them,** and the user's weights of pieces and spoons of these and of the scanned products in them. Weights of basic foods are not needed: the recipe has the grams
- **the scanned products in them** with their source and licence. If the user has corrected one, the correction goes as an own food that names the product it came from, and the product goes along with the values of Open Food Facts, also if the correction was deleted since (see "A product" in [the file to take along](#the-file-to-take-along))
- **a folder,** only if that whole folder was picked: its id and name, and `folder_id` in its recipes

Otherwise than in the file to take along:

- **Cooked pots and days are never read for it,** nor are targets, body data and settings. If a package in it has `values_per`, or an own food says something else than an older file would mean, it is version 4 with empty lists for them, since only that version can hold the word.
- `origin_id` is left out: nobody is told what a recipe was made from. So is `copied_from_...` if that was another own food.
- `fetched_at` is the first moment of its month (UTC). How old the values are matters; the day and time of a scan are nobody's business.
- The name of the file says only what is in it: `Macromamba-Chili-con-carne.json` for a recipe or folder, `Macromamba-Recipes-3.json` for several. Letters and digits of any language stay, all else becomes "-", up to 60 letters and 180 bytes.

The ids of the recipes, foods and folder stay. They are random and say nothing about the phone or the user, and by them a file that is read twice adds nothing. `saved_on` is the day of sending.

## A file from somebody else

A file that another app hands over (M4.5, D-046) is read, checked and added by the code for the file to take along, under the rules above. Beside them:

- **Before a yes nothing is written.** `DataFileStore.look` works out what would come of the file with the same code, in a read-only way. `keep` does it again in the transaction that writes, and writes only if it is still the same.
- **Only what is new comes along.** Foods, packages and own weights that belong only to recipes that are here already are left out.
- **The recipes go into the folder of the file,** or into the one, or none, that the user picks instead.
- **Several recipes of the file can be the same one here;** all of them are skipped. In a file to take along each stands for itself.
- **Names have at most 120 letters;** of a longer one 119 and "…" are saved, and the page says so. The app takes 100 from somebody who types and at most 100 from Open Food Facts, so nobody's own name changes on its way to a friend and back.
- **A note is shown before a yes** and is only text: no address in it can be tapped. It is never shortened, because one that is too long makes the file a wrong one.
- **At most 1,000 ingredients in one recipe.** "Get data from a file" has no such limit, so that everybody gets their own file back.
- **A file to take along is told from a sent one** by what only the first can have: no recipe at all, more than one folder, recipes outside its folder, a food, package or weight that no recipe needs, the origin of a recipe, a pot or something eaten. One without any of these looks the same in both ways, and nothing is lost by taking it for a sent one.

## Migrations

At the start the app compares the version of the file with its own:

1. **Newer file:** refused before anything opens it for writing. It stays unchanged.
2. **Damaged file:** refused and left alone until the user has chosen a way on (below). Android would otherwise delete it. After a kill in the middle of a write the file can only be read once SQLite has undone that write; this is tried on a copy of the file and its journal first, so it needs room for that copy.
   **Lost file:** if the file is gone or empty, but there is a copy or the phone has an id already, the app does not quietly start anew. It reports it as a problem of its own (`lost`). As long as a damaged or lost file is only reported, nothing is changed and no copy is deleted.
   **The ways on**, the same for both: put the newest good copy back (`WhenLost.putCopyBack`; the copy itself stays, and the phone gets a new id; without a good copy nothing changes) or start without data (`WhenLost.startEmpty`). What is left of the old file, with its journal, is set aside as `macromamba.db.<random>.damaged`. When starting without data the copies are set aside too, as `macromamba.db.v<version>.<random>.copy`, so that the copy of the next migration does not replace them. All of it is kept for 28 days from that start. A later "put back" uses a copy set aside only if there is no other.
3. **Older file:** copied to `macromamba.db.v<version>.copy`. The copy is compared byte by byte and checked by SQLite. Without a good copy, for example on a full disk, no migration runs.
4. The copy, all missing migrations and the new version number are made in one transaction, so a kill leaves the old or the new version, and of two openings at once only one migrates.
5. If one fails, the change is undone; if SQLite could not do that, the copy is put back. Either way the copy is gone afterwards, because the file has the same content again.

The copy of the last migration is kept for 28 days, as long as the bin and [counted the same way](#how-28-days-are-counted). **Emptying the bin does not delete it** (D-031): it also holds what nobody has deleted, and may be the only way back after a damaged file. So a copy, or a file set aside, can hold something erased for up to 28 days longer, which [`privacy.md`](privacy.md) says. "Delete everything" (M8.1) must delete it, and everything set aside. Half-made files (`.tmp`) are deleted once they are an hour old; younger ones may belong to another opening.

**No version is changed any more, although the stage is Alpha:** since the first test version (M2.10) meals lie in them on phones. `test/data/schema_test.dart` compares the tables of every version with a stored copy, `test/data/schema_v1.sql` and so on, and fails if one changes. It sees tables and indexes, not what is written into them: a new form of `nutrients`, of an id or of a word in a column that old data does not have is a change of the format too.

**Adding a version:** append a function to `migrations` in `lib/data/migrations.dart`, never edit an old one, describe the change here, and give `test/data/upgrade_test.dart` rows for the new version: it fills every table and column of each earlier version, opens the file with the app, and compares every old value and its type. Store the new tables as `test/data/schema_v<version>.sql`; the test prints them. The files of older versions are never touched. The copy before the migration is made by itself (step 3 above). The oldest supported phones bring SQLite 3.9; newer SQL fails there although it works in the tests.

## Why all tables exist from the start

The steps M5.1 and M5.6 need tables but have no consent for the data format planned, and one agreed format is simpler than several. This holds up to M6; the shared collection (M7.1) is not covered. Since the first test version (M2.10) every change is a migration. Tables that nothing has written to yet are easy to replace.
