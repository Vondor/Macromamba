# Architecture

<!-- Keep this current with every structural change; agents read it before planning. -->

## Overview

Flutter with SQLite on the phone, no server (D-014). The parts are designed with the first build steps ([`BUILD_PLAN.md`](BUILD_PLAN.md)). What is already fixed is below.

## Components

| Component | Responsibility | Depends on |
|---|---|---|
| `lib/main.dart`, `lib/app.dart` | Start; look and language of the whole app | `lib/app/` |
| `lib/app/` | `theme.dart`: every colour, size and text style. `settings.dart`: language, look, chart, simple or gym view, comparing with a day and the start tab, saved in the store. `gym_view.dart`: how every page learns which of the two views is on. `meal_chart.dart`: the four charts, and how every page learns which one is chosen. `cooking.dart`: the open meal, or the recipe being changed, as all pages see it. `recipes.dart`: the saved recipes as all pages see them. `own_foods.dart`: the user's own foods and the scanned products as all pages see them, and the search among all foods. `pots.dart`: the cooked pots as all pages see them, and what was just done with each. `bin.dart`: what lies in the bin, brought back through the four before. `data_moving.dart`: the way through a file. `sending.dart`: the file for somebody else. `receiving.dart`: one from somebody else. `start_page.dart`: opens the store, then shows `home_page.dart` with the tabs, or the page about a problem | `lib/data/`, `lib/screens/`, `lib/widgets/` |
| `lib/screens/` | The pages, put together from the shared parts. `foods_gate.dart` opens the foods for a page that needs them, or says why not. `cook_page.dart` and `recipes_page.dart` are tabs; `meal_pages.dart` is what both share, the way from the first food to the saved recipe: `search_page.dart`, `amount_page.dart`, `meal_page.dart`, `ingredient_page.dart`; from there `nutrients_page.dart` (everything in one portion), `finished_page.dart` (the weight after cooking), `days_page.dart` and `compare_page.dart` (for several days, both with `count_stepper.dart`) and `food_info_page.dart` (where the values come from). `save_recipe_page.dart` asks for a name, `recipe_page.dart` shows a recipe and its menu, `scaled_pages.dart` is for cooking more or less of it, `cooked_page.dart` asks how many portions a pot has, `pots_page.dart` shows what is left and `pot_page.dart` what else can be done to a pot, `change_recipe_page.dart` is the page of the meal for a recipe, and the question about the changes. `my_foods_page.dart` lists the user's own foods, `own_food_form.dart` is the form for one, `own_food_questions.dart` what it asks, and `own_food_pages.dart` opens them from wherever they are needed. `scan_page.dart` has the camera and the field for the number, `lookup_page.dart` the answer and every reason for none, and `scan_pages.dart` opens them. `bin_page.dart` shows what was deleted and asks before the bin is emptied. `data_file_pages.dart` saves everything as a file and gets it back. `send_page.dart` says what somebody else gets before it is sent, `receive_page.dart` what came from somebody before it is saved. `privacy_page.dart` says in short what [`privacy.md`](privacy.md) says in full. `saving.dart`: one change at a time, and the note if it could not be stored | `lib/widgets/`, `lib/app/`, `lib/data/` |
| `lib/widgets/` | The shared parts: page frame, texts, rows, boxes, buttons, chips, switch, steppers, fields, the chart of a meal, tabs, icons. `test/widgets/parts_page.dart` shows all of them | `lib/app/theme.dart`, `lib/app/meal_chart.dart`, `lib/l10n/` |
| `lib/l10n/` | One file of texts per language (`app_*.arb`), `numbers.dart` for numbers and amounts, `weights.dart` for weights in [metric or US units](#metric-and-us-units), `nutrient_names.dart` for what the nutrients are called. The Dart code made from the texts is not in the repository | intl |
| `lib/domain/typed_number.dart` | What somebody typed into a number field | Dart only |
| `lib/domain/food_search.dart` | Finds foods by what is typed, in memory and on the phone only ([`FOOD_DATA.md`](FOOD_DATA.md#how-a-food-is-found)) | Dart only |
| `lib/domain/targets/` | What a body uses in a day, the suggested targets for the three goals with their limits, own numbers, and how a day lies to a target ([The target rules](#the-target-rules)) | Dart only |
| `lib/domain/sync/` | How the data of several own devices become the same ([The rules for several devices](#the-rules-for-several-devices)) | Dart only |
| `lib/domain/label_check.dart`, `label_number.dart` | How the numbers of a package are read, and what looks wrong in the numbers somebody typed in from a package | Dart only |
| `lib/domain/kitchen_unit.dart` | Pieces, spoons and cups: the units, how many as whole thousandths (also "½" and "1 1/2"), which one a new food opens with, and the grams of that | Dart only |
| `lib/domain/barcode.dart` | What a typed or scanned number is, with its check digit | Dart only |
| `lib/domain/units.dart` | Metric and US units: factors, steps and roundings ([Metric and US units](#metric-and-us-units)) | Dart only |
| `lib/domain/grams.dart` | The steps of the plus and minus buttons for grams, the least amount, and adding and comparing weights without the noise of binary numbers | Dart only |
| `lib/domain/pot.dart` | What is left in a pot, and `Portions`, whole thousandths of a portion | Dart only |
| `lib/domain/recipe_names.dart` | How recipe names are sorted and searched: without capitals and accents | Dart only |
| `lib/domain/often_used.dart` | Which foods are offered before anything is typed | Dart only |
| `lib/domain/nutrition/` | The one place that adds up meals: `Meal` for the pot, a portion, the portions of a day, 100 g of the finished dish and a plate; `Nutrients.sum` for a day; `Amount` keeps known, at least, traces and unknown apart; `Nutrient.all` is the one list of nutrients with units and rounding; `roundForDisplay` is the only rounding of amounts; `EnergyShares` splits the calories for the chart of a meal. Results are cases and numbers, never words. Takes any list of nutrients | Dart only |
| `lib/data/` | The store of the user's data: tables, migrations, the one way to write ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Language, look and chart write to it, `open_meal.dart` for the open meal, `recipe_store.dart` for the recipes, `folder_store.dart` for their folders, `own_food_store.dart` for the user's own foods, `product_store.dart` for scanned products, `pot_store.dart` for the cooked pots, `loose_meal.dart` for a meal that is only in memory, and `bin_store.dart` for what was deleted. `data_file.dart` and `data_file_store.dart` are the file to take along. `food.dart` is what all kinds of foods have in common. `food_uses.dart` reads how often a food is in the user's recipes. `cloud_sync.dart` with `cloud_file.dart`, `cloud_content.dart` and `cloud_state.dart` makes the files for the user's cloud and reads those of other devices, through the interface `cloud_folder.dart`; nothing uses it yet | sqflite, `lib/platform/` |
| `lib/data/basic_foods.dart`, `assets/foods/` | The basic foods, read-only and apart from the user's data: `openBasicFoods()` reads the file from the APK into memory once ([`FOOD_DATA.md`](FOOD_DATA.md#the-apps-food-file)). | `lib/domain/nutrition/` |
| `lib/data/food_catalogue.dart`, `everyday_names.dart` | The basic foods in one language: what to call each, and the search. Pages use this, not the files. Another language makes a new one | `lib/domain/food_search.dart` |
| `lib/data/open_food_facts.dart` | The only place that uses the internet: asks Open Food Facts about one barcode and reads the answer | Dart's own `HttpClient` |
| `tools/make_foods.py`, `tools/foods/` | Make that file from the original; not needed to build the app | Python 3 |
| `lib/platform/` | What needs Android itself: the folder that Android never copies, the windows to pick files, the window with the apps that can send one, the files that other apps hand over, the browser for the full privacy text, the camera that reads barcodes, and the phone's settings of this app | `MainActivity.kt`, `UserFiles.kt`, `SentFiles.kt`, `OpenedFiles.kt`, `PrivacyText.kt`, `DatabaseOfEngine.kt` |
| `android/` | The Android wrapper: app ID `de.serpentsoftware.macromamba`, for the test version `io.github.vondor.macromamba.test` (D-015); the Kotlin package has the older name, which nobody sees, manifest, launch window | Flutter's Gradle plugin |
| `test/` | Tests of the app and of the check scripts | |
| `tools/` | The checks, the build and the emulator start, the same ones CI runs | |

`tools/ci/store_check.dart` is an app of its own for the emulators of CI: it opens the foods (3 seconds at most), types into the search page (100 ms at most for the app's part of a key, [why only that](FOOD_DATA.md#how-fast-it-is)), tries the store, saves 1,000 recipes with a password and opens them again (3 seconds at most for opening), and opens and scrolls the page with 1,000 recipes of 10 foods each (1 second to open, also with all of them in 50 folders; while scrolling, the app's part of a typical frame 16 ms at most). `tools/meal-test.sh` uses the app itself there: it puts a food into a meal, kills the app and looks whether the meal is still there. `tools/restart-test.sh` ends and starts the activity while the app opens its data. `tools/update-test.sh` installs a newer test version over an older one with a weighed meal in it and compares the page of the meal. `tools/send-test.sh` sends a recipe as far as Android's window with the apps, and looks whether the file is there, whether nobody else can read it, and whether the next start deletes it. `tools/receive-test.sh` hands the app a file as a messenger does, closed, open and after Android has ended it, and looks at what it is offered for, what the page says, that nothing is saved without a yes, and that addresses at the app's own files are refused. `tools/app-on-device.sh` is what these five share.

Calculations and rules go into `lib/domain/`, and whatever needs Android itself behind a small Dart interface in `lib/platform/` ([`BUILD_PLAN.md`](BUILD_PLAN.md) section 2).

## Building a page

- **Colours, sizes and text styles** come from `lib/app/theme.dart` only. A test fails if another file names a colour or a text size, and another measures the contrast of every text and icon on the pages and the page of parts. New pages are added to it.
- **Every text is an `AppText`.** It gets smaller if a single word would not fit, so long German and Polish words are never cut off. It cannot stand in an `IntrinsicWidth` or `IntrinsicHeight`. With text larger than 130 % (`hasLargeText`) parts go one below the other, and title and buttons scroll with the page.
- **`AppPage`** is the frame of every page, **`Tappable`** what everything that can be tapped is made of. `expectNothingCutOff` and `expectTouchAreasAndNames` in `test/widgets/harness.dart` check a page at 320 x 640 with 200 % text.
- **Icons** are our own lines in `lib/widgets/app_icon.dart`. `Icon` and `Icons` need Flutter's icon font, which the app does not have (`THIRD_PARTY.md`); `tools/check-apk.sh` looks for it. Some of Flutter's own parts use it too, for example the arrow of `AppBar` and the menu for copy and paste, which has a replacement in `app_field.dart`.

- **Pages are opened and closed with `openPage` and `closePage`** (`lib/widgets/navigation.dart`), so that the second of two quick taps does nothing.
- **Whatever changes the user's data goes through `Saving.save`:** it takes one change at a time, and if the store fails the page stays as it is, with what was typed, and says so.

## The chart of a meal

`MealChartView` (`lib/widgets/meal_chart_view.dart`) shows where the calories of one portion come from, as a bar, a plate, a bowl or a snake (D-024). All four get the same `EnergyShares` and the same amounts, so another chart changes no number. The user's choice stands above all pages in `MealChartChoice`. The settings show each chart with the same widget and made-up numbers.

- **The size of a part is its share:** width in the bar, angle on the plate, area in the bowl, whose lower layers are therefore higher, length on the snake, whose head shows nothing and is neutral. Only a share below 1 % is drawn as 1 %, so that it can be seen; the spoken sentence says "less than 1 %" or the rounded share.
- **What is neither carbs, fat nor protein is a fourth part** from 10 % of the calories and 5 kcal per portion on: the stated calories minus 4, 9 and 4 kcal per gram, but at least 7 kcal per gram of alcohol and 2 of fibre, for foods whose stated calories are lower than their parts. It is called "Alcohol", with its grams, if at least 80 % of it is alcohol, otherwise "Other", without grams. Nearly every meal has some fibre: in the shipped list 5 % would give a small fourth part to 24 % of the dishes, 10 % to 7.5 %, with much cabbage, lentils or wine. Below that the shares are those of the calories from the three.
- **Names go where they fit.** They are measured in the user's language and text size. On the bar they stand on the parts, or all of them below it, for example with a small share or with none. Beside the plate and the bowl the amount goes below the name if one line is too narrow, and with large text the list goes below the picture.
- **Without shares there are words, never an empty picture alone:** one whole sentence as soon as the calories or one of the three are missing or only "at least" known, other words if there is nothing or only traces to share.
- **A screen reader** reads one sentence with the shares, then each name with its amount. The drawing says nothing.
- **Patterns** stand for the parts as well as colours: plain, dots, stripes, and crosses for the fourth. The snake in the bowl and the snake beside the app's name on the first page show no value.

## The simple view and the gym view

One switch in the settings, "I train and count exactly", stored as the setting `view`. The app starts in the simple view. `GymView.of(context)` says on every page which view is on; nothing below `lib/screens/` and `lib/widgets/` knows of it, apart from the words in `numbers.dart`. Chosen by Claude (claude-opus-5-6) in step M3.6 (D-047), open to change:

- **Another order, never another number.** Both views get the same `Nutrients` and the same `Amount`s. `test/screens/gym_data_test.dart` goes through all pages with 20 recipes, a day and two pots, in one view and then in the other, and compares the bytes of the database without its settings, the file to take along and a sent file.
- **Protein first, then the calories,** wherever a page leads with the calories: `CaloriesNumber` for the large numbers, `GymValues` and `GymBox` for the smaller ones, `AppTexts.values` for one line such as "29 g protein, 350 kcal". The screen reader hears the same order. A new page that shows calories takes one of these, and then has both views. `AppTexts.valuesPer100Grams` says "per 100 g", "per 100 ml" or both in either view (D-048).
- **What is missing has a word, also when it leads:** "Protein unknown", "At least 20 g protein", "Traces of protein". On My day the protein is "at least" as soon as an entry has calories only (`Day.wholeOf`), because nothing beside the large number says what is left out. In the weeks, protein and calories can be averages over different days; the page then gives the days of each.
- **Amounts begin with grams** (`AmountEntry.isGramsFirst`), with "+ 10", "+ 100" and "+ 500" below the field, and "Grams" is the first choice; pieces, spoons and cups stand beside it. An amount that was entered as "2 pieces" stays so until somebody types grams, so looking at it changes nothing.
- **The page of the meal** lists grams at the right, protein and calories below the name, and has the comparison of 1, 2 or 3 meals a day one tap away.
- **The same in both views** are the lists of all nutrients and the pages about one of them, the form of an own food and the check of a package, sending and the file, "just a number", the examples of the charts, and the bars of the weeks, which show calories by the maintainer's rule (D-045). The chart shows where the calories come from in both.

## Metric and US units

One setting, "Units", stored as `units`. Metric is the default, whatever the phone speaks. Chosen by Claude (claude-opus-5-6) in step M3.8 (D-052), open to change:

- **Nothing below `lib/l10n/` and the fields knows of it.** Meals, recipes, files and stores have grams. `lib/domain/units.dart` holds all factors, steps and roundings and nothing else converts.
- **Texts:** `TextsInUnits` gives every page `AppTexts` that know the chosen units, so `enteredGrams`, `listedAmount` and the others in `numbers.dart` and `weights.dart` write the right ones, and a page needs no question about it. **A new page takes one of these for each weight of food, never `texts.grams` directly;** that one is for nutrients and for "per 100 g".
- **Fields:** `GramsInput` and `NumberField(isWeight: true)` show and take the chosen units and give the page grams (`TypedText`). They keep the exact grams beside the text until somebody types, so opening and closing changes nothing, and they turn a typed number over if the setting changes while the page is open.
- **Cups and spoons:** the store knows the metric ones only. `Units.storedCount` makes 0.946 of 1 US cup, and `shownCount` takes the plainest number that would be stored like this. The grams come from the exact size. A recipe for other portions has the same grams in both; only somebody who has chosen US units gets 16 cups out of 8, and with metric units nothing is taken for a US cup.
- **What stands in the field counts:** a step begins at the number that is seen, so each press changes it, and the ounces that stand there for a whole pot mean all of it (`WeightUnit.partOf`).
- **Limits hold for what is stored:** a US cup may weigh a little less than the metric one (`Units.mostGramsOfOne`), so that every own weight fits into the file.
- **Spoken names:** `AppTexts.spoken` turns "1 lb 4 oz" into "1 pound 4 ounces". `AppText`, rows, buttons and fields do it by themselves.
- **Somebody's body, on the pages about a target (M5.6):** `BodyWeightField` and `FeetAndInches` give the page kilograms and centimetres, and the exact ones from before as long as the same number stands there. `target_texts.dart` writes weights and heights (`bodyWeight`, `ourWeight`, `height`). A limit in US units is the nearest whole pound or inch that is itself taken (`Units.bodyWeightFrom`, `bodyWeightUpTo`, `heightFrom`, `heightUpTo`). The target is counted in metric, so it is the same in both. What a page shows for today's weight counts as today's (`Units.orToday`), because rounded to pounds it may be a few grams more, also when the units have been changed since. A suggested slim weight that is today's is shown as it was typed, although protein is counted for whole kg; `test/l10n/target_limits_test.dart` types in every weight that the pages show.
- `test/screens/gym_data_test.dart` switches 10 times, goes through all pages in both, and compares the bytes of the database without its settings, the file to take along and a sent file.

## The unfinished meal

There is one open meal at most: the recipe of the kind `draft` that is not in the bin and has no `origin_id`. (With one, it holds the changes of a [saved recipe](#saved-recipes).) **Every change is stored at once, each in one transaction** (`OpenMealStore`), and the screen shows it only then. So an app that is killed loses at most what is being typed. Only the number of portions counts before it is stored, so that quick taps add up. `Cooking` runs its changes strictly one after the other, and each takes the meal that is open when it starts. While a change is being stored, its page cannot be left.

Chosen by Claude (claude-opus-5-6) in step M2.8, open to change:

- **A new meal has 1 portion (D-018).** A guess such as 4 would give a wrong number that nobody notices; with 1 the page says "the whole pot".
- **Beginning something new puts the open meal into the bin (D-019).** The first page and the page of the new meal offer the way back. It leads to the unfinished meal that went to the bin last and still has foods or a note in it, read from the store, so it is there after a restart too, and an empty meal neither hides nor replaces it. Older ones wait in [the bin](#the-bin). The page that searches the first food of the new meal says this before.
- **A changed amount is kept when the page is left with back,** if it is a possible one. Only if it could not be stored, which the page then says, does the next back leave without it.
- **The big number is one portion, the list is the whole pot.** The heading of the list says so and has the calories of the pot.
- **What was taken out stays in its place in the list, with "Put it back",** until the page is left. A message that disappears after some seconds is too fast for some and would cover the button.
- **An ingredient has at least 0.001 g;** there is no upper limit but that of the number field, and no comment on large amounts.
- **Names follow the app's language** as long as the food file has the food; otherwise the stored name is shown.

## Saved recipes

`RecipeStore` writes them, `Recipes` holds the list. Chosen by Claude (claude-opus-5-6) in step M3.3 (D-022), open to change:

- **Saving turns the open meal into the recipe:** the same row, now of the kind `saved` and with a name. Nothing is copied or calculated anew, so the numbers stay the same, and no meal is open afterwards.
- **A recipe is changed in a copy,** a `draft` whose `origin_id` is the recipe, on the page of the meal. Every change is stored there at once. "Save" and "Keep them" let the recipe take it over in one transaction, which writes only the ingredients that differ; "Forget them" puts the copy into the bin. Leaving without a difference asks nothing. A food that was put in again with other values per 100 g is a difference too, although the finished weight still counts then. After a kill the list and the page of the recipe say that there are changes, and "Go on changing it" leads back to them.
- **The open meal in Cook is never touched by it.** "New recipe" is the same as beginning a meal in Cook and goes on there.
- **A copy is a recipe of its own at once,** with "(copy)" behind the name. Changes that nobody has kept yet are not in it.
- **Names need not differ.** Without a name, a recipe is called after its first food and the number of others; the page says so before.
- **The list reads names first and calories in blocks** of 60, shortly before their rows come into sight. A row without them yet says nothing, never 0. The number of portions is read with them, never taken from the list, which may be older. If they cannot be read, the page says so with "Try again" and asks for none until then. A recipe with unknown values says "unknown" or "at least".
- **An emptied recipe cannot be kept,** because it would have no numbers. Forget the changes or go on.

### The note of a recipe

`note_page.dart`, stored as [`DATA_FORMAT.md`](DATA_FORMAT.md#the-note-of-a-recipe) says. Chosen by Claude (claude-opus-5-6) in step M3.12 (D-053), open to change:

- **On the page of a recipe** the note stands below the ingredients: up to 15 lines as a whole, of a longer one the first 12 and "Read the whole note", which opens a page with nothing else on it. Until the app is closed, that page opens where it was left. Lines are counted as they stand on this phone in its text size.
- **"Change the note"** opens the field alone, with "Save", because nothing else is to be done. It is the changed copy of the recipe all the same: going back asks "Keep your changes?". If other changes were begun before, the page with them lies below, so that nothing is saved without a word.
- **`WriteNotePage` stores while somebody types,** every half second, when the app goes out of sight and when the page closes. While the page itself stores on its way out, the field takes no letters. If that fails, it says so, and "Don't save" leaves.
- **More than fits is refused as a whole.** Half of a pasted recipe would look like a whole one.
- **A screen reader reads it paragraph by paragraph** (`NoteText`).
- **A meal with a note counts, also without foods:** the first page leads to it and the bin shows it, with the beginning of the note.
- **Its numbers are text.** For another number of portions the page says that they stay as written.
- **The search does not look into notes.** The list has only the names in memory. Reading up to 10,000 characters of each recipe for it, and showing where a word was found, is a step of its own.

## Pieces, spoons and cups

What is stored is in [`DATA_FORMAT.md`](DATA_FORMAT.md#amounts-as-entered). `KitchenWeights` is our list, `UnitWeights` puts the user's own weights before it, `AmountEntry` knows what was chosen and typed, and `AmountInput` shows it on the Amount page and on that of an ingredient. Chosen by Claude (claude-opus-5-6) in step M3.2 (D-034), open to change:

- **The page opens as the food was entered last.** A food that is new opens with an empty field for the grams and the keyboard, as before, if more than half of the last five foods were weighed; otherwise with 1 of the unit that a home cook would most likely take. So whoever weighs taps "Grams" once, for the first food, and a home cook needs no typing at all.
- **The likeliest unit** is the first of these that the food has: piece, can, slice, clove, cup, tablespoon, teaspoon, pack. What can be counted comes first; a whole pack rarely goes into a pot. The cup counts only for a food without a teaspoon: rice and milk are taken by the cup, flour and oil by the spoon. Where this is silly for a food, `first` in our list names another unit (`KitchenWeights.firstOf`): sugar opens with a tablespoon, not with a cube. A copy opens as its food.
- **What one of it is** stands below its weight: "Level, 15 ml", "250 ml", or a `SizeNote` such as "Whole, without peel". What is weighed ("without peel") holds for the user's own weight too; the size we have in mind ("small, such as a pita") does not. The grams of the whole amount stand beside the calories: "2 pieces = 160 g", for a single one only "80 g".
- **Grams typed as pieces:** `isMeantAsGrams` knows the limit, 20 spoons or cloves, or 20 of anything else that weigh more than 2 kg together. It is our own choice: 20 potatoes for guests are no slip, 160 onions are. The page then asks "Did you mean 160 g?" with a link that takes them. The number counts all the same, and a stored one is not asked about again.
- **Only what somebody chose counts as weighed:** foods that have another unit than grams, put in by hand. A food put in by hand is the only one in its change; a copied recipe or a file brings several. Entries from before the units existed don't count either, told by their date alone (`_firstUnits` in `lib/data/food_uses.dart`), for no column says it. Grams entered later with a version that is still the old one do count.
- **A food without weights has only the field for the grams,** and one quiet button to give it some.
- **"1 tablespoon = 13.5 g" stands below the number, with who says so:** the USDA, our own estimate, the user, or "as when you put it in". The last one is for an ingredient whose weight is another one by now: it goes on with its own, or one more onion would change the others.
- **Another weight for one piece or spoon counts from now on for this food,** and is stored only by the button. "Back" on the page of an ingredient keeps a new amount, which is for this pot alone; if a weight was typed, it asks first ("Go on typing" or "Don't save"). The Amount page asks for a weight too.
- **Choosing a unit changes no amount that is there already.** The field shows the same amount in that unit (150 g of onion are 1.875 pieces, with "about 1.9 pieces = 150 g" beside the values); only typing, plus and minus make it another one. What was typed goes along to the next unit. "Back" keeps a new amount but not a mere look; the button also takes the unit, if so many of it are exactly the amount, and otherwise leaves the amount as it was entered. This holds in the pot, in a recipe, for a logged food (`AmountEntry`), and for a logged dish between portions and a weighed plate, where both can be known (`EatenPage`). `ScaledIngredientPage` does the same; its button names what it takes. **Something new** (`AmountEntry.isNew`) begins with 1 of the chosen unit, so adding a food in pieces takes no tap more; nothing is there yet that could be lost. The button stores the weight of the chosen unit only.
- **The way back to our weight** is a link below the user's own, such as "Back to 80 g", on both pages. It too counts only once it is saved.
- **The weight and the ingredient are stored one after the other.** If the second fails, the page says so and stays; the weight is there then, and trying again is harmless.
- **Own weights** stand on `UnitWeightsPage`, which the page about a food, the form of an own food and the quiet button open. Its fields hold only the user's own; ours show in grey behind an empty one, also behind one that the user has just emptied, so that saving never makes them the user's. An own food has to be saved before it can get weights.
- **If the own weights can't be read,** every page with weights says so and tries again, by itself when it is opened or with "Try again". Until then no weight can be changed: `UnitWeights.set` refuses it, so that none is written over unseen.
- **A copy of an own food gets that food's own weights** and points to the basic food at the end of all copies, so that it keeps its units when the food it was made of is erased. A later change of one no longer changes the other.
- **The page of the meal shows what was entered, without the grams,** as in the approved pictures; the grams are one tap away. In the [gym view](#the-simple-view-and-the-gym-view) it shows the grams.
- **For the first half second after a page has opened, its buttons do nothing** (`Haste`): the second tap of a double tap on a food in the search would otherwise put it in the pot.

## Several days

A pot for a week is the same meal with `recipe.meals_per_day` beside the portions; the days are the portions divided by it (D-026). Without it nothing on the pages is different from a meal for one day, apart from one button. Chosen by Claude (claude-opus-5-6) in step M3.5, open to change:

- **`days_page.dart` asks for days and meals a day, `compare_page.dart` shows the same pot in other numbers.** Both change the meal only with their button, in one transaction (`Cooking.setDivision`); with another number, the page for the days asks first whether to [cook more](#more-or-less-of-a-recipe). Comparing opens from the page for the days, with the numbers that stand there, so the page of the meal has no second new button.
- **Per day is calculated from the whole pot** (`Meal.perDay`), never from the rounded portion: 1,049 kcal, not 3 x 350. "At least", traces and unknown stay what they are.
- **Portions and meals a day are always written together** (`divisionColumns`). A number of portions chosen without days, with plus and minus or as "10 portions" while comparing for 7 days, ends "for several days"; otherwise the days would be wrong.
- **Never a wrong number of days.** If the stored portions make no whole number of days, which only another device or version can cause, the page says "not a whole number of days" instead of rounding; per day still holds. More meals a day than portions count as none, because a day would have more than the pot.
- **"Not for several days" keeps the number of portions.** It is there to be seen and changed beside plus and minus.
- **The page for the days begins with what the meal has,** one portion a day and at least 2 days, not with a guess such as 7 and 3. Those portions can just as well be plates for a family, which the app cannot know, so the page says first that it counts for one person and that otherwise each plate is a meal; any other beginning would change the number.
- **A pot that makes no whole number of days** opens with the days that are full, and the page says so and that the pot stays as it is until the button.
- **A wrong number is never dropped silently.** `CountStepper` shows the number that counts again when the field is left, and says what was not taken and why. A number that is compared already is not added again; the page says so instead.
- **A saved recipe shows its days without the pencil,** because a recipe is changed only in its copy (D-022). The days are one of the changes the app asks about.

## More or less of a recipe

D-041. The page of a recipe has the line "Portions". `scaled_pages.dart` holds the pages behind it.

- **Every number comes from the stored recipe.** `OpenMeal.scaledTo` works out all amounts from it for each number of portions, never from the ones shown before. Weights go to a thousandth of a gram, pieces and spoons to a thousandth of one, in the unit they were entered in; more than 99,999 of a unit are said in grams. `fractionOf` turns a number with three decimals back into the fraction it was rounded from, so thirds add up. `simpleAmount` and `listedAmount` in `numbers.dart` only change what is shown. The recipe's own number of portions gives the recipe itself.
- **Looking stores nothing.** The number and the amounts the user changed are state of `recipe_page.dart`. A changed amount belongs to one number of portions; another number starts from the recipe again. When the recipe itself changes, both are gone; whoever leaves with a changed amount is asked first (`LeaveScaledPage`).
- **What becomes of it:** "I cooked it" gives the scaled meal to the page for a pot. "Save" makes a new recipe (`RecipeStore.saveScaled`) or replaces the old one (`RecipeStore.replace`), which then lies in the bin as a copy, written in the same transaction. Both refuse if the stored recipe is no longer the one that was looked at.
- **The finished weight** was that of another amount and is left out.
- **For several days:** if the number differs from the meal's, `MoreOrDividePage` asks whether to cook more (`Cooking.cookFor`) or only to divide (`Cooking.setDivision`). `Cooking` remembers the meal before the first `cookFor`, so going from one number to the next does not add up rounded amounts there either.
- **21 spoons are no typing mistake** in a meal for 21: `isNewlyMeantAsGrams` keeps quiet for up to twice an amount that is small for each portion, on both pages for an ingredient.

## Cooked pots

`PotStore` writes them, `Pots` holds them for all pages. The rows and the formula: [`DATA_FORMAT.md`](DATA_FORMAT.md#what-is-left-in-a-pot). Chosen by Claude (claude-opus-5-6) in step M5.1 (D-032), open to change:

- **A pot is a copy of the recipe at the moment of cooking,** also of the parts this version does not know. No change of a recipe or food reaches it. An unfinished meal becomes a recipe first: the switch "I cooked this now" on the page for the name writes both in one transaction.
- **"Amounts just for this pot"** opens the page of the meal with a `LooseMealStore`, a meal in memory only. It is stored with "Count what's left", and gone if the app is closed before.
- **Portions are whole thousandths** (`Portions`), so halves add up exactly. What is shown is never below 0.
- **Something eaten also becomes a day entry in the same transaction,** which [the day](#the-day) shows. The question before deleting a pot says that what was eaten stays saved.
- **"I ate one" acts at once, and "Undo" takes the place of the pot's grey text.** A second tap within half a second does nothing; a later one counts, and both can be taken back one after the other. The page behind "Other" has "Undo the last change" for as long as the pot is there.
- **A quick second tap never changes something on the page that comes under the finger.** `Haste` (`lib/screens/saving.dart`) begins half a second whenever a page with `Saving` or a `CountStepper` comes to the front, by opening or because the one above it closed. Each button that stores something there asks `isHasty` first.
- **A number set under "Or set what's left" is never dropped without a word.** The button says what it saves, such as "Save: 9 left"; going back or tapping one of the rows that act at once asks first. Plus and minus stop at the stored number, so 13.5 can be reached again.
- **If the pots can't be read after a change, their boxes are gone until "Try again" worked.** The old number would invite people to count the same portion twice.
- **Taking more than is left is asked once.** The answers are to count it anyway, because it was eaten and the count was wrong, or only what was left.
- **Where it opens:** after cooking, from a row on Cook and one on My day while something is left, and from a row in More while there is any pot. There is no tab for it, because it would be empty for most people.
- **A tap on one pot never moves the button of another,** or the next tap would take from the wrong pot. What changes in a pot stands in a `SteadyPlace`, which is as high as the highest text it showed or may show next; the button of an emptied pot leaves its place empty. That something could not be stored is said at the bottom edge of the page (`AppPage.notice`). A page that gets shorter keeps its height until it is left (`KeptHeight`), because one that is scrolled down would jump. `test/screens/steady_buttons_test.dart` looks at the places on the screen after every tap.
- **An emptied pot stays in its place until the page is left,** then it is behind "Show 1 empty pot".
- **The day of cooking** can be any of the last 14.
- **"Enough for 3 days"** counts whole days only, and is there only if the recipe says how many meals a day.

## The day

`DayStore` reads the entries of one calendar day, `ShownDay` holds those of the day that is open, today or an earlier one, and `DayPage` is the tab My day. `DayStore` also writes entries, apart from new portions of a pot, which come from `PotStore`. Chosen by Claude (claude-opus-5-6) in step M5.2 (D-037), open to change:

- **The day belongs to where something was logged.** `day_entry` holds the calendar day and the time as the phone showed them, and `DayStore` compares the text. No moment is converted, so neither a trip nor a changed clock moves an entry. On the day the clock goes back, 2:30 can be there twice.
- **"Today" is asked anew** at midnight, when the app comes back to the front, and otherwise each minute, because the clock or the time zone can change under an open page. The store is read only if the day is another one. The page is then empty, and says that other days stay saved. An earlier day that is open stays open; only its name changes.
- **What was eaten is computed in `eatenOf`** from the copy in the entry; the sum is `Nutrients.sum`, so a missing value makes it "at least". A day without entries has no sum, not 0.
- **One entry that can't be read, and the page says that it can't read the day.** Leaving it out would show a wrong day as a true one. The same holds if reading fails after "I ate one": the old sum is gone until "Try again" worked. The pots are read on their own and stay.
- **The box with the numbers** is the one of a portion (`ValuesBox`), with the user's chart. There is no comparison with a day's needs, as in the picture. If an entry has only calories, the chart is drawn from the others.
- **Nothing asks anybody to log.** No other page mentions the tab, and the empty day begins with the sentence that whoever only calculates never needs it.

### Earlier days

Step M5.4 (D-045), open to change:

- **An earlier day is the same page** with another title, "Add to this day" in place of "I ate something", and "Today" beside it. The arrows at the top are one tap to the day before. They stay where they are, whatever the day is called (`AppPage.tools`), and are not held up by `Haste`, so three quick taps go back three days. What stands below them is.
- **Every way leads back to today:** "Today", the tab, the phone's own back, a new start. No day to come can be chosen, and none can be opened: `ShownDay.open` takes one for today, also when a trip or the clock has made it one. The exception is a day on which something was logged while the phone's clock was ahead: the weeks and the month lead there, so that it can be moved or removed ("When" begins with today then). Nothing new is logged there.
- **Days are counted on the calendar** (`lib/domain/calendar.dart`), never in steps of 24 hours, and never as a moment of the phone's time zone: in some places a day has no midnight.
- **The day goes along through the pages of M5.3** as `ShownDay.timeFor`. "Again" takes the time of last time (`Eaten.lastTime`), everything else 12:00, and the line "When" says so. On the page for the time the day is the first line. A time later than now is not lost on today, only held back.
- **If the entry is on another day than the open one,** the line at the bottom names that day ("Added: Lasagne (Yesterday)").
- **A portion can be moved to a day before its pot was cooked.** The page says so in one line and stores it: only the user knows which of the two is wrong.
- **A pot that somebody has counted as empty** is still offered for days before that count (`Eating.isInReach`), as a forgotten portion of then is gone from it already.
- **A pot is offered only for days on which it was cooked already;** for earlier ones its recipe is offered instead. On an earlier day all such pots stand in the list, as the page of all pots takes something out now.
- **A portion of a day before the last count** changes nothing in the pot ([`DATA_FORMAT.md`](DATA_FORMAT.md#what-is-left-in-a-pot)), so there is neither the question for the rest of the pot nor the one whether it is back in there.
- **"Go to a day"** (`MonthPage`), behind the calendar sign of the weeks, has a dot, spoken as "something is logged", where there are entries. Where seven columns of 48 dp have no room, and with large text, the days are rows, the last one first.

### The last weeks

Step M5.10 (D-045), open to change. `WeeksPage` stands behind the sign with bars on My day; `Week` (`lib/data/week.dart`) says what can be said about seven days.

- **Nothing is stored for it.** Every number is added up from the entries, by the same `Day` as the page of that day, so a bar and the page can't disagree. A year with 20 entries a day takes about a quarter of a second to read on a computer; the page reads nine weeks, about 40 ms there.
- **What counts in an average** (`averageOf`): days that are over and on which the number is completely known, for each number on its own. The page says over how many days it is, which days are left out and why. If there is no complete day, it is "at least", over all finished days with entries. A meal with calories only (`Day.wholeOf`) leaves its day out of carbs, fat and protein.
- **Unknown is never 0.** A day without entries has a dash and no bar, is read out as "nothing logged" and counts nowhere. A day with something unknown has a striped end on the bar of what is known, a day without any known value only stripes and a question mark. Today is an outline and is read out "so far". A day that can't be read gives its week no average.
- **The bars** (`calorie_bars.dart`) begin at 0, and each day has its place, whether there is something or not. The scale ends at 3,000 kcal in every week, or at the next full thousand, so that weeks can be compared. All have one colour, whatever the number, and differ by shape. The striped end is always as long: nobody knows how much is missing.
- **Days to come with entries,** logged while the clock was ahead, stand in a list of their own with the reason. They count neither for today nor for an average.
- **No word and no colour judges a number,** and nothing counts days in a row.
- **Weeks begin on Monday** in every language: that is so in Germany, Poland and Great Britain, and the app has no setting for a region.
- **Columns where each has 48 dp,** which is from 360 dp on; otherwise, and with large text, rows, without the days to come.
- **The way back from a day leads to its week** (`ShownDay.isFromWeeks`). The tab My day and "Today" end that.
- **A tap on a week in the list shows it at the top** and holds up the next tap (`Haste`); the arrows don't, as they stay in their place.

## Logging what was eaten

`Eating` writes entries, corrects them and knows what was eaten before; `EatingPages` opens the pages; `Eaten` is an entry before it has a day, with the copy of the whole. Chosen by Claude (claude-opus-5-6) in step M5.3 (D-038), open to change:

- **Few taps are the yardstick,** counted from My day and back to it in `test/screens/eating_test.dart`: 2 for something eaten before, 3 if it is behind "Show more", 2 from a pot, 4 for a portion of a recipe, 4 or 5 for a new food, 4 for a guessed number. From a package (`day_scan_test.dart`, scanning itself is no tap): 4 for a new one, 3 for a known one, and 4 if a known one is counted in pieces for the first time.
- **What was eaten before comes from the entries** (`DayStore.readAgain`, `likeliestAgain`), at most 200 things. It needs no recipe or food that is still there, because each entry holds a copy; an own food or a saved recipe that is there gives its values of now. A product that the user has corrected is offered as the own food that came of it, the same one that a scan finds, and both are one thing. If the correction lies in the bin, it is the product again, or the next correction, also for what was logged with the deleted one. So `Eating` reads it again whenever one of them was changed, deleted or brought back (`sourcesChanged`), and offers nothing until that is done. Otherwise the lists stay as they were when their page opened, so nothing moves under the finger.
- **A row logs only with its button.** The name leads to the same page as for something new, with the last amount, to change it.
- **Every amount is worked out from the stored whole** (`Eaten.inPortions`, `weighed`, `inGrams`), never from what a page shows. The copy is stored as it was read, also the parts that this version does not know.
- **`SearchPage` and `AmountPage` serve both** the pot and the day. For the day the search also leads to "just a number", with the name that was typed, and the amount has a time (`EatenAt`).
- **A number has calories only** (`Day.numbers`). `Day.total` adds it to the calories, and leaves it out of everything else instead of calling all of that "at least"; the page says so.
- **A portion from a pot has two rows.** Correcting it marks its `pot_change` as deleted and writes a new one, in the same transaction, as no change of a pot is written over. If the pot is gone, only the entry changes.
- **"Undo" is the notice at the bottom edge of My day** (`Eating.news`), for adding and removing. It moves nothing, and goes when another page or tab is opened or a new day begins. If it could not be stored, the reason stands above it and the button stays.
- **"Scan a package"** stands on the first page and in the search for a single food (`openEatPackage`, `openEatFood`). Both go through `ScanPages.open` and end at the amount for the day, never in the open meal.

## Own foods

`OwnFoodStore` writes them, `OwnFoods` holds all of them in memory, also for the search, and `OwnFoodPages` opens the pages. Chosen by Claude (claude-opus-5-6) in step M4.3 (D-025), open to change:

- **Adding one never leads away from the meal.** The search always offers "Add it yourself" and takes over the typed word as the name, without an amount such as "250 g"; after saving comes the page for the amount.
- **An empty field is unknown.** A field that nobody touched keeps the exact stored value, also traces and "at least"; values without a field (vitamins, minerals) stay too, and the form says so. Traces and "at least" stand in the field as words. A copy shows its numbers with as many decimals as a package.
- **The fields stand in the order of the label in the EU:** calories, fat, (saturated fat), carbs, (sugar), (fibre), protein, (salt); otherwise people swap fat and carbs. Those in brackets open in their places and stay open for the next food until the app is closed (`OwnFoods.showsMoreFields`).
- **What packages write beside a number** is read by `LabelNumber`: of "1427 kJ / 341 kcal" the kcal count, "1427 kJ" can be converted, and "<0.5" is for the user to decide.
- **A food without calories** has a row that leads back to its form, on the page of its amount and of the ingredient.
- **A copy that is stored but could not take its place in the pot** waits on the ingredient page, which says so; the next "Save" there tries again with the same copy.
- **Odd numbers are asked about once** (`checkLabel`) and then taken as typed. Changing only the name asks nothing. Where "Save" was on the form, the question has no button that saves, so a second quick tap does no harm.
- **A change writes the food and every ingredient made of it in one transaction** (`copyFoodInto`, which is no edit of the recipe). Pages that hold a copy, the open meal and the recipe being changed, follow through `OwnFoods.addFollower` before the page of the food closes. The question before that names the recipes; a recipe with changes begun counts once.
- **A deleted food** is in no list and no search. Meals and recipes have their own copy of name and values, and the page about it there says that it is not among the user's foods: it was deleted, or a file brought only the recipe. The app can't tell which. "Undo" stands in its place in My foods until that page is left; after that it can be brought back from [the bin](#the-bin). It can be deleted only from My foods in More, not while picking a food.
- **"Changed by you"** is not stored: the page compares the copy with the food it came from. A copy of a basic food shows the credit of the food file.
- **Own foods that can't be read** don't stop the search; it says that they are missing.

## Scanning a package

`ScanPages.open` takes the page it starts from and what to do with the food, so the day uses it as a meal does. Chosen by Claude (claude-opus-5-6) in steps M4.1 and M4.2 (D-039), open to change:

- **A food that is there already needs no internet and no second yes:** `OwnFoods.withBarcode` looks among the user's own foods first, then among the products.
- **The camera is a widget behind the type `BarcodeCamera`.** It is built only while its page is in front, and the package turns it off when the app goes to the background. Tests have one without a camera. After a "no", Android is asked again only when the user comes back from the phone's settings.
- **The lookup page takes the place of the page with the camera,** which would otherwise read the same package again on the way back. The page with the typed number stays below, to correct it.
- **Only what is printed on the package counts:** the values per 100 g or 100 ml "as sold" that the list has from the maker or the package. The list's own mixture (`aggregated_set`) also has estimates and values worked out from a portion, so it is not used. The list also adds `value_computed` to a value, such as calories worked out from fat, carbohydrates and protein; the app takes it only for salt, worked out from the sodium on the package. If kcal and kJ, or salt and sodium, contradict each other (by more than 10 %, and 5 kcal or 0.1 g of salt), the page warns as for other odd numbers.
- **`ListedProduct` is an answer, `Product` a row.** One becomes the other only with "Yes, that's right". "Correct it" makes an own food with the same barcode, which takes the product's place in the search, in My foods, for the next scan and, in the same transaction, in every meal and recipe that has the product (`OwnFoodStore.add` with `takesPlace`). As with a changed own food, the page asks before that; "Save as a new food" makes one beside the product, without the barcode. Cooked pots and days keep what they had.
- **After a correction was deleted, the product counts again** for the package, without the changes, and the question before says so; what was made of the correction keeps its copy. If a product is put into a recipe then and the correction comes back from the bin, that recipe keeps the product. **If the package was corrected anew in the meantime, the old correction comes back without the barcode** (`OwnFoodStore.bringBack`): a scan finds one food only, and that stays the newer one.
- **100 ml are taken as 100 g.** For which of them the values are is stored since version 3 of the store ([`DATA_FORMAT.md`](DATA_FORMAT.md#per-100-g-or-per-100-ml), D-048), and every page says it: "45 kcal per 100 ml". The page about a drink and the form say that the app counts 100 ml as 100 g. **If nobody has said it,** because the package was stored before, the pages say "100 g or 100 ml". When such a package is scanned again, `PerQuestionPage` asks for the word on the package; nothing is looked up for that, and "I don't know" goes on without it. The form of an own food has the two to pick from, except for a copy of a basic food.
- **For the day there is one more way on:** with `onJustNumber`, each answer that is no help also offers "Just guess the calories". A meal needs a food, so nothing speaks of a guess there.
- **What is sent stands above the picture of the camera** and above the field for the number, so that it is in sight before anything is sent, also with large text. Tries without a connection don't count towards the 15 a minute.
- **The credit** stands on the page that asks and on the page about the food, also after a correction.

## Folders

The rules of the store are in [`DATA_FORMAT.md`](DATA_FORMAT.md#folders), chosen by Claude (claude-opus-5-6) in step M3.10 (D-042), open to change:

- **`FolderStore`** makes, renames, deletes, brings back and lists folders, and moves any number of recipes at once, all of them or none.
- **`Recipes.inFolder`** gives the recipes of one folder, or those in none; `Recipes.find` searches all. `ListedRecipe.folderId` is empty if the folder is not there, so no page has to ask.

The pages (`folder_page.dart`, `folder_choice_pages.dart`), chosen by Claude (claude-opus-5-6) in step M3.11 (D-043), open to change:

- **The tab Recipes** shows the folders first and then the recipes in none. A recipe in a folder stands only there and in the search, which looks into every folder and says "In Baking" before the calories. Folders whose name fits stand above what it finds. Without folders only the three dots are new, and without recipes they are not there either.
- **A folder is made on the way,** when recipes are moved: `PickRecipesPage` ticks them, `WhichFolderPage` asks where to, `FolderNamePage` makes a new one. The ticks belong to the page, not to what the search shows; "Also picked" names those out of sight.
- **One name, one folder:** `Recipes.folderNamed` compares as the file does. A new folder with the name of another puts the recipes into that one and says so before; renaming to such a name is refused. Only bringing one back from the bin can still make two.
- **A meal begun with "+" in a folder** is put there when its first food is stored (`OpenMealStore.start`), so a closed app forgets nothing. The page Save reads the folder anew: it may have another name by then, or be gone, and then the recipe is in none.
- **The way back leads to the folder** a recipe was opened from, also after it was deleted or copied (`FolderPage.name`), and to the folder a new recipe was saved into (`openTwoAfterFirst`).
- **Buttons below a list that can be long** stay in sight with large text (`AppPage.isFootPinned`), at most half as high as the page.
- **All other lists of recipes** show all of them and say nothing of folders.

## The bin

`BinStore` reads and empties it, and each thing is brought back by the store it belongs to. When things are erased and what is left of them is in [`DATA_FORMAT.md`](DATA_FORMAT.md#what-is-erased-and-when). Chosen by Claude (claude-opus-5-6) in step M3.4 (D-031), open to change:

- **Recipes, folders, own foods, cooked pots and unfinished meals** stand in one list, last deleted first, each with the days it has left. "Gone soon" means that its time is over and it goes at a next start.
- **What was brought back keeps its place** and says where it is now, until the page is left, so nothing jumps under the finger.
- **Something comes back under its old name,** also if another one has that name now, because names need not differ anywhere else either.
- **A recipe takes changes that nobody has kept yet along** into the bin and back. The question before says so. Changes forgotten earlier stay forgotten.
- **An unfinished meal changes places with the open one,** and its row says that before. There is never more than one open meal.
- **The question before emptying says how many things go.** "Keep everything" stands where "Empty the bin now" was, so a second quick tap does no harm.
- **For half a second** after something was brought back, and whenever the bin or the question whether to delete a recipe or food has come to the front, the page ignores a tap that would bring back or delete (`Saving.beginHasty`): something else stands under the finger then.
- **After a recipe was deleted** a notice says where it is. It has no "Undo": the way back is the bin.

## The file to take along

What is in it and how it is read: [`DATA_FORMAT.md`](DATA_FORMAT.md#the-file-to-take-along). `DataFilePages` has the pages, `DataMoving` what they do, `lib/platform/user_files.dart` and `UserFiles.kt` the windows of Android. Chosen by Claude (claude-opus-5-6) in the early part of steps M4.6 and M4.7 (D-029), open to change:

- **Everything is ready before the window opens,** because Android makes the empty file as soon as a place is picked.
- **"Saved" is said only when all is written:** the app waits until the disk has the bytes and compares the size where there is one. After a failure it deletes its unfinished file; if that does not work, the page says not to use it. If the user had picked a file that was there already, the page says that its content is lost.
- **Android may close the app behind the window.** The answer is then kept in `UserFiles`, and the home page fetches it at the start and goes on where the user was.
- **A password is optional** (M4.8, [form of the file](DATA_FORMAT.md#with-a-password)). The pages are in `lib/screens/file_password_pages.dart`. The password is kept by the page until the file is written, also after a failed try, so that a second one never writes an open file. If Android closes the app behind the window, the request code still says that the file was to have a password: the page asks for it again. Without an answer it writes nothing, and the next "Save the file" asks again, on whatever page (`owesPassword`), until a file is saved with a password or the user says "No password". Only closing the app ends that; the row then says plainly that no password is set. The password can't be changed while a file is being saved, and whether a file has one is read from the finished file's `PreparedFile`, never from the page.
- **Any type of file can be picked,** because many places don't know the type of a JSON file and would show it in grey.
- **Reading, writing and checking** happen away from the main thread, so the pages stay alive.
- **Scanned products are in the file since step M3.10** (D-042), with their source and licence, and the pages count them. What the phone knows of a package stays, and the page says so if the file differs. Files made before that have no products; the page about such a file says so if a recipe in it has one.
- **Cooked pots and days are in it too** (D-048) and counted, for whoever has some. The page "Get data" says before the yes that what was eaten goes to the days it belongs to and that portions taken on either phone count. Afterwards it says what stayed as it was: entries that are different in the file, and what was removed on this phone. A whole file that is opened with a tap in another app says at the very top, before "Add it", that it is everything saved on a phone, and counts what is in it.
- **Folders are in it too** and counted, for whoever has some. A file with nothing but folders is not empty. The pages say that a recipe that is here already stays where it is, in its folder or without one.

## Sending recipes

What is in the file: [`DATA_FORMAT.md`](DATA_FORMAT.md#a-file-for-somebody-else). `Sending` makes it, `SendPage` shows it, `SentFiles.kt` hands it over. Chosen by Claude (claude-opus-5-6) in step M4.4 (D-044), open to change:

- **The page is read out of the finished file,** by the code that reads a file on the other phone. So it can't promise anything else than what is sent.
- **Only the bytes that were shown are sent.** After the tap on "Pick a messenger" the file is made once more and compared. If a recipe has changed or is gone, the page shows the new content and says so, and nothing is sent.
- **"Sent" is never said.** Android does not tell whether the user picked an app or closed the window. The page stays as it was.
- **The other app reads through `SentFileProvider`,** a `FileProvider` of `androidx.core` with nothing of its own. It is not exported, gives read access to the one address in the message, and `res/xml/sent_files.xml` names only the folder `sent` in the cache. Its name begins with the app's id, since the test version and the release can be on one phone. `tools/check-apk.sh` looks for all of this in the built APK. It needs no permission.
- **Each file lies in a folder of its own with a random name,** so that a second one with the same name does not change what another app is still reading.
- **Files older than a day are deleted when the app starts,** newer ones stay: a messenger may read the file only when the message goes out, also after this app was opened again.
- **One window at a time.** Until the user is back, the page can't be left and a second tap does nothing.

## Receiving recipes

What is done with the file: [`DATA_FORMAT.md`](DATA_FORMAT.md#a-file-from-somebody-else). `OpenedFiles.kt` takes the address from Android, `HomePage` asks for it, `Receiving` reads the file and `ReceivePage` shows it. Chosen by Claude (claude-opus-5-6) in step M4.5 (D-046), open to change:

- **There is one activity** (`singleTask`). Two would each have their own Dart code with its own idea of what is stored. A file that comes while the app is open arrives in `onNewIntent`. Flutter's deep links are off: it would take the address for the name of a page.
- **An address waits in `OpenedFiles.kt` until the page for it is gone,** and is kept with the state of the activity. So it is there again after the phone was turned or Android has ended the app in the background, but not after the user has closed the app, nor when the app is opened from the list of recent ones. The home page asks for it at its start and when it is told of a new one, so that none is lost while the app still opens its data. At most ten wait.
- **Only `content:` addresses of other apps are read.** A `file:` address would be read with this app's own rights, and so would one of its own provider: another app could make it show, and pass on, what is in its storage. The address is compared with the providers of this app, also with a user's number before it. The same holds for a picked file.
- **Of the first intent only the address counts.** Flutter takes its extras as orders (`background_mode`, `cached_engine_id`, `dart_entrypoint` and others), and a word it does not know ends the app at its start. `MainActivity` throws them away, except in a debug build, where `flutter run` uses them.
- **The page says all that comes along:** also how much a spoon or piece weighs, and for which package an own food will stand.
- **A name longer than anybody types is shortened wherever it is a title, a row or a notice,** also one's own (`shortened` in `lib/widgets/app_text.dart`): otherwise the arrow and the dots of its page would be out of reach.
- **The price of one activity:** Android ends what lies above it in its task when it gets a new intent. So a tap on the app's icon, or a file from another app, may close Android's window for picking or saving a file; the app then goes on as if nothing had been picked. Android's documentation says so for a new intent, not in so many words for the icon, so it is to be tried on a phone. No other launch mode keeps to one page: `singleTop` makes a second one if the window lies above or the messenger opens the file in its own task.
- **The size is asked first,** and at most 32 MiB are read whatever the answer was. Reading has threads of its own, so a slow app at the other end stops neither the page nor the windows for files; the page can be left while it waits.
- **The page waits while something is being stored,** and then lies above whatever is open. If that is more than a tab, nothing on the page leads elsewhere than back to it.
- **The app does not offer itself when it sends a file itself.**

## The finished weight

What the whole pot weighs after cooking, optional, in `recipe.finished_weight_g` of the open meal. It is written and read like every other change of the meal, so it is there after a restart and comes back with an earlier meal. Without it there are no values per 100 g: the weight of the ingredients is never used instead.

Chosen by Claude (claude-opus-5-6) in step M2.9, open to change:

- **A change of the ingredients takes the weight away, in the same transaction (D-020).** The page of the meal says so and offers "Weigh again" and "Still 1,900 g". This offer lasts until the app is closed, another meal is opened or the pot is empty; the format has no place for a weight that does not count.
- **If the same is in the pot again as at the weighing, the weight counts again by itself.** The same are the same foods with exactly the same amounts, also if one was taken out and searched for anew. `Cooking` remembers the last weighing and gives it to `OpenMealStore`, which compares and stores the weight in the transaction of the change. This too lasts only until the app is closed or another meal is opened.
- **An impossible weight gets a hint, on its page and on that of the meal, and is taken nevertheless.** Impossible is one with which 100 g had more than 900 kcal or more than 100 g of fat, carbohydrates and protein (`Meal.canWeigh`). On its page the hint stands directly below the field in place of the numbers, which would be wrong too, and above the keyboard; the meal shows the weight without numbers per 100 g; in the largest text at least its beginning. Pure oil and sugar are exactly at these limits, and no food of the shipped list is above them.
- **The page of the meal leads there** with one quiet row between the numbers and the ingredients, where the weight stands later. Without one it says what it is good for, and the page of the weight says above the field what one gets from it and that nobody has to. "Everything in it" has the button too.
- **A new number is kept when the page is left with back,** as on the page of an ingredient.
- **Why the weight differs is only called usual** ("usually water you added", "usually water that boiled away"), because the app cannot know it.
- **The plate of 400 g is an example** and only there if the pot weighs that much. One's own plate is weighed when it is [logged](#logging-what-was-eaten).

## Everything in it, and where values come from

- `nutrients_page.dart` lists every nutrient of `Nutrient.all`; alcohol only from 1 g as shown, or if it is not fully known. A box explains "unknown", "at least" and "traces", each only if the word is on the page, and says so if alcohol was left out because there is too little of it.
- Carbohydrates and fat with a gap are shown there as at least their part in the row below (sugar, saturated fat). Only the page does this; totals and other pages keep the value as it is.
- The i at the top of the amount and ingredient pages opens `food_info_page.dart`. An ingredient shows its own copy of the values.
- **`FoodsCredit`** (`lib/widgets/foods_credit.dart`) is the credit that the licence asks for ([`THIRD_PARTY.md`](THIRD_PARTY.md#data)). It stands there and on the tab More, which shows it even if the foods can't be opened. Links are plain text; the app opens none.

## A portion beside a day

On `nutrients_page.dart`, for the open meal and for recipes (D-027). A single food's page does not have it.

- **`daily_amount.dart`** (domain, without screen code) holds the numbers, their sources and the rules: `DayComparison` for one amount, `DaySummary` for the lines at the top. Every number stands with its table in [`RESEARCH.md`](RESEARCH.md#how-much-of-a-day-a-portion-is-d-027).
- **The word comes from the exact value** and is never rounded up; 99.6 % is "a good part of a day", and its bar is not full. The percentage behind a tap never reaches a step before the word does: 14.5 % is shown as 14 %, and a passed limit as 101 % or more. A step counts as reached within a billionth, because of binary numbers.
- **Unknown and traces have no bar and no word.** "At least" has a bar with a striped end; under 15 % it says "maybe more" and is not in the summary. Traces and a true 0 are, under "Little or none of".
- **Incomplete sums:** if a food in the pot has no value for a nutrient, the sum of the others is a lower bound, shown as "at least" and rounded down. Its solid bar and its word count only what is known. The stripes always take an eighth of the bar's width and mean only "there may be more"; nobody knows how much, so their length says nothing.
- **Limits, calories and protein have a grey bar** and a percentage without praise. Protein gets no word because how much somebody needs depends on their weight; their own target comes with M5. Passing a limit says so in the warning colour.
- **An upper level** is there only for the six nutrients for which it counts all food. One above it stands first in the summary and not under "A day's worth of", which would sound like praise. Vitamin A above 3,000 µg stands there as "maybe above the upper limit" with the reason, because EFSA counts only the form from animals and the app's value counts both.
- **The summary** has every warning, first of all, with the sentence that it is about eating that much every day for a long time. Other statements fill it up to two. It leaves out "Little or none of" if that would be more than ten nutrients. A statement has three names and "and 5 more" (four names if there are exactly four). The largest or the least shares come first.
- **A tap on a row** opens `nutrient_day_page.dart`: percentage, for whom the amount is, which foods lack a value, source.
- **If the meal is one portion**, a line above the summary says that this is the whole pot and that the portions can be set. The page behind a tap repeats it below a warning.
- **The switch in the settings** is the stored setting `daily`; `DailyComparison` hands it to the pages like `MealChartChoice`.

## The target rules

`lib/domain/targets/` is Dart only and has no words: a result is numbers and marks, a refusal is a type with the numbers a page needs. The pages take every number from it and calculate none. The numbers, their sources and what they cannot say are in [`RESEARCH.md`](RESEARCH.md#the-numbers-of-the-targets). Chosen by Claude (claude-opus-5-6) in step M5.5 (D-049), open to change:

- **`suggestForWeight`, `suggestForMuscle` and `suggestForLean`** take what somebody has answered so far and give a `SuggestedTarget` or a `NoSuggestion`. `AboutYou.refusal` says after the first page already whether there can be one.
- **What is refused first:** an impossible age, under 18, pregnant or breastfeeding, answers that are missing, numbers that must be a slip, a weight below the normal range, a slim weight that is too high (`SlimWeightTooHigh`, for today's weight or for the height), and last too few calories. A missing answer is never taken for a no, also not for training: "none" is an answer.
- **Today's weight at "reach a weight"** changes no number. It is a missing answer only below 1,200 or 1,500 kcal, because these are for losing weight and not for staying.
- **`noSurplus`** says why nothing is added to build muscle: BMI 30 or more, or no training.
- **Rounding happens once,** at the end, and `calories` and `protein` are what is shown and what the day is compared with. Slim weight is rounded before, because the page shows it. Limits are checked before rounding.
- **`EnergyNeed` keeps the steps** (at rest, what the day adds) and the range in which most people lie.
- **`WeightTooLow.lowestTaken`** is the number to offer. The start of the range rounded to the nearest is often refused again: at 168 cm it is 52.2 kg.
- **Pregnancy is only in `AboutYou`** and goes nowhere else; the store has no place for it.
- **`OwnNumbers`** asks nothing about the body and refuses only slips. `isVeryLow` marks a day below 800 kcal for the page, which then names a doctor and refuses nothing.
- **Protein and fat always fit into the calories:** otherwise the answer is `ProteinDoesNotFit`. With the limit of the slim weight a test with 20,000 random people finds nobody.
- **`MacroSplit` and `WeightOutlook`** are not in any picture. The outlook exists only where its rule holds.

## Setting a target

`target_pages.dart`, `target_weight_pages.dart`, `target_result_pages.dart` and `own_target_page.dart`, opened by `MealPages.openTarget` from My day and More. Steps M5.6 and M5.7, D-051:

- **`TargetDraft`** carries the answers from page to page. It is made from `BodyData` when the first page opens and forgotten when that closes. Nothing is stored before "Take it", and the pregnancy answer lives only in the draft.
- **Refusals:** `refusalOnPage` has the words for those that stand below the fields. All others open `NoTargetPage`. A new kind of `NoSuggestion` does not compile until it has a place. Own numbers are offered with each of them.
- **`Targets`** is what all pages share: the target of any day, `current` for today, and `problem` if they could not be read, which never looks like having none. `TargetStore` reads and writes the rows ([`DATA_FORMAT.md`](DATA_FORMAT.md)).
- **`DailyTarget.own`** keeps a range if its field was not touched, since a field can show one number only.
- **`TargetSources`** has the addresses; a test compares them with `RESEARCH.md` and with the page.

## The day with a target

Step M5.8, D-051:

- **`TargetComparison`** compares the numbers as they are shown, so that the difference is the one somebody would work out from the page. "At least" is never below or within a target.
- **`DayTargetBox`** takes the place of the box with the chart on a day whose target has a number per day. **`MealTargetBox`** stands below the values of a portion.
- **The weeks** ask `Targets.on` for each day, so a changed target makes a step in the dashed line. `TargetLine` draws it; the numbers above the bars lie on top of it.

## The rules for several devices

`lib/domain/sync/` is Dart only and works in memory. The store asks it what to write down with every change (`VersionKeeper`) and can read and write the whole database in its form (`shared_rows.dart`). `CloudSync` brings the data of other devices there through files; no page or connection uses that yet (M6.3 to M6.5). What the rules are and how they are stored is in [`DATA_FORMAT.md`](DATA_FORMAT.md#joining-several-devices). Chosen by Claude (claude-opus-5-6) in step M6.1 (D-050), open to change:

- **`content.dart`**: the kinds of things and the three areas that can be switched on one by one. A `Content` has the columns as they are stored, so what a later version adds comes along untouched.
- **`thing.dart`**: a `Version` is one write, a `Thing` all versions that still count. Marks on a version are only ever added, and joining puts them together. That is why the order of reading does not matter.
- **`shared_data.dart`**: everything one device has. `joinedWith` reads another device, `tidied` does what the bin needs, `redated` puts right what a wrong clock wrote.
- **`shared_view.dart`**: what the user sees, computed from the data alone.
- **`shared_device.dart`**: what a user can do. The store runs its changes through this too, in single steps.
- **The random test** (`test/domain/sync/random_histories_test.dart`) lets three devices do 3,000 random histories with wrong clocks, old states, new phones filled from a saved file, copied phones and months away. It writes down beside the rules what was done and works out from that what must come out. A failure prints its seed. Try many more with `--dart-define=SEED=1 --dart-define=HISTORIES=100000`.

## The files in the user's cloud

`CloudSync` (`lib/data/cloud_sync.dart`) does one round with a `CloudFolder`: read the others, join, write what is new. Form, order and what is assumed of a cloud are in [`DATA_FORMAT.md`](DATA_FORMAT.md#files-in-the-users-cloud). Chosen by Claude (claude-opus-5-6) in step M6.2, open to change:

- **A connection implements four calls** (`list`, `read`, `write`, `delete`) and throws `CloudFolderException` with its kind (`full`, `signInRefused`, `unreachable`) for everything that goes wrong. It also has to give up waiting after a while. It knows nothing of areas, passwords or versions. `MemoryCloudFolder` in `test/data/` is the one for tests: it can stop, fail, be full, cut off a transfer and hide files.
- **The answer is a state, not words:** `CloudResult` has the outcome (`done`, `passwordNeeded`, `passwordWrong`, `filesAreOpen`, `passwordNotSet`, `full`, `signInRefused`, `unreachable`), notes about single files, and whether the pages have to read again. The page (M6.5) makes sentences of it and keeps the password in the secret store.
- **Beside the pages:** making the key, locking, packing, decoding and joining run in isolates of their own. Only the database works on the usual way, in pieces, so that a page can draw in between. `onProgress` says the step and how far it is.
- **Measured** on the build machine, not on a phone, with 500 recipes of 10 foods and 2,920 entries of a year: 608 KB and 456 KB. Writing took 0.6 seconds, reading into an empty phone 3.4, a round with one more meal 0.5 to 0.6, with a password about 0.2 more once the key is there. The page never waited more than 40 ms. `test/data/cloud_large_test.dart` prints this.

## Files of the app

Read them with `assetText`, not with `rootBundle` directly. In tests `rootBundle` answers with a `SynchronousFuture`, and `await` on one crashed the test process (Flutter 3.50.4) when much work followed.

## Texts and numbers

- A new text goes into all three `lib/l10n/app_*.arb`; `flutter pub get` turns them into code. English also holds the notes for translators. `test/l10n/texts_test.dart` fails if a language lacks a text, a plural form or a placeholder: Flutter alone would quietly show English.
- **Language "same as the phone":** the first of the phone's languages that the app has, otherwise English.
- **Shown numbers** have the format of the app's language. Amounts of nutrients are written only by `shownAmount`, which has words for unknown, at least, traces and an amount that would round to 0.
- **Typed numbers:** comma and point are both the decimal mark, in every language. Neither is ever a mark for thousands; spaces are (normal, no-break and narrow no-break), if all of them stand before groups of three digits, as in "1 900", which is how the app writes it in Polish. **"1.000" or "1,000" is not taken at all:** it can mean 1000 or 1, so the field asks which. That holds whenever exactly three digits follow the mark and a number from 1 to 999 stands before it, also as in 01.000; 0.125 and 1.50 are clear. What the app itself has put into a field, such as 1.875 pieces for 150 g, is a decimal as long as it stands there unchanged. A field for grams also takes a "g" or "G" behind the number. More than one mark is no number. A number with more than 15 digits before the mark is too long, and the field says so. Chosen by Claude (claude-opus-5-6) in step M2.4, open to change.

## Android build

- **Versions:** Android 7.0 (API 24) is the lowest, API 36 the target; Flutter 3.50.4's own range, written out in `android/app/build.gradle.kts`. CI starts the app on both. The build plan did not fix them; chosen by Claude in step M2.1 and open to change.
- **Version number:** `tools/build-app.sh`, which `tools/build-apk.sh` and `tools/build-aab.sh` share, passes the number from `tools/build-version.sh` (D-004) as version name, and `MAJOR * 100000000 + YYMMDD * 100 + N` as Android's version code. The `version` in `pubspec.yaml` is a placeholder. The same name goes into the app as `MACROMAMBA_VERSION` (`--dart-define`) and stands at the bottom of More, in the test version too. `tools/check-apk.sh` refuses an APK whose code does not hold its own version name; a build without the script shows "unknown".
- **Signing:** `tools/build-apk.sh` signs with Android's debug key, which each computer makes for itself. Such builds cannot update each other across computers and are never handed out. **Test versions** ([`TEST_BUILD.md`](TEST_BUILD.md), D-021) are the same release build with the Gradle property `macromambaTestBuild`, which only changes id and name; `tools/sign-test-apk.sh` then puts the test key in place of the debug key. **Versions for Google Play** ([`google-play.md`](google-play.md), D-028) are app bundles of `tools/build-aab.sh` with the store id; `tools/sign-aab.sh` puts the upload key in place of the debug key, and Google signs the APKs it makes of them with a key of its own. So an APK from anywhere else can never update the one from the store, nor the other way round. The key for a download from GitHub comes with step M8.6. The Kotlin package and the channel name are the same in every build, so an activity is started as `<id>/io.github.vondor.macromamba.MainActivity`.
- **Permissions:** the camera and the internet, for scanning a package (D-039), and no others, compared with `tools/permissions.txt`. What the scanner's packages bring beside them (microphone, storage, network state, a service of Google Play) is removed in the manifest. The camera is not required, so devices without one can install the app. `tools/check-apk.sh` looks for all of it. AndroidX's `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, a permission of the app's own that asks the user for nothing, is removed in the manifest. A package that registers a receiver in code through AndroidX would then crash on Android 12L and older; the line then goes back and the name into the list.

## Android's backups and phone-to-phone copy

Cloud backup is off: `allowBackup="false"`, and for Android 12 and later `res/xml/data_extraction_rules.xml` excludes everything from it.

A **direct copy from phone to phone** (when somebody sets up a new phone) is another thing. On Android 11 and lower, `allowBackup="false"` switches it off too. On Android 12 and later, some manufacturers' phones ignore `allowBackup` for it, and we set no rules for it, so Android's default applies: **the copy may take the app's files, databases and settings** to the new phone, though not its cache or its no-backup folder ([Android's documentation](https://developer.android.com/identity/data/autobackup)). The data then goes from the user's old phone to the user's new one, not into a cloud. The app expects this: the phone's own id lies in the no-backup folder, so the new phone gets an id of its own ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Keys and passwords, when they come, must go into the secret store, which such a copy does not carry over.

## Data storage

What the user makes: on the user's phone, with versioned migrations and a copy before each one ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Shared data lies in the user's own Google Drive or Nextcloud, never on a server of the project (D-006).

**When Android ends the activity but not the process** (the user leaves the app, or a changed setting makes the activity anew), all Dart code ends at once, but sqflite keeps its databases open. One in the middle of a write would lock the file until the process ends, and the next start would say "We can't open your data", also after "Try again". `DatabaseOfEngine.kt` therefore stands between Dart and sqflite, undoes the unfinished write and closes the databases of the engine that ended, never those of another one. What Dart had already sent, such as a COMMIT, is done first. This holds only because every database is opened with `singleInstance: false`: sqflite would otherwise give two engines the same one, and the end of one engine would close it for the other. It relies on how sqflite's Android side works (channel, names of the calls, transaction id -1), so read it again when sqflite is updated. `tools/store-check.sh` tries this in the middle of a write and `tools/restart-test.sh` during the start.

**One thread for all databases:** sqflite does the work of all engines in the process on a single thread. On a locked file, Android waits inside a query for over two minutes, and the COMMIT or ROLLBACK that would unlock it can't run in that time. So every connection begins with `PRAGMA busy_timeout = 0`, and the waiting is done in Dart (`lib/data/exclusively.dart`). The whole opening has a limit of 30 seconds; then the app says "We can't open your data", and "Try again" goes on with the same opening.

## Boundaries

Calculating works fully without a network. Only the barcode lookup and the sharing use it. A barcode lookup sends the barcode, the app's name and version and a contact address of the project, but no user or device id.

**The full privacy text** opens in the phone's browser, or in another app that takes the link, such as GitHub's; the app itself does not load it. `PrivacyText.kt` holds the only two addresses that can be opened, Dart says only which one (channel `io.github.vondor.macromamba/browser`), and `lib/platform/privacy_text.dart` has them to show them if no browser opens. `PrivacyText.kt` simply tries, so the manifest needs no `<queries>` entry for Android 11 and later.
