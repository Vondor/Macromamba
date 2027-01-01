# Build plan

> The screen pictures were approved on 2026-12-29 (D-013). The technology is approved too (D-014). Details of a screen may still change; section 8 says what a change would touch.

Made by: Claude (claude-opus-5-6), planning agent, 2026-12-29. What is built: [`SCOPE.md`](SCOPE.md), ordered in full (D-012). Screen names (Main, Meal, ...) are the ids of the pictures: 62 in the tables below, 43 more in section 11.

The technology (D-014): Flutter 3.50.4 (Dart 3.14.4), SQLite through sqflite, flutter_zxing for barcodes, no server. Separate agents build and test; the tester of a step is never its coder.

## 1. Milestones

| Milestone | Goal | Steps |
|---|---|---|
| M2 | Calculate a meal; then the Google Drive trial | 11 |
| M3 | Kitchen amounts, many recipes, portions, simple and gym view | 11 |
| M4 | Barcode, own foods, a single recipe, saving to a file | 8 |
| M5 | Cooking ahead, the day, targets | 10 |
| M6 | The same data on own devices through Drive and Nextcloud | 6 |
| M7 | One collection shared with others | 5 |
| M8 | Tests and store release | 7 |
| | **Total** | **58** |

M0 and M1 are the setup and the product description in [`ROADMAP.md`](ROADMAP.md). All milestones are Alpha work until the maintainer moves the stage. The Drive trial (M2.11) needs no app code and may start as soon as the Google project exists.

## 2. Rules for every step

1. **One step, one pull request.** A step that grows beyond that is split and this file is updated.
2. **Every screen, in every step that builds or changes it, is finished only when all of this holds:**
   - light and dark look, compared with the approved picture (390 x 844), pictures of both in the pull request, with made-up data;
   - text size 200 % on a 320 x 640 screen: nothing cut off, everything reachable by scrolling;
   - every button, field, picture and bar has a spoken name, the reading order makes sense, touch areas are at least 48 x 48;
   - all texts in German, English and Polish, with numbers and plurals of that language; CI fails on a missing text;
   - **an unknown value is shown as "unknown", or "at least" in a sum, never as zero.**
3. **Numbers live in one place.** Calculations and rules are only in `lib/domain/`, colours and sizes only in the theme, texts only in the language files. A changed picture must not touch the database or a rule.
4. **A screen or state without an approved picture waits for one** (section 11).
5. **Nothing unfinished is visible.** A row or button appears when its function works.
6. **Test data are made up.** Names such as "Kim" and "Our kitchen", `example` addresses, no real product or shop.
7. Definition of done: `AGENTS.md` §7.10. Gates: §3.2. A failed acceptance point goes back to the coder; a new wish becomes an issue.
8. **A later Apple version stays possible:** what needs Android itself sits behind a small Dart interface in `lib/platform/`.

## 3. All steps

**Tier:** strong for stored data, wrong-number risks, encryption, outside data and other people's access; standard for screens over tested rules.

**Gates:** **D** new dependency, **C** data or code from others, **M** data format, **S** sign-in, encryption or outside connection, **R** release or signing. A step with a gate waits for the maintainer's consent to that gate; one consent may cover a listed set.

| Step | What | Screens | Needs | Tier | Gate |
|---|---|---|---|---|---|
| **M2.1** | App skeleton, checks and licences | - | - | standard | D |
| **M2.2** | Open the food file and write down what is in it | - | - | strong | C |
| **M2.3** | Database, first version | - | M2.1 | strong | M |
| **M2.4** | Look, shared parts, tabs and languages | More, Settings, Language | M2.1 | standard | - |
| **M2.5** | Bring the basic foods into the app | - | M2.2, M2.3 | strong | C |
| **M2.6** | Find a food | Search, NotFound, Main (often used) | M2.4, M2.5 | standard | - |
| **M2.7** | The calculation, without screens | - | M2.1 | strong | - |
| **M2.8** | Cook a meal | Main, Amount (grams only), Meal | M2.6, M2.7 | standard | - |
| **M2.9** | Everything in it, finished weight, source of the values | Nutrients, Cooked, FoodInfo | M2.8 | standard | - |
| **M2.10** | First test version on a phone, tester round 1 | - | M2.9 | standard | S, R |
| **M2.11** | Trial: one Google Drive folder, two accounts | - | - | strong | S |
| **M3.1** | Weights of pieces, spoons and cups | - | M2.5 | strong | C |
| **M3.2** | Enter pieces, spoons and cups | Amount, FoodInfo (spoon weight) | M2.9, M3.1 | standard | - |
| **M3.3** | Save recipes, change and copy them | SaveRecipe, Recipes, Recipe, RecipeMenu | M2.9 | standard | - |
| **M3.4** | The bin | Bin, RecipeMenu (delete) | M3.3 | strong | - |
| **M3.5** | Compare portion counts | Compare | M3.3 | standard | - |
| **M3.6** | Simple view and gym view, tester round 2 | GymMeal, Grams, Settings | M3.2, M3.5 | standard | - |
| **M3.7** | Food names in Polish, everyday names in all languages | Search, FoodInfo, Language (names in them) | M2.6 | strong | - |
| **M3.8** | US units (extra wish) | Settings, Amount, and every page that shows an amount | M3.6 | strong | M |
| **M3.9** | Cook more or less of a recipe (extra wish) | Recipe, Plan (cook more or divide) | M3.5, M3.2 | strong | - |
| **M3.10** | Folders in the store and in the file (extra wish) | - | M3.4, M4.6 | strong | M |
| **M3.11** | Folders for recipes (extra wish) | Recipes, RecipeMenu, folder pages | M3.10 | standard | - |
| **M3.12** | A note for each recipe (extra wish) | Recipe, Meal, Send, Receive | M3.11, M4.5 | strong | M |
| **M4.1** | Scan a barcode | Scan | M2.8 | standard | D |
| **M4.2** | Look the product up and check it | ScanCheck, ScanMissing, ScanOffline | M4.1, M2.9 | strong | S |
| **M4.3** | Own foods | OwnFood, MyFoods, NotFound, FoodInfo (copy and change) | M3.3 | standard | - |
| **M4.4** | Send one recipe, several or a folder | Send, RecipeMenu (send) | M4.3, M3.2, M3.11 | strong | S |
| **M4.5** | Receive recipes | Receive | M4.4 | strong | - |
| **M4.6** | Save everything as a file | SaveFile | M3.4, M4.3 | standard | - |
| **M4.7** | Get data from a file | Restore | M4.6, M4.5 | strong | - |
| **M4.8** | Password for files | FilePass, PassAsk, SaveFile (password) | M4.6, M4.7 | strong | D, S |
| **M5.1** | The cooked pot | Cook, Pots, PotEdit, SaveRecipe (cooked now) | M3.4, M3.5 | strong | - |
| **M5.2** | The day | Day, DayEmpty | M5.1 | strong | M |
| **M5.3** | "What did you eat?" | AddEat, HowMuch, JustNumber, Entry | M5.2, M4.3; scanning joins with M4.2 | standard | - |
| **M5.4** | Earlier days, tester round 4 | Days, Day (another day) | M5.3 | standard | - |
| **M5.5** | Target rules, without screens | - | M2.7 | strong | - |
| **M5.6** | Set a target: reach a weight | Goal, AboutYou, Wish, Result, NoTarget, Sources | M5.5, M2.4, M3.8 | standard | - |
| **M5.7** | Set a target: muscle, or less fat | Train, ResultTrain, Lean, ResultLean | M5.6 | standard | - |
| **M5.8** | Own numbers, and the day with a target | OwnTarget, DayTarget, GymMeal (target per meal), More (target) | M5.7, M5.4, M3.6 | standard | - |
| **M5.9** | The tab the app opens with (extra wish) | Settings (start) | M5.2 | light | - |
| **M5.10** | The last weeks (extra wish) | Days (weeks) | M5.4 | standard | - |
| **M6.1** | Merging the data of several devices, without a network | - | M5.4, M4.6 | strong | M |
| **M6.2** | What goes into the cloud files | - | M6.1, M4.8 | strong | S |
| **M6.3** | Nextcloud | Sync, SyncOn (Nextcloud) | M6.2 | strong | D, S |
| **M6.4** | Google Drive | Sync, SyncOn (Google Drive) | M6.2, M2.11 | strong | D, S |
| **M6.5** | Turning it on, and off again | Sync, Consent, SyncPass (cloud), SyncOn, SyncFail, More (devices) | M6.3 | strong | S |
| **M6.6** | Two devices, tester round 5 | - | M6.4, M6.5, M5.8 | standard | - |
| **M7.1** | Rules of the shared collection, without a network | - | M6.1, M4.4 | strong | M, S |
| **M7.2** | The shared collection on screen | Shared, SharedOn, Both, RecipeMenu (shared), Recipes (mark), More (shared) | M7.1, M3.6 | standard | - |
| **M7.3** | Shared collection through Nextcloud | Invite, Join (Nextcloud) | M7.2, M6.3, M6.5 | strong | S |
| **M7.4** | Shared collection through Google Drive | Invite, Join | M7.3, M6.4, M2.11 | strong | S |
| **M7.5** | Two and three people, tester round 6 | - | M7.4 | standard | - |
| **M8.1** | About, privacy, licences, delete everything | About, Sources, More | M5.6, M7.2 | standard | - |
| **M8.2** | Access for everyone, all languages, both looks | all | M8.1, M3.7, M4.7, M5.8, M7.4 | standard | - |
| **M8.3** | Corrections from the Polish proofreader | all (texts) | M3.7, M8.1 | standard | - |
| **M8.4** | Everything at once, tester round 7 | all | M8.2, M7.5, M6.6 | standard | - |
| **M8.5** | Icon, store texts and drafts of the forms | About (icon) | M8.1 | standard | - |
| **M8.6** | Signed release and download | - | M8.4, M8.5 | strong | S, R |
| **M8.7** | Closed test and store release | - | M8.6, M8.3 | standard | R |

## 4. What runs side by side

| Wave | Steps | Why they don't collide |
|---|---|---|
| 1 | M2.1, M2.2, (M2.11) | app skeleton / a document about the food file / a throwaway trial |
| 2 | M2.3, M2.4, M2.7 | `lib/data` / `lib/app`, `lib/widgets`, `lib/l10n` / `lib/domain/nutrition` |
| 3 | M2.5, M5.5 | food file and tool / `lib/domain/targets` |
| 4 | M2.6, M3.1 | search / list of kitchen weights |
| 5 | M2.8, M3.7 | meal screens / food names |
| 6 | M2.9, M4.1 | detail screens / scan page |
| 7 | M2.10, M3.2, M3.3, M4.2 | test build / amounts / recipes / product lookup |
| 8 | M3.4, M3.5 | bin / comparison |
| 9 | M3.6, M4.3, M5.1 | views / own foods / pots |
| 10 | M4.4, M4.6, M5.2, M3.8 | exchange format / save file / day / how amounts are shown |
| 11 | M4.5, M5.3, M5.6 | receive / log / targets |
| 12 | M4.7, M5.4, M5.7 | restore / earlier days / targets for training |
| 13 | M4.8, M5.8, M6.1 | encryption / day with target / merging rules |
| 14 | M6.2, M7.1 | cloud files / rules of the collection |
| 15 | M6.3, M6.4, M7.2 | Nextcloud / Drive / collection screens |
| 16 | M6.5, then M6.6 beside M7.3, then M7.4, M7.5 | consent first, then own devices beside the collection |
| 17 | M8.1, then M8.2 and M8.5 side by side, M8.3 when the proofreader is done | texts, pictures, store |
| 18 | M8.4, M8.6, M8.7 | one after the other |

**Changed order, 2026-12-31.** After M5.2 come M5.9 and M5.3, then M4.1 and M4.2 as soon as their gates are open, then M3.9, M5.4 with M5.10, M3.10 and M3.11, and M4.4 with M4.5. M3.6 and M3.8 follow. Where the table above or the paragraph below says otherwise, this order counts, and a finished page is shown at once. Reason: somebody who only logs what they eat, and never cooks a recipe, should be served early.

The waves follow the dependencies. The maintainer still gets the milestones in order: the step of a later milestone may run early, but its page stays hidden until its milestone. Two to three coding agents at once are enough; more would wait for the same files.

**Longest chain:** M2.1 → M2.3 → M2.5 → M2.6 → M2.8 → M2.9 → M3.3 → M3.4 → M5.1 → M5.2 → M5.3 → M5.4 → M6.1 → M6.2 → M6.3 → M6.5 → M7.3 → M7.4 → M8.2 → M8.4 → M8.6 → M8.7, 22 steps. The extra wishes made another one longer: M2.1 → M2.3 → M2.5 → M2.6 → M2.8 → M2.9 → M3.3 → M3.4 → M4.6 → M3.10 → M3.11 → M4.4 → M4.5 → M4.7 → M4.8 → M6.2, then as above, 24 steps.

| Shared file | Who may change it |
|---|---|
| `pubspec.yaml`, lock file | only a step with gate D, never two open at once |
| Tables and migrations | M2.3 creates the tables of all milestones up to M6; what a collection shared with other people needs comes with M7.1 and its own consent. A step that must change one has gate M and is alone with it |
| Language files | M2.4 makes one block per area and language; a step writes only in its own block |
| Theme, shared parts | M2.4. Others add a part in a new file and say so |
| Android manifest, permission list | M2.1, M4.1, M4.2, M4.4, M4.5, M6.4, one after the other |
| `More`, `RecipeMenu`, `Amount` | each step adds its own row or mode and leaves the others alone |
| `DECISIONS.md`, `ROADMAP.md` | own reserved row and own item only |

## 5. Tester rounds

Each step is tested before its merge, against its own points. The rounds look at the whole app:

| Round | In | What |
|---|---|---|
| 1 | M2.10 | From an empty app to three cooked meals: three languages, both looks, largest text, screen reader |
| 2 | M3.6 | Thirty recipes entered with pieces, spoons and cups, recounted by hand for ten; both views |
| 3 | M4.8 | Hostile and broken files and lookups; move everything to a second phone; update from the first test build |
| 4 | M5.4 | A made-up week: cook ahead, day log, cook ahead plus something extra, recounted by hand |
| 5 | M6.6 | Two devices, both providers, with and without password, killed connections |
| 6 | M7.5 | Two and three people with separate accounts; privacy search in all files |
| 7 | M8.4 | All of `SCOPE.md` on the finished build |

After M4.8 the app is the complete calculator; after M7.5 it holds every ordered part.

## 6. Example numbers for the tests

Made-up, rounded food values per 100 g, used only in tests and pictures:

| Food | kcal | Protein | Fat | Carbohydrates | Sugar | Fibre | Salt |
|---|---|---|---|---|---|---|---|
| Minced beef | 212 | 20 | 14 | 0 | 0 | 0 | 0.2 |
| Kidney beans, canned | 105 | 8 | 0.6 | 15 | 1.5 | 6.5 | 0.6 |
| Tomatoes, canned | 21 | 1.2 | 0.2 | 3.5 | 3.3 | 1 | 0.1 |
| Onion | 30 | 1.2 | 0.2 | 5 | 4.9 | 1.8 | 0 |
| Rapeseed oil | 884 | 0 | 100 | 0 | 0 | 0 | 0 |
| Rice, dry | 350 | 7.5 | 0.8 | 78 | 0.2 | 1.4 | 0 |
| Butter | 741 | 0.7 | 83 | 0.6 | 0.6 | 0 | 0 |
| Chicken breast | 105 | 23.5 | 1.2 | 0 | 0 | 0 | 0.2 |
| Broccoli | 34 | 3.8 | 0.2 | 2.7 | 2.2 | 3 | 0.1 |
| Banana | 93 | 1.1 | 0.2 | 20 | 17 | 2 | 0 |
| Skyr | 63 | 11 | 0.2 | 4 | 4 | 0 | 0.1 |

- **Chili:** beef 500 g, beans 255 g, tomatoes 400 g, onion 160 g, oil 20 g, dry rice 250 g; 4 portions; finished weight 1,900 g.
- **Prep:** chicken 2,000 g, dry rice 1,200 g, broccoli 1,500 g, oil 60 g; 14 portions.

| | kcal | Protein | Fat | Carbohydrates | Sugar | Fibre | Salt |
|---|---|---|---|---|---|---|---|
| Chili, whole pot | 2,511.55 | 145.87 | 94.65 | 255.25 | 25.37 | 26.96 | 2.93 |
| Chili, 1 of 4 | 627.89 | 36.47 | 23.66 | 63.81 | 6.34 | 6.74 | 0.73 |
| Chili, 100 g finished | 132.19 | 7.68 | 4.98 | 13.43 | 1.34 | 1.42 | 0.15 |
| Prep, whole pot | 7,340.4 | 617 | 96.6 | 976.5 | 35.4 | 61.8 | 5.5 |
| Prep, 1 of 7 | 1,048.63 | 88.14 | 13.8 | 139.5 | 5.06 | 8.83 | 0.79 |
| Prep, 1 of 10 | 734.04 | 61.7 | 9.66 | 97.65 | 3.54 | 6.18 | 0.55 |
| Prep, 1 of 14 | 524.31 | 44.07 | 6.9 | 69.75 | 2.53 | 4.41 | 0.39 |
| Skyr 200 g with banana 120 g | 237.6 | 23.32 | 0.64 | 32 | 28.4 | 2.4 | 0.2 |
| Day: skyr, prep 1 of 14, chili 1 of 4 | 1,389.8 | 103.86 | 31.2 | 165.56 | 37.27 | 13.55 | 1.33 |

Whole kcal and grams are shown. Per 100 g every gram value has one decimal, and so has salt below 10 g everywhere. Milligrams and micrograms have two decimals below 1, one below 10 and none from there on ([`FOOD_DATA.md`](FOOD_DATA.md)). Tests compare the unrounded values. The same rounding is used on every page, so a list always adds up as well as whole numbers can.

## 7. Data model

One SQLite database for what the user makes; the basic foods in a separate read-only file. [`DATA_FORMAT.md`](DATA_FORMAT.md) has the exact names and wins over this table.

| Table | Holds |
|---|---|
| Food (own, copied, product) | name, kind, source, barcode, what it was copied from, **its values** per nutrient and 100 g, or "no value". Products lie in their own table |
| Own weights | spoon, piece and cup weights for any food, also a basic one |
| Recipe | name, portions, finished weight and note if there are any, in the shared collection or not |
| Recipe ingredient | recipe, food and **copy of its name and values**, amount as entered, grams, order |
| Pot | recipe, **copy of everything**, portions, cooked on |
| Pot change | pot, eaten, given away, thrown away or corrected, amount, when; for a correction also the number counted and when |
| Day entry | local day, time, kind, amount, **copy of name and values**, pot change if any |
| Target | valid from, goal, per day and per meal, range, own number or suggested |
| Body data | age, sex, height, weight, wanted weight, slim weight, activity, training. **Never pregnancy** |
| Setting | view, language, look, consents with date |
| Device | id, name; the last contact is in the sync state |
| Sync state | what was read from whom, last success or reason of failure |

**In every table that can be synced:** a random id (for products, own weights and targets one made of what the row is about), the changing device, a change counter per device, the change time and a deletion mark. Counters decide who knew what; the time only decides between two changes made without knowing of each other. Settings such as view and look stay on the device.

**Copies.** An ingredient keeps the values it was entered with. When an own food is changed, recipes take over the new values and the app says so; days and pots never change. Taking them over is no edit of the recipe, so it causes no conflict between devices on its own.

**Bin.** Deleted things vanish from lists at once, are erased after 28 days, and leave only id, time and mark behind. The id of a product, own weight or target says which one it was ([`DATA_FORMAT.md`](DATA_FORMAT.md)).

**Never in the database:** passwords, sign-in keys, pregnancy, other people's addresses.

## 8. If a picture changes

| Change | What it touches |
|---|---|
| Colours, sizes, font, spacing | M2.4 only; pictures of the finished screens are made again |
| Wording | Language files; M8.3 if the proofreader is done |
| Order or position inside a screen | That screen's step |
| Another way through the pages (tabs, what follows what) | M2.4 and the steps on both sides |
| Kitchen units (Amount) | M3.2; the list of M3.1 only if units are added |
| What the simple or gym view shows first | M3.6, M5.8 |
| Questions or numbers of the targets | M5.5 to M5.8, and `RESEARCH.md` first |
| What can be shared, consent, password | M6.2, M6.5, M7.1: rules change, not only pages |
| Something new to store | A gate for the data format and a migration, cheap before M2.10, dear after it |

M2.1, M2.2, M2.3, M2.5, M2.7, M3.1, M3.7, M5.5, M6.1 and M7.1 have no screens of their own and hardly change with the pictures.

**What can start at once after the approval, without further answers:** M2.2, and the research behind M3.1 and M5.5. If the approval also covers the packages of M2 and the app id (section 9 and 10), then M2.1, M2.3, M2.4, M2.5, M2.6, M2.7, M2.8 and M2.9 follow without another question, apart from consent to the food data (M2.2) and the first data format (M2.3), which can be given together with it. Only the test key (M2.10) and the Google project (M2.11) need the maintainer's own hands in the first milestone.

## 9. Packages we expect

Versions, dates and licences were read from pub.dev on 2026-12-29. Every one needs the maintainer's consent; versions are checked again in the step that adds it. Each step keeps to packages that need no Google Play services.

| Step | Package | Version | Licence | Why |
|---|---|---|---|---|
| M2.1 | Flutter with flutter_localizations, flutter_test, integration_test | 3.50.4 | BSD-3-Clause (from memory, not read again) | the app |
| M2.1 | material_ui | 1.14.0 | BSD-3-Clause | buttons, dialogs, fields |
| M2.1 | intl | 0.20.3 | BSD-3-Clause | numbers, dates, plurals |
| M2.1 | sqflite | 2.4.8 | BSD-2-Clause | database; uses the phone's own SQLite |
| M2.1 | sqflite_common_ffi (tests only) | 2.4.8 | BSD-2-Clause | database tests without a phone |
| M2.1 | flutter_lints (development only) | 6.0.0 | BSD-3-Clause | code checks |
| M2.1 | Figtree, the font of the pictures | from Google Fonts | OFL-1.1 | has the Polish letters. OFL-1.1 is on the licence allowlist (D-014) |
| M4.1 | flutter_zxing | 4.2.0 | MIT | reads barcodes on the phone. Brings zxing-cpp (Apache-2.0), camera 0.12.2 (BSD-3-Clause) and image_picker 1.2.4 (Apache-2.0, BSD-3-Clause). The camera part asks for the microphone; we take that out. A version 5 is in beta |
| M4.2 | url_launcher | 6.3.3 | BSD-3-Clause | links to the sources; later the sign-in in the browser |
| M4.8 | cryptography | 2.9.0 | Apache-2.0 | password for a saved file (D-056); plain Dart, no native code. Taken instead of sodium, which is built from source |
| M6.3 | flutter_secure_storage | 11.2.0 | BSD-3-Clause | sign-in keys in Android's secret store |
| M6.3 | xml | 7.4.0 | MIT | Nextcloud's file lists |

**On purpose without a package:** internet calls (Dart's own), choosing files, sending and opening received ones (a little Android code of our own), Drive's few calls, state management, charts. Google's own sign-in package is not used, because it needs Google Play services. The food file is made with Python alone on the development side only; it is not in the app.

**Data:** BLS 4.0 (CC BY 4.0, Max Rubner-Institut, DOI 10.25826/Data20251217-134202-0), Open Food Facts (ODbL and DbCL, by lookup), FoodData Central as a source for portion weights (terms are confirmed in M3.1).

## 10. Rules this plan assumes until the maintainer decides otherwise

1. **Activity.** Sitting 1.4, on the feet 1.8, hard work 2.0, plus 0.1, 0.2 or 0.3 for training 1 to 2, 3, 4 or more times a week (changed in M5.5 after the source; it was 3 to 4 and 5 or more). The pictures use 1.4 and 1.6. The source gives ranges only, so the steps in between are our own choice and go into `RESEARCH.md`.
2. **Formula (Q-008).** Mifflin for everyone, as in the pictures, with the note that it is less exact for athletes.
3. **Very low wanted weight.** For a wanted weight below BMI 18.5 the app suggests no number (page NoTarget with other words); own numbers stay possible.
4. **Slim weight** is today's weight up to BMI 25, otherwise the weight at BMI 25, rounded to whole kg before protein is computed.
5. **Range as target.** Within the range counts as reached.
6. **Same recipe changed on two own devices:** the newer version is used, the older goes to the bin for 4 weeks. The question "you both changed this" appears only in a shared collection.
7. **Password** protects saved files and the own cloud files. A shared collection has none, and the Invite page says so.
8. **More than two people** can be in one collection; there is one collection per user.
9. **Pots** are part of "my day" when choosing what is sent.
10. **Bin** holds recipes, own foods and older versions.
11. **Rows show whole kcal,** not steps of 5 as in some pictures, so that they add up to the total.

## 11. Screens added after the first draft

The first draft of this plan was written against 62 pictures and found missing screens and states. They have been drawn since, so there are 105 pictures now, each in light and dark. The added ones belong to these steps and count as part of them:

| Step | Added screens |
|---|---|
| M2.8 | MainOn, EditIng |
| M3.3 | Rename, Unsaved |
| M4.1 | CamNo, TypeCode |
| M4.3 | FoodEdit, FoodUsed, FoodDelete, PieceWeight |
| M4.5, M4.7 | BadFile, NewerFile, RestoreDone |
| M4.8 | FilePass, PassAsk |
| M5.3 | PickRecipe, EatSearch, EatAmount, EatScan, EatCheck, EatPack, HowWeighed |
| M5.4 | OtherDay |
| M5.6 | LowWeight |
| M5.7 | AboutTrain, AboutLean |
| M5.8 | DayMuscle, DayLean |
| M6.3 | NcSign, ConsentNc, SyncOnNc |
| M6.5 | TurnOff, RemoveDevice |
| M7.2 | People, TakeOut, Gone, Waiting, PickShare |
| M7.3 | InviteNc, JoinNc |
| M8.1 | Privacy, Licences, DeleteAll |

Still without a picture: picking files for the inviting person (M7.4), drawn only if the Drive trial (M2.11) shows that it is needed. The overview of the last weeks (M5.10) is drawn before that step begins too.

## 12. Coverage: screens

The first 62 screens, checked by a script against the list of pictures: each has at least one step of its own. The 43 added screens are in section 11. M8.2 and M8.4 look at all of them again.

| Screen | What it shows | Steps |
|---|---|---|
| Main | First start and home | M2.6, M2.8 |
| Search | Search a food | M2.6, M3.7 |
| NotFound | The food is missing | M2.6, M4.3 |
| Amount | How much? Kitchen amounts | M2.8, M3.2 |
| Meal | The meal, per portion | M2.8 |
| Nutrients | Everything in it | M2.9 |
| Cooked | Weigh the finished meal | M2.9 |
| FoodInfo | Where the values come from | M2.9, M3.2, M3.7, M4.3 |
| SaveRecipe | Save it as a recipe | M3.3, M5.1 |
| Scan | Scan a barcode | M4.1 |
| ScanCheck | Check what was found | M4.2 |
| ScanMissing | Product not found | M4.2 |
| ScanOffline | No internet | M4.2 |
| OwnFood | Type in your own food | M4.3 |
| MyFoods | My foods | M4.3 |
| Recipes | All recipes | M3.3, M3.11, M7.2 |
| Recipe | One recipe | M3.3, M3.9, M3.12 |
| RecipeMenu | Recipe menu | M3.3, M3.4, M3.11, M4.4, M7.2 |
| Compare | Compare portions side by side | M3.5 |
| Send | Send a recipe | M4.4 |
| Receive | A recipe someone sent you | M4.5 |
| Bin | Deleted recipes | M3.4 |
| Cook | I cooked it | M5.1 |
| Pots | What’s left to eat | M5.1 |
| PotEdit | Ate more, gave some away | M5.1 |
| DayEmpty | A new day | M5.2 |
| Day | The day adds up | M5.2, M5.4 |
| DayTarget | The day with a target and an extra | M5.8 |
| AddEat | What did you eat? | M5.3 |
| HowMuch | How much of it? | M5.3 |
| JustNumber | Just a number | M5.3 |
| Entry | Change something you logged | M5.3 |
| Days | Earlier days | M5.4, M5.10 |
| Goal | What do you want? | M5.6 |
| AboutYou | About you | M5.6 |
| Wish | The weight you want | M5.6 |
| Result | The suggested target | M5.6 |
| Train | For people who train | M5.7 |
| ResultTrain | Target for building muscle | M5.7 |
| Lean | Lose fat, keep muscle | M5.7 |
| ResultLean | Target for losing fat | M5.7 |
| OwnTarget | Your own numbers | M5.8 |
| NoTarget | When no target is suggested | M5.6 |
| GymMeal | A meal in the gym view | M3.6, M5.8 |
| Grams | Exact grams | M3.6 |
| Sync | Same data on all your devices | M6.3, M6.4, M6.5 |
| Consent | Your yes, before anything is sent | M6.5 |
| SyncPass | Password for the cloud | M6.5 |
| SyncOn | Devices are connected | M6.3, M6.4, M6.5 |
| SyncFail | The cloud can’t be reached | M6.5 |
| Shared | Cook together | M7.2 |
| Invite | Invite someone | M7.3, M7.4 |
| Join | You were invited | M7.3, M7.4 |
| SharedOn | The shared collection | M7.2 |
| Both | Both changed the same recipe | M7.2 |
| SaveFile | Save everything as a file | M4.6, M4.8 |
| Restore | Get data from a file | M4.7 |
| More | Everything else | M2.4, M5.8, M6.5, M7.2, M8.1 |
| Settings | Settings | M2.4, M3.6, M3.8, M5.9 |
| Language | Language | M2.4, M3.7 |
| About | About and sources | M8.1, M8.5 |
| Sources | The studies behind the targets | M5.6, M8.1 |

## 13. Coverage: product description

Every line of `SCOPE.md` was compared by a script; none is without a step.

| Point of `SCOPE.md` | Steps |
|---|---|
| What the app is; no login; without internet | M2.1, M2.5, M2.7, M2.8 |
| Home cooks | M2.8, M3.2, M3.6 |
| People who train | M3.6, M5.7 |
| Starts simple, one switch | M3.6 |
| First numbers per view | M2.8, M3.6 |
| Amounts per view | M3.2, M3.6 |
| Portions per view | M3.5, M3.6 |
| Target per meal | M5.8 |
| Prepping for days, portions left | M5.1 |
| Tracking the day, past days stay | M5.2, M5.3, M5.4 |
| Prepping plus something extra | M5.1, M5.3 |
| Same recipes and foods; logging never needed | M2.8, M5.2 |
| Pick, amounts, portions, totals | M2.7, M2.8 |
| 7,000 foods, barcode with check, add by hand | M2.2, M2.5, M2.6, M4.1, M4.2, M4.3 |
| Amounts without scales | M3.1, M3.2 |
| US units (added later) | M3.8, M5.6 |
| Cook more or less of a recipe (added later) | M3.9 |
| Folders for recipes (added later) | M3.10, M3.11 |
| A note for each recipe (added later) | M3.12 |
| Sending several recipes or a folder (added later) | M4.4, M4.5 |
| The tab the app opens with (added later) | M5.9 |
| The last weeks (added later) | M5.10 |
| Logging with few taps, without recipes (added later) | M5.3, M4.2 |
| Basic four, others with a tap | M2.2, M2.5, M2.9 |
| Compare portion counts | M3.5 |
| Weight of the finished dish | M2.9 |
| Many recipes, copy, bin for 4 weeks | M3.3, M3.4 |
| Save to a file, restore | M4.6, M4.7, M4.8 |
| Optional target, own numbers | M5.6, M5.8 |
| Goal: reach a weight | M5.5, M5.6 |
| Goal: build muscle | M5.5, M5.7 |
| Goal: lose fat, keep muscle | M5.5, M5.7 |
| Slim weight, can be changed | M5.5, M5.7 |
| Own goal per person | M5.8, M7.1 |
| Estimate; not under 18, not pregnant | M5.5, M5.6 |
| Sources of the numbers | M5.5, M5.6, M8.1 |
| No server | M4.4, M6.1, M7.1 |
| Own devices | M6.1 to M6.6 |
| Shared collection, recipes and foods only | M2.11, M7.1 to M7.5 |
| Single recipe by messenger | M4.4, M4.5 |
| In the settings; says what and where, asks; password | M4.8, M6.2, M6.5 |
| First result in under a minute | M2.8, M2.10 |
| Extreme amounts without a lecture | M2.7, M5.8 |
| Light and dark | section 2 (every step), M2.4, M8.2 |
| Source shown; missing is unknown | M2.3, M2.7, M2.9, M4.2 |
| Three languages, Polish names, proofreading | M2.4, M3.7, M8.3 |
| Play Store, free, no ads | M8.5, M8.6, M8.7 |
| No account, no tracking | M2.1, M8.1, M8.4 |
| No medical or dietary advice | M5.6, M8.1, M8.5 |

## 14. The steps in detail

"Test" means an automatic test unless a phone, an emulator or a person is named. The rules of section 2 apply to every step and are not repeated.

### M2 Calculate a meal; then the Google Drive trial

#### M2.1 App skeleton, checks and licences

**Goal:** An empty app that every later step can build on, and checks that stop mistakes before a merge.

**Screens:** - · **Needs:** - · **Tier:** standard · **Gate:** D

**Build:** Flutter 3.50.4 pinned; `lib/`, `android/`, `test/`; CI with formatter, analysis (warnings are errors), tests, licence check, APK build and one emulator start. `LICENSES/GPL-3.0-or-later.txt` comes with the first source file. `AGENTS.md` §7.9 and the README name the exact commands.

**Accepted when:**

- [ ] CI fails on each of these, shown once with a throwaway commit: wrong format, an analysis warning, a failing test, a package whose licence is not on the allowlist, a source file without a licence header.
- [ ] The built APK asks for no permission at all. A check compares the merged manifest with a written list; later only M4.1 (camera) and M4.2 (internet) add to that list.
- [ ] Android's automatic cloud backup is off. What a direct phone-to-phone copy may take along is written down.
- [ ] The app starts and closes on an emulator with the lowest and with the target Android version.
- [ ] Every direct package is in `THIRD_PARTY.md` with version, licence and reason. The already existing CI jobs keep their names.

**The maintainer:** Approves the first package set (section 9), the font licence for the allowlist, and the permanent app id.

#### M2.2 Open the food file and write down what is in it

**Goal:** Certainty about the food data before anything is built on it.

**Screens:** - · **Needs:** - · **Tier:** strong, everything numeric rests on it · **Gate:** C

**Build:** Download BLS 4.0 from the Max Rubner-Institut's page, in a CI run if the working machine can't reach it. Write `docs/FOOD_DATA.md`. No app code.

**Accepted when:**

- [ ] The document names: file names, checksum, version, date, number of rows, every column with its unit, and the licence text with where it stands.
- [ ] It answers with evidence: are there English names, for how many rows, in this file or in a separate one? If there are none, a fallback is proposed and the maintainer decides.
- [ ] Every way a value can be missing or special (`-`, empty, trace, "below") is listed with its count and with how we read it. None becomes zero by accident.
- [ ] For ten foods the calories, protein, fat and carbohydrates are copied from the source by hand; they become the check values of M2.5.
- [ ] For all rows with all three values: 4 x protein + 4 x carbohydrates + 9 x fat is compared with the stated energy, and rows more than 20 % apart are listed and explained (alcohol, fibre and polyols are the expected reasons).
- [ ] A list of nutrients to ship is proposed: the basic four, sugar, saturated fat, fibre, salt, and the vitamins and minerals that enough foods have.

**The maintainer:** Agrees to use the data and to the list of nutrients.

#### M2.3 Database, first version

**Goal:** A store that never loses data and is ready for several devices from the first day.

**Screens:** - · **Needs:** M2.1 · **Tier:** strong, data layout · **Gate:** M

**Build:** `lib/data/`, the tables of section 7, migrations, a copy before each migration, `docs/DATA_FORMAT.md`.

**Accepted when:**

- [ ] Every row that can ever be synced has a random id, the id of the device that changed it, a change counter per device, a change time and a deletion mark. A test walks over all tables and fails if one lacks them.
- [ ] "No value" is stored differently from 0. Writing and reading back 0, no value and 0.7 gives exactly these three.
- [ ] The device id lies where Android copies it to no other phone. If the data arrive on a new phone without it, the app makes a new one, so two phones never write under the same name.
- [ ] After a kill in the middle of a write the database holds all of it or nothing.
- [ ] Before a migration the file is copied and the copy checked. With a full disk no migration runs. A made-up version 2 shows: copy, migrate, fail, put back.
- [ ] A database from a newer app is refused with a plain message and stays unchanged.

**The maintainer:** Agrees to the first data format.

#### M2.4 Look, shared parts, tabs and languages

**Goal:** Every later screen is put together from finished parts.

**Screens:** More, Settings, Language · **Needs:** M2.1 · **Tier:** standard · **Gate:** -

**Build:** Theme with the light and dark colours; shared parts (heading, list row, box, buttons, chips, switch, stepper, field, coloured meal bar); tabs; German, English and Polish; the pages More, Settings and Language. Rows appear only when their function works.

**Accepted when:**

- [ ] Every colour is defined once per theme. Text contrast is at least 4.5 to 1 and large text at least 3 to 1 in both themes, measured by a test over all colour pairs in use.
- [ ] A test page shows all parts light and dark at text size 100 % and 200 %, on a screen of 320 x 640; nothing is cut off.
- [ ] A missing text in one of the three languages fails CI. Plural forms are tested in Polish with 1, 2, 5, 22 and 1.5 portions.
- [ ] 0.7 g shows as "0,7 g" in German and Polish and "0.7 g" in English; a number field accepts both comma and point.
- [ ] The language and the look change at once and survive a restart. "Same as the phone" with a French phone shows English.
- [ ] The meal bar has a spoken sentence with the numbers, and it does not rely on colour alone.

#### M2.5 Bring the basic foods into the app

**Goal:** About 7,000 foods in the app, offline, each with its source.

**Screens:** - · **Needs:** M2.2, M2.3 · **Tier:** strong, wrong numbers would reach every meal · **Gate:** C

**Build:** A tool in `tools/` that turns the BLS file into the app's food file; loading it; the credit in `THIRD_PARTY.md`. The basic foods are a separate read-only store, apart from everything the user makes.

**Accepted when:**

- [ ] The number of foods equals the number of rows found in M2.2; every left-out row is listed with a reason.
- [ ] The ten foods checked by hand in M2.2 match exactly, and so does a random sample of 50 that a tester reads from the original file.
- [ ] The count of "no value" per nutrient is the same in the source and in the app.
- [ ] All nutrients come from one fixed list, each with its unit and its rounding, so that 0.9 mg and 1.4 mg do not both show as 1.
- [ ] Running the tool twice gives the same file, byte for byte.
- [ ] A new version of the food file changes no saved recipe silently: a made-up version that changes butter shows it.
- [ ] First start on an emulator of the lowest Android version: the foods are usable within 3 seconds.

#### M2.6 Find a food

**Goal:** People find "butter" by typing what they would say.

**Screens:** Search, NotFound, Main (often used) · **Needs:** M2.4, M2.5 · **Tier:** standard · **Gate:** -

**Build:** Search over the names in the app's language, the original name and a list of everyday names for the most common foods; tolerance for typing errors; "often used".

**Accepted when:**

- [ ] With the fixed test list, "butt" puts Butter first, before Buttermilk and Butter biscuits; "zwiebel", "Zwiebeln" and "zwibel" all find Onion in German.
- [ ] "Käse", "kaese" and "kase" give the same foods; "smietana" and "śmietana" too.
- [ ] 100 everyday words per language are in a test; at least 95 of them have the expected food among the first three. The words come from someone other than the coder.
- [ ] A result appears within 100 ms after a key on the slowest supported emulator.
- [ ] "Often used" starts with a fixed list and then follows the user's own foods. The search text is never sent anywhere.
- [ ] NotFound offers only what already works; scanning and typing in appear with M4.
- [ ] If the basic foods cannot be loaded, a page says so and what to do next, and offers to try again. It is not the page for a food that was not found.

#### M2.7 The calculation, without screens

**Goal:** One place that adds up meals, tested before any screen uses it.

**Screens:** - · **Needs:** M2.1 · **Tier:** strong, wrong-number risk · **Gate:** -

**Build:** `lib/domain/nutrition/`: totals, portions, per 100 g of the finished dish, unknown values, rounding. Fixtures use the example table of section 6.

**Accepted when:**

- [ ] Chili (example table): the pot has 2,511.55 kcal, protein 145.87 g, fat 94.65 g, carbohydrates 255.25 g. One of 4 portions: 628 kcal, 36 g, 24 g, 64 g.
- [ ] Finished weight 1,900 g: 100 g have 132 kcal, 7.7 g protein, 5.0 g fat, 13.4 g carbohydrates; a plate of 400 g has 529 kcal.
- [ ] Unknown: iron per 100 g is beef 2.4, beans 1.6, tomatoes 0.5, onion 0.2, rice 0.8 mg, and oil has no value. The known part is 20.4 mg, so one of 4 portions has at least 5.1 mg, shown as "at least 5.1 mg" (with the rounding of M2.5). An "at least" value is rounded down, so that it stays true. If no ingredient has a value, the result is "unknown". If all have one, it is a plain number. A true 0 shows as 0.
- [ ] Rounding happens only for display. The six chili rows show 1,060, 268, 84, 48, 177 and 875 kcal, which add up to the 2,512 shown for the pot.
- [ ] Extreme amounts are simply calculated: 50 kg of butter are 370,500 kcal, without a warning.
- [ ] Portions below 1, negative amounts and an empty finished weight never divide by zero and never crash.

#### M2.8 Cook a meal

**Goal:** The first useful thing: pick ingredients and see one portion.

**Screens:** Main, Amount (grams only), Meal · **Needs:** M2.6, M2.7 · **Tier:** standard · **Gate:** -

**Build:** Start page, amount in grams, the pot with portions, change and remove an ingredient. An unfinished meal survives closing the app.

**Accepted when:**

- [ ] Entering the chili of section 6 with 4 portions shows 628 kcal, carbohydrates 64 g, fat 24 g, protein 36 g. With 5 portions: 502 kcal.
- [ ] A new user reaches the calories per portion of a meal with three foods in under a minute, without internet, account or explanation; measured by a tester from the first start.
- [ ] The app killed while the meal is open brings the meal back unchanged.
- [ ] Changing beef from 500 g to 400 g changes the portion from 628 to 575 kcal. Removing an ingredient can be undone.
- [ ] "How much?" never opens with a silent 0; the button says what is missing. An amount of 0 g and an empty meal are not accepted, because they would make a sum look as if something were missing.

#### M2.9 Everything in it, finished weight, source of the values

**Goal:** Details one tap away, and every number says where it comes from.

**Screens:** Nutrients, Cooked, FoodInfo · **Needs:** M2.8 · **Tier:** standard · **Gate:** -

**Build:** The three pages. "Copy and change" on FoodInfo appears with M4.3, the spoon weight with M3.2.

**Accepted when:**

- [ ] The chili's portion shows sugar 6 g, fibre 7 g, salt 0.7 g, iron "at least 5.1 mg" and vitamin D "unknown", using the example values.
- [ ] "Unknown" and "at least" are words, not only a colour, and the screen reader says them.
- [ ] 1,900 g gives 132 kcal per 100 g; the plate example shows 529 kcal. The finished weight stays with the meal and can be removed again.
- [ ] The explanation is also right when the pot became heavier because water was added: the example has 1,585 g of ingredients and 1,900 g finished.
- [ ] FoodInfo names the source, the original name and the licence for every food.

#### M2.10 First test version on a phone, tester round 1

**Goal:** A version the maintainer can try.

**Screens:** - · **Needs:** M2.9 · **Tier:** standard · **Gate:** S, R

**Build:** A test build made only on demand, always signed with the same test key, with its own id and name so that it can stand beside the later release.

**Accepted when:**

- [ ] A newer test build installed over an older one keeps all data; shown on an emulator with a filled database.
- [ ] The key is not in the repository and cannot be read by pull requests from others.
- [ ] Before an APK goes to anybody else, the app itself shows the credit to the Max Rubner-Institut with the licence and what we changed ([`THIRD_PARTY.md`](THIRD_PARTY.md)).
- [ ] A tester cooks three meals from an empty app in all three languages, light and dark, largest text, and once only with the screen reader.
- [ ] From this build on, every change of the data format is a migration with a copy and a test, although the stage is Alpha.

**The maintainer:** Agrees that a test key lies in GitHub's secret store; installs the app and cooks two meals with it.

#### M2.11 Trial: one Google Drive folder, two accounts

**Goal:** Know whether two people with their own Google accounts can both see and change the same recipe.

**Screens:** - · **Needs:** - · **Tier:** strong, the least proven part · **Gate:** S

**Build:** A throwaway program, not app code, with synthetic recipes. Only the permission for files the app made or the person picked (`drive.file`). Results go to `docs/DRIVE_TRIAL.md`.

**Accepted when:**

- [ ] Account A makes a folder with two files, one written by A and one meant for B, and gives B the right to change both. B signs in through the browser and picks the files once in Google's window.
- [ ] **Passed** when A changes a recipe and B sees it, then B changes it and A sees it, twice in a row, without anybody picking again.
- [ ] It also records: can B put a new file into the folder, and does A see it without picking? What does picking the folder give, for files there now and for later ones? Does it still work on another phone with the same account, and after installing again? What does each person see of the other (name, email, picture)?
- [ ] After B's rights are taken away, B can no longer read new changes.
- [ ] The browser returns to an Android app, not only to a computer program. The same test runs again after 8 days, because sign-ins of apps in Google's test state end after 7 days.
- [ ] The same exchange is tried with two Nextcloud accounts on one server and, if possible, on two servers.

**The maintainer:** Sets up the Google project and two test accounts, and does the sign-ins; agents never get the passwords. Decides from the written result whether the shared collection uses Drive and Nextcloud or Nextcloud only.

### M3 Kitchen amounts, many recipes, portions, simple and gym view

#### M3.1 Weights of pieces, spoons and cups

**Goal:** Kitchen amounts for about 300 common foods.

**Screens:** - · **Needs:** M2.5 · **Tier:** strong, wrong weights are wrong calories · **Gate:** C

**Build:** A list in the repository: food, unit, grams, origin of each weight. Drafted from portion weights in the USDA's FoodData Central, whose terms and portion fields are confirmed first; gaps are our own and marked so.

**Accepted when:**

- [ ] At least 300 foods have at least one kitchen unit (the list has 556); every entry points to a food that exists.
- [ ] Every weight names its origin. A script lists all that fall outside a plausible range per unit (teaspoon 1 to 12 g, tablespoon 3 to 30 g, cup 15 to 350 g); each is confirmed or corrected.
- [ ] Units fit the food: no spoon of eggs, no slice of oil. A second agent checks all of them, not a sample.
- [ ] Example entries: 1 tablespoon of oil 13.5 g (first 10 g, D-033), 1 onion 80 g.

**The maintainer:** Looks through the list and corrects what does not fit a real kitchen.

#### M3.2 Enter pieces, spoons and cups

**Goal:** Nobody needs a scale.

**Screens:** Amount, FoodInfo (spoon weight) · **Needs:** M2.9, M3.1 · **Tier:** standard · **Gate:** -

**Build:** Units on the Amount page, a suggested weight that can be changed, own weights per food. The list of M3.1 goes into the app here, and with it the name of its source, the USDA ([`FOOD_DATA.md`](FOOD_DATA.md#kitchen-weights) says what that needs).

**Accepted when:**

- [ ] 2 tablespoons of rapeseed oil give 27 g and 243 kcal (900 kcal per 100 g in the food file; 239 kcal with the example value of section 6); 2 onions give 160 g and 48 kcal; 1 tablespoon of butter gives 14 g and 104 kcal.
- [ ] The user's own weight (1 tablespoon = 12 g) is used from then on; meals saved earlier keep their grams.
- [ ] The meal shows what was entered ("2 tablespoons") and stores the grams beside it. Correcting our list later changes no saved recipe.
- [ ] A food without kitchen weights offers grams at once, without empty buttons.
- [ ] Halves work: ½ onion is 40 g and 12 kcal.
- [ ] The chosen unit says its size: a cup 250 ml, a spoon level with 5 or 15 ml, a piece without peel, shell or cob where that matters. 2 onions read "2 pieces = 160 g".
- [ ] Flatbread tells a small one (80 g) from a large one (400 g).
- [ ] Ordinary foods open with a unit that a cook takes one of; sugar with a spoon, not with a cube.
- [ ] 160 typed as pieces of onion asks whether 160 g are meant. Without an answer it goes into the pot as 160 pieces.

#### M3.3 Save recipes, change and copy them

**Goal:** Any number of recipes, reused in two taps.

**Screens:** SaveRecipe, Recipes, Recipe, RecipeMenu · **Needs:** M2.9 · **Tier:** standard · **Gate:** -

**Build:** Save, list, search, open, change, rename, copy. The menu shows only what works. The tab Recipes comes into the bar between Cook and More (`lib/app/home_page.dart`); the first test version had it with nothing behind it, and tester round 1 took it out.

**Accepted when:**

- [ ] A saved recipe opened after a restart shows the same numbers to the last digit before rounding.
- [ ] Changing a copy leaves the original alone, and the other way round.
- [ ] 1,000 recipes: the list opens within one second and scrolls without jerks on the slowest supported emulator.
- [ ] Leaving a changed recipe asks once whether to keep the changes.
- [ ] Two recipes may have the same name. An empty name gets a plain suggestion.

#### M3.4 The bin

**Goal:** A mistake can be undone for 4 weeks.

**Screens:** Bin, RecipeMenu (delete) · **Needs:** M3.3 · **Tier:** strong, deletes data for good · **Gate:** -

**Build:** Deleting marks, "bring back", emptying, erasing after 28 days when the app starts.

**Own foods came first (M4.3):** they already went to the bin. This step shows them on the page Bin, brings them back, erases them too, and adds the 4 weeks to the question before deleting. Unfinished meals are there as well (D-031).

**Accepted when:**

- [ ] Deleted at a moment X: still there at X + 27 days and 23 hours, gone at X + 28 days and 1 minute; tested over a clock change.
- [ ] Turning the phone's clock a year forward and back does not empty the bin.
- [ ] "Empty the bin now" asks first and says how many things go.
- [ ] After erasing, only id, time and deletion mark stay, so that another device does not bring the recipe back.
- [ ] A recipe brought back has all ingredients and its finished weight.

#### M3.5 Compare portion counts

**Goal:** See what 7, 10 or 14 portions mean before dividing the pot.

**Screens:** Compare · **Needs:** M3.3 · **Tier:** standard · **Gate:** -

**Build:** The page, own numbers, "take this number"; before it a page for days and meals a day, and both numbers on the page of the meal (D-026).

**Accepted when:**

- [ ] The example prep (section 6) shows 7,340 kcal in the pot; 7 portions: 1,049 kcal and 88 g protein; 10: 734 and 62; 14: 524 and 44; 21: 350 and 29.
- [ ] Any whole number from 1 to 999 can be added; the same one is not added twice.
- [ ] Taking a number changes the recipe only after the button, not by looking.

#### M3.6 Simple view and gym view, tester round 2

**Goal:** One switch, the same data, another order.

**Screens:** GymMeal, Grams, Settings · **Needs:** M3.2, M3.5 · **Tier:** standard · **Gate:** -

**Build:** The switch, the gym version of the meal, exact grams. The target line on GymMeal comes with M5.8.

**Accepted when:**

- [ ] The switch changes the order and the units, never a stored number: before and after, all values of 20 recipes are the same.
- [ ] Gym view with 14 portions leads with 44 g protein and then 524 kcal; 1,200 g dry rice show 90 g protein and 4,200 kcal.
- [ ] The app starts in the simple view. No gym wording appears there.
- [ ] Each view offers the other's way to enter an amount with one tap.
- [ ] Tester round 2 (section 5) is passed.

**The maintainer:** Tries both views with own recipes.

#### M3.7 Food names in Polish, everyday names in all languages

**Goal:** Polish users find every food; the original name stays visible.

**Screens:** Search, FoodInfo, Language (names in them) · **Needs:** M2.6 · **Tier:** strong, a wrong name leads to a wrong food · **Gate:** -

**Build:** Polish names for all foods, made by software; clearer everyday names for the 300 most common foods in three languages; a mark for "translated by software"; a list for the proofreader.

**Accepted when:**

- [ ] Every food has a Polish name; it never equals an empty text or an untranslated copy unless the word is the same in Polish, which is listed.
- [ ] No two foods share a Polish name if their original names differ in a way that matters (raw, cooked, dried, fat content); a script lists doubles.
- [ ] A second agent translates a random 200 names back without seeing the original; fewer than 4 lead to another food, and each found error is fixed.
- [ ] The original name stands below the translated one everywhere a food is chosen.
- [ ] Our translations are marked as our change to the data, as its licence asks.

#### M3.8 US units

**Goal:** Somebody who cooks with ounces and American cups reads and types those, and no stored value changes.

An extra wish of the maintainer, not in the ordered scope. It comes after the gym view, which also changes how amounts are shown, and before the targets, which ask for body weight and height.

**Screens:** Settings, Amount, and every page that shows an amount · **Needs:** M3.6 · **Tier:** strong, a wrong conversion is a wrong number · **Gate:** M, if entered US cups need a word of their own in the store

**Build:** A setting "Units" with "Metric (grams)" as the default and "US (ounces, US cups)", translated into all three languages. All conversions in one place in `lib/domain/`: 1 ounce = 28.349523125 g, 1 pound = 16 ounces = 453.59237 g, US cup 236.588 ml, tablespoon 14.787 ml, teaspoon 4.929 ml. Fields and texts for amounts take and show the chosen units. Values per 100 g stay per 100 g, as in the source, and nutrients stay in g, mg and µg, as on American labels too.

**Settled:** the store calls 250 ml a `cup`. A US cup is stored as 0.946 of one, with its exact grams, so there is no new word and older versions get the right grams (D-052).

**Accepted when:**

- [x] Without touching the setting, nothing on any page differs from before. The language of the phone does not choose the units.
- [x] The name of the setting says that US sizes are meant, in all three languages. British ones (a fluid ounce of 28.4 ml, a pint of 568 ml) appear nowhere.
- [x] 8 oz typed are stored as 226.796 g, and 1 lb as 453.592 g. 160 g show as 5.6 oz, 1,000 g as 2 lb 3.3 oz.
- [x] 1 US cup of a food whose metric cup weighs 195 g counts as 184.5 g; a level US tablespoon of a food with 13.5 g as 13.3 g. The page names the size in US units.
- [x] Switching back and forth 10 times and opening every page leaves the database of 20 recipes, a day and a pot the same to the last byte, except for the setting itself. An ingredient that is opened and closed without a change keeps its grams.
- [x] What was entered in one system shows the same grams and the same calories in the other.
- [x] The file to take along and a sent recipe are the same with either setting.
- [x] Spoken names say "ounces" and "pounds", not "oz" and "lb".
- [x] Body weight and height on the pages of M5.6 use the same setting.

**The maintainer:** Approves the pictures, and the way US cups are stored.

#### M3.9 Cook more or less of a recipe

**Goal:** A recipe for 1 portion becomes one for 21, and a portion stays the same.

An extra wish of the maintainer, who approved the pictures on 2026-12-31.

**Screens:** Recipe, Plan · **Needs:** M3.5, M3.2 · **Tier:** strong, wrong amounts are wrong numbers · **Gate:** -

**Build:** A line "Portions" with − and + on the page of a recipe; the number can be typed. It scales every ingredient. "For several days" asks whether to cook more or only to divide the pot, if its number differs from the recipe's.

**Accepted when:**

- [ ] A recipe for 1 with 120 g chicken, half an egg and 1 tablespoon of oil shows 2,520 g, 10½ pieces and 21 tablespoons for 21. Calories and all nutrients of one portion are the same as before, unknown ones stay unknown.
- [ ] Going to 21 and back to 1, in any steps, gives the first amounts exactly: every number is computed from the recipe, not from the one shown before.
- [ ] Looking changes nothing. "I cooked it" makes a pot of the scaled amounts and leaves the recipe as it is. Saving asks: a new recipe, or instead of the old one.
- [ ] One ingredient can be changed after scaling, and the page shows what a portion then has. A line says that oil, salt and spices rarely need as much; the app never lowers them itself.
- [ ] The finished weight of the old amount no longer counts (D-020).
- [ ] "Only divide it" gives the same numbers as before this step.

#### M3.10 Folders in the store and in the file

**Goal:** A recipe is in one folder or in none, on this phone and in the file to take along.

An extra wish of the maintainer, who agreed on 2026-12-31 to store folders.

**Screens:** - · **Needs:** M3.4, M4.6 · **Tier:** strong, a new version of the stored data · **Gate:** M, agreed

**Build:** The proposal for the tables comes with the step, with a copy of the file before the change and a test from the version before.

**Note, 2026-12-31:** built (D-042), together with scanned products in the file (Q-010). Not tried on a real phone with an app that has data of version 1.

**Accepted when:**

- [x] A store from every earlier version opens with all recipes, foods, pots and days the same, none of them in a folder.
- [x] Deleting a folder never deletes a recipe. It can be brought back for 4 weeks.
- [x] The file to take along brings folders with it. A file from a version before this step still opens.

#### M3.11 Folders for recipes

**Goal:** Many recipes stay easy to find.

**Screens:** Recipes, RecipeMenu, folder pages · **Needs:** M3.10 · **Tier:** standard · **Gate:** -

**Note, 2026-12-31:** built (D-043). Not tried on a real phone. M4.4 adds the rows for sending to `RecipesMenuPage`, `FolderMenuPage` and the menu of a recipe.

**Accepted when:**

- [x] Without folders the page of the recipes looks as before.
- [x] The search finds recipes in every folder.
- [x] Several recipes can be moved at once.
- [x] The bin shows deleted folders and brings them back (`BinStore`, `FolderStore.bringBack`).
- [x] The pages for the file count folders (`DataCounts.folders`) and say that a recipe that is here stays where it is; a file with nothing but folders is not called empty.
- [x] The privacy policy, "What the app keeps on your phone" and "Files you save", names folders.

**The maintainer:** Approved the pictures on 2026-12-31.

#### M3.12 A note for each recipe

**Goal:** Somebody can write anything about a recipe, up to whole cooking instructions, and read it while cooking.

An extra wish of the maintainer, with the change of the stored data and of the file.

**Screens:** Recipe, Meal, Send, Receive, the page of a pot · **Needs:** M3.9, M3.11, M4.5 · **Tier:** strong, a new version of the stored data · **Gate:** M, agreed

**Build:** One plain text field. Version 4 of the store and version 5 of the file, with a test from every version before.

**Note, 2026-12-31:** built (D-053). There were no approved pictures; it follows the page of a recipe. Not tried on a real phone. The search does not look into notes.

**Accepted when:**

- [x] A store from every earlier version opens with everything the same and no notes. The copy from before is there.
- [x] Files of versions 1 to 4 still open. A file without a note is written in the version it had before; one with a note tells an older app that it needs a newer one.
- [x] A note of 10,000 characters can be written, stored, saved, sent and read. Of more than that nothing is taken, the page says so, and what was there stays.
- [x] Without a note, the page of a recipe has one more line, "Add a note". A short note stands there as a whole; a long one with its beginning and a way to all of it.
- [x] A note can be written while a new recipe is being made.
- [x] What is typed is there again after going back, turning the phone and after the app was closed; a full phone is said.
- [x] The note goes along when a recipe is copied, saved for another number of portions, moved, deleted and brought back, replaced, sent and saved in a file.
- [x] For another number of portions the note stays word for word, and the page says so.
- [x] The pages before sending and before keeping a recipe show the note. Nothing in it can be tapped.
- [x] A cooked pot leads to its recipe.
- [x] The privacy policy names notes.

### M4 Barcode, own foods, a single recipe, saving to a file

#### M4.1 Scan a barcode

**Note, 2026-12-31:** the maintainer approved the package, the connection and the contact address (D-039). What needs a real phone below is open.

**Goal:** The camera reads the number on a package, on the phone itself.

**Screens:** Scan · **Needs:** M2.8 · **Tier:** standard, needs a real phone · **Gate:** D

**Build:** First a small test of the proposed scanner package on real phones, then the page. "Type the number instead" always works.

**Accepted when:**

- [ ] Read within 3 seconds in kitchen light, on two different phones: an EAN-13, an EAN-8 and a UPC-A code, flat and on a round can.
- [ ] The number is checked: 2900000000018 is accepted, 2900000000017 is refused with a plain message.
- [ ] The app asks only for the camera. The camera part's request for the **microphone** is removed; the permission check of M2.1 proves it.
- [ ] The camera is asked for only when the page opens. After a "no" the page offers typing the number.
- [ ] No Google Play services in the build; the licence script shows it.
- [ ] The camera stops when the page closes or the app goes to the background.

**The maintainer:** Scans five packages at home and says what failed.

#### M4.2 Look the product up and check it

**Goal:** Values from Open Food Facts, checked by the user before they count.

**Screens:** ScanCheck, ScanMissing, ScanOffline · **Needs:** M4.1, M2.9 · **Tier:** strong, outside data · **Gate:** S

**Build:** Lookup with the current interface version (v3), own table for products, credit with link, the three pages.

**Accepted when:**

- [ ] The request holds the barcode, app name, version and a contact address of the project, and nothing else; a test compares the whole request.
- [ ] The page says truthfully what the other side sees, including the phone's internet address.
- [ ] Missing salt shows as "not in the list" and is stored as no value, never 0. Values given only per portion are not taken as values per 100 g. Energy only in kJ is converted: 1,891 kJ are 452 kcal.
- [ ] Broken, huge or nonsensical answers (negative, 900 g fat per 100 g, 5,000 kcal) change nothing and are shown as not usable.
- [ ] No connection, a slow one (10 seconds), "too many requests" and "not found" each lead to the right page. The app never asks more than 15 times a minute.
- [ ] A scanned product gets into the day too, in at most 4 taps from the day page.
- [ ] Products stay in their own table and never mix with the basic foods. No product picture is loaded. A known product works without internet.

**The maintainer:** Chooses the contact address, agrees to the first outside connection, and sends Open Food Facts' short usage form.

#### M4.3 Own foods

**Goal:** Type a food in once, use it for ever.

**Screens:** OwnFood, MyFoods, NotFound, FoodInfo (copy and change) · **Needs:** M3.3 · **Tier:** standard · **Gate:** -

**Order:** Built before M3.4, because without it nobody can go on whose food is missing. Left for others: scanning on NotFound and correcting a scanned product (M4.1, M4.2), the bin (M3.4), logged days (M5.3).

**Build:** The form, the list, correcting a scanned product, deleting.

**Accepted when:**

- [ ] An empty protein field is "unknown" in the food and "at least" in a meal; a typed 0 is 0.
- [ ] 60 g carbohydrates and 250 kcal are taken as typed. If the parts per 100 g add up to more than 100 g, the app asks once and lets it stand.
- [ ] Copying Butter and changing it leaves the original alone; the copy says "changed by you".
- [ ] A deleted food that a recipe uses stays in that recipe with its values.
- [ ] Changing an own food shows how many recipes change with it. Logged days never change.
- [ ] NotFound now offers scanning and typing in, with the search word filled in.

#### M4.4 Send one recipe, several or a folder

**Goal:** One file, any messenger.

**Screens:** Send, RecipeMenu (send) · **Needs:** M4.3, M3.2, M3.11 · **Tier:** strong, what leaves the phone · **Gate:** S

**Build:** The file to take along with only what was picked ([`DATA_FORMAT.md`](DATA_FORMAT.md#a-file-for-somebody-else)), used later for the shared collection as well; the phone's share panel, with a little Android code of our own instead of a package.

**Accepted when:**

- [x] The file holds the recipe, its amounts and own foods, and nothing else. A test fills every table with marked words and finds none of them from the diary, body data, targets, device names or settings.
- [x] Values from Open Food Facts stand in their own marked part with the source and its licence. The file to take along has this part since M3.10 (`products`).
- [x] Basic foods are named by their key and carry their values, so the receiver sees the same numbers even with another version of the food file.
- [x] The page says what is in the file before it is sent.
- [x] Several picked recipes or a whole folder go out as one file. Own foods, and foods the sender changed, go along with their values and own weights.
- [x] No new permission; closing the share panel changes nothing.

**Note, 2026-12-31:** built (D-044). Not tried on a real phone or with a real messenger. M4.5 opens the file from the messenger.

#### M4.5 Receive recipes

**Goal:** A tap in the messenger opens the recipe; nothing is saved without a yes.

**Screens:** Receive · **Needs:** M4.4 · **Tier:** strong, untrusted input · **Gate:** -

**Build:** Opening the file from another app, from the share panel, and with "open a file" inside the app; the preview.

**Accepted when:**

- [x] Chili sent from one phone to another shows 628 kcal there too, with an unknown food foreign to the receiver included. Two stores in one test, with the real file between them, stand for the two phones.
- [ ] Tried with at least three real messengers; what each does with the file is written down. Where a tap does not work, sharing the file to the app does.
- [x] Fifty damaged files (cut off, wrong types, huge numbers, a million rows, a newer version, odd characters) never crash, change nothing and get a plain message.
- [x] Text in a file is shown as text only: no link, no formatting, length limited.
- [x] Receiving the same recipe twice keeps one; a different one with the same name is kept beside it as "(2)" (D-046, instead of a question).
- [x] A file with several recipes or a folder shows all of them before anything is saved, and says which ones the receiver has already.
- [x] Nothing the receiver has is ever changed or replaced, also when a recipe or food has the same name.

**Note, 2026-12-31:** built (D-046). Open: the three real messengers, and a real phone. For each messenger, write down whether a tap on the file offers Macromamba, whether sharing it does, and which type and address the app gets.

#### M4.6 Save everything as a file

**Goal:** A way to keep the data before anyone relies on the app.

**Screens:** SaveFile · **Needs:** M3.4, M4.3 · **Tier:** standard · **Gate:** -

**Build:** One file with everything, saved where the user chooses through Android's own window. The switches for "my day" and "weight and target" appear with M5.

**Accepted when:**

- [ ] A test fills every table and column, saves, reads back and compares every value, including "no value", deletion marks and finished weights.
- [x] The numbers on the page are the numbers in the file.
- [ ] A failed save (full disk, folder gone) leaves no half file and says why.
- [x] The page says that anyone can read a file without a password.

#### M4.7 Get data from a file

**Goal:** Move to a new phone, or go back.

**Screens:** Restore · **Needs:** M4.6, M4.5 · **Tier:** strong, can overwrite data · **Gate:** -

**Build:** Preview, "keep and add", "replace", a copy before replacing and a visible way back.

**Accepted when:**

- [ ] The phone has 23 recipes, the file 22: 20 the same, 1 changed, 1 new. "Keep and add" gives 24 recipes, the newer version of the changed one, and the older version in the bin.
- [ ] Adding the same file twice changes nothing the second time.
- [ ] "Replace" first saves a copy; going back gives exactly the state before.
- [ ] A file from every earlier test version can be read. One from a newer app is refused with a plain message.
- [ ] The device id is never taken from a file.
- [ ] Killed at any moment, the app has the old state or the new one, never a mix.

**The maintainer:** Moves the real test data to a second phone or a fresh installation.

#### M4.8 Password for files

**Goal:** A file nobody else can read; the same method later protects the cloud.

**Screens:** FilePass, PassAsk, SaveFile (password) · **Needs:** M4.6, M4.7 · **Tier:** strong, encryption · **Gate:** D, S

**Build:** A maintained encryption package only, no own cryptography; the page; asking for the password when a file is opened.

**Accepted when:**

- [x] The right password gives the same data; a wrong one says so and changes nothing; one changed byte in the file is noticed.
- [x] The name, number of recipes and every text of the test data cannot be found in the locked file.
- [x] The two entries must match. The page says before the button that a forgotten password cannot be recovered.
- [x] Opening takes at most 3 seconds on the slowest supported emulator.
- [x] The password is never in the database, a log or a saved file. It is kept nowhere.
- [x] The package builds in CI from source, without a downloaded ready-made part.

**The maintainer:** Agrees to the encryption package.

### M5 Cooking ahead, the day, targets

#### M5.1 The cooked pot

**Goal:** The app knows how many portions are left.

**Screens:** Cook, Pots, PotEdit, SaveRecipe (cooked now) · **Needs:** M3.4, M3.5 · **Tier:** strong, counts must stay right across devices · **Gate:** -

**Build:** Pots as copies of the recipe at that moment, and every portion taken as its own entry; what is left is always computed.

**What later steps find (D-032):** Every portion eaten has its `day_entry` already, so M5.2 only has to show them. The page is called "Cooked ahead" and opens from Cook and More; M5.2 decides whether it is reached from the day instead. The sentence about the day on the page Cook of the prototype is left out until then. The pots are not in the file to take along (rest of M4.6).

**Accepted when:**

- [ ] 14 portions, 5 taken: 9 left. Half a portion more: 8.5 left. Two more: 6.5 left.
- [ ] A portion from the pot has 524 kcal and 44 g protein. Changing the recipe afterwards changes neither the pot nor a logged portion.
- [ ] "Someone else ate one" counts down and logs nothing. "Throw the rest away" gives 0 left and can be undone.
- [ ] Taking more than is left asks once and never shows a negative number.
- [ ] Setting what is left by hand is stored as a correction, not by rewriting what was eaten.
- [ ] "Amounts just for this pot" leaves the recipe alone.

#### M5.2 The day

**Goal:** What was eaten today, added up.

**Screens:** Day, DayEmpty · **Needs:** M5.1 · **Tier:** strong, the record of what was eaten · **Gate:** M

**Build:** Day entries that keep copies of name, amounts and values; the page with "in the fridge". The tab My day comes into the bar in front of More, for the same reason as Recipes in M3.3.

**What later steps find (D-037):** `DayStore` reads every kind of entry already. The pots on the page, with "I ate one", are there because nothing else can be logged yet; M5.3 puts them on its own page, as in its picture, and adds the words for where other entries come from. The empty page names only pots; its texts change with M5.3 too.

**Accepted when:**

- [ ] Skyr 200 g with banana 120 g (238 kcal), chicken with rice (524) and chili (628) make 1,390 kcal, protein 104 g, fat 31 g, carbohydrates 166 g.
- [ ] Changing the chili's beef to 400 g afterwards leaves the day at 1,390 kcal; a new chili entry has 575.
- [ ] Deleting a recipe, food or pot changes no day.
- [ ] The day belongs to the place where it was logged; an entry at 23:59 and one at 00:01 are on two days, also after a trip to another time zone and on clock-change days.
- [ ] An entry with unknown calories makes the total "at least".
- [ ] Someone who only calculates meals never sees a request to log.

#### M5.3 "What did you eat?"

**Goal:** Log a recipe, a product, a food or just a number.

**Screens:** AddEat, HowMuch, JustNumber, Entry · **Needs:** M5.2, M4.3; scanning joins with M4.2 · **Tier:** standard · **Gate:** -

**Build:** The four pages. Search, Amount and Scan get a second purpose: "add to my day" instead of "put it in the pot".

**Accepted when:**

- [ ] 1½ portions of a soup with 310 kcal are 465 kcal. A single banana of 120 g is 112 kcal. A restaurant meal of 700 kcal has calories only.
- [ ] With that restaurant meal the day shows 2,090 kcal; carbohydrates, fat and protein stay 166, 31 and 104 g with the note that one meal is not in them. A meal entered as calories only is left out of the other sums, so the note takes the place of "at least".
- [ ] "Ate one" on the start of this page takes one portion from the pot and logs it once, also when tapped twice quickly.
- [ ] "I weighed it instead": 400 g of the chili with a finished weight of 1,900 g are 529 kcal. Without a finished weight the app asks for it.
- [ ] An entry can be changed in amount and time and removed with undo; removing a portion from a pot asks whether it goes back into the pot.
- [ ] From an open day the button never leads into a pot, and the other way round.
- [ ] Few taps, counted from the day page: something eaten before, in the same amount, at most 3; one portion of a saved recipe at most 4; a new food at most 5 besides typing its name; a scanned product at most 4 (M4.2). What was eaten recently and often comes first.
- [ ] Somebody without any recipe or pot can do all of this, and nothing on the way asks for one.
- [ ] Calories, carbohydrates, fat and protein of the day are visible at once.

#### M5.4 Earlier days, tester round 4

**Goal:** Look back and add something forgotten.

**Screens:** Days, Day (another day) · **Needs:** M5.3 · **Tier:** standard · **Gate:** -

**Build:** The list, a date picker, opening and changing an earlier day; day data in "save everything".

**Accepted when:**

- [ ] A day without entries shows a dash and "nothing logged", never 0 kcal.
- [ ] The list and the open day show the same total for 400 days of made-up data; the list opens within one second.
- [ ] Adding a meal to last Tuesday changes only that day.
- [x] "Save everything" and "get data" now include days and pots; the full comparison of M4.6 runs again (D-048, `test/data/data_file_days_test.dart`).
- [ ] Tester round 4 (section 5) is passed.

**The maintainer:** Uses pots and day for a few real days.

#### M5.5 Target rules, without screens

**Goal:** The three goals as tested rules, exactly as `RESEARCH.md` describes them.

**Screens:** - · **Needs:** M2.7 · **Tier:** strong, numbers about a person's body · **Gate:** -

**Build:** `lib/domain/targets/`; open points of `RESEARCH.md` closed there first (section 10, 1 to 3).

**Accepted when:**

- [x] Reach a weight: woman, 34, 168 cm, wanted 65 kg, sitting: rest 1,369 kcal, times 1.4 is 1,916.6, shown as about 1,900. Protein is shown, without a target.
- [x] Build muscle: man, 30, 182 cm, 80 kg, sitting, training 3 times (1.6): rest 1,792.5, use 2,868, target 3,228 to 3,348, shown as 3,230 to 3,350 kcal; protein 128 to 176 g.
- [x] Lose fat, keep muscle: the same man at 95 kg who wants 80 kg: 2,868, shown as 2,870 kcal. Slim weight 25 x 1.82² = 82.81, shown and used as 83 kg; protein 182.6, shown as 183 g.
- [x] Build muscle at 110 kg, otherwise the same: rest 2,092.5, use 3,348, shown as 3,350 kcal with nothing added, because the BMI is above 30 (D-049; was 3,710 to 3,830); slim weight 83 kg; protein 133 to 183 g.
- [x] Age 17 gives no suggestion, 18 does. Pregnancy gives none and is not stored anywhere; a test searches the database for it.
- [x] Every number used is in `RESEARCH.md` with a source or as our own choice; a script compares the constants in code with that file.

**The maintainer:** Decides the open points of section 10 that belong to targets.

#### M5.6 Set a target: reach a weight

**Goal:** From "what do you want?" to a number with its reasons.

**Screens:** Goal, AboutYou, Wish, Result, NoTarget, Sources · **Needs:** M5.5, M2.4, M3.8 · **Tier:** standard · **Gate:** -

**Build:** The questions once for all three goals, the result, the studies.

**Accepted when:**

- [x] The example of M5.5 leads to about 1,900 kcal and shows the steps: about 1,370 at rest, about 550 for the day.
- [x] All three goals ask age, sex, height and daily activity; nobody is asked for the same thing twice. Pregnancy is asked only where it applies.
- [x] At 17, or pregnant, NoTarget appears for every goal, also when somebody goes back and changes the goal. Own numbers and everything else keep working.
- [x] The result says "estimate, not medical advice" and is read out by the screen reader with its unit.
- [x] Every study named in `RESEARCH.md` that a result rests on is on the page Sources, our own choices are marked as such.
- [x] Leaving halfway stores nothing.
- [x] With US units (M3.8), weight is typed and shown in pounds and height in feet and inches, stored in kg and cm: 143 lb are 64.9 kg, 5 ft 6 in are 167.6 cm. Switching changes neither the stored values nor the target.

**Notes from M5.5** ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-target-rules)), partly other than the pictures:

- All three goals ask how often somebody trains, with "not at all" as a choice, and then "1–2", "3", "4 or more". "Your day" stays without sport.
- Result promises no weight and no date: the target leads towards 65 kg, slowly, and probably not all the way (`WeightOutlook`).
- The question about pregnancy and the page NoTarget also need words for breastfeeding.
- LowWeight says that the range starts at about 52 kg, but 52 is refused at 168 cm. The weight it offers is rounded up: `lowestTaken`, so 53.
- Words are also missing for too few calories, a wanted weight above today's, numbers that must be a slip, and an age the formula was not made for. Today's weight is asked for only if the rules want it (`MissingAnswers`).
- The search of the database for a pregnancy is repeated with the real pages.

#### M5.7 Set a target: muscle, or less fat

**Goal:** Targets for people who train.

**Screens:** Train, ResultTrain, Lean, ResultLean · **Needs:** M5.6 · **Tier:** standard · **Gate:** -

**Build:** The four pages and changing the slim weight.

**Accepted when:**

- [x] The three examples for trained people in M5.5 appear with exactly these numbers.
- [x] Slim weight says why it was chosen, and after a change to 90 kg the protein for losing fat is 198 g.
- [x] Words stay neutral: nothing calls a person fat or an amount too much.
- [x] A range is shown and read out as a range.

**Notes from M5.5,** partly other than the pictures:

- The chips for training are "not at all", "1–2", "3" and "4 or more". The numbers of the pictures belong to 3.
- ResultLean says that the weight after a few weeks tells whether the target fits. That is too early to judge: in people with overweight who do not train, half of the change takes about a year, and for those who train no source has a number. It needs other words.
- Both results need a neutral sentence that people with weak kidneys should ask a doctor before eating much protein ([`RESEARCH.md`](RESEARCH.md#what-the-rules-cannot-say)).
- Words are missing for a slim weight above the limit (`SlimWeightTooHigh`) and for why nothing is added (`NoSurplus`).

#### M5.8 Own numbers, and the day with a target

**Goal:** See the day against the target, without a lecture.

**Screens:** OwnTarget, DayTarget, GymMeal (target per meal), More (target) · **Needs:** M5.7, M5.4, M3.6 · **Tier:** standard · **Gate:** -

**Build:** Own numbers per day and per meal, the day with calories and, if set, protein, targets in "save everything" (open: it needs the next version of the file, D-051).

**Accepted when:**

- [x] 2,090 of 1,900 kcal shows "190 kcal over your target", in the same neutral colour; no red, no advice.
- [x] With a range of 3,230 to 3,350, a day of 3,000 is 230 below, 3,300 is within, 3,400 is 50 over.
- [x] With a protein target of 183 g, 104 g are shown as 104 of 183 g; the restaurant meal makes it "at least 104 g".
- [x] Per meal: 44 of 50 g protein for the prep in 14 portions. An empty field shows nothing at all.
- [x] A changed target counts from that day on; earlier days keep theirs. Removing it gives the plain day back.

**The maintainer:** Sets a target and uses it for a few days.

#### M5.9 The tab the app opens with

**Goal:** Everyone starts where they need to be.

An extra wish of the maintainer.

**Screens:** Settings · **Needs:** M5.2 · **Tier:** light · **Gate:** -

**Accepted when:**

- [ ] "Cook", "Recipes" and "My day" can be chosen; without a choice it is "Cook", as before.
- [ ] The choice counts from the next start. The way back leads to the tab the app began with, and from there out of the app.
- [ ] No question at the first start: it would stand between a new user and the first result.

#### M5.10 The last weeks

**Goal:** See how the last weeks went, not only one day.

An extra wish of the maintainer.

**Screens:** Days · **Needs:** M5.4 · **Tier:** standard · **Gate:** -

**Accepted when:**

- [ ] Each week has its average per day, counted over the days that are over and completely known (D-045), and the page says how many days that were.
- [ ] A chart has every day at its place in time; a day without entries is a gap, never 0.
- [ ] No praise and no blame.

**The maintainer:** Approves the pictures before this step begins.

### M6 The same data on own devices through Drive and Nextcloud

#### M6.1 Merging the data of several devices, without a network

**Goal:** Any two or more devices end with the same data, whatever happened before.

**Screens:** - · **Needs:** M5.4, M4.6 · **Tier:** strong, extra high: can lose data · **Gate:** M

**Build:** `lib/domain/sync/`: each device writes only its own files and reads the others'. Tested with made-up devices in memory.

**Accepted when:**

- [x] Three devices, 1,000 random histories, all orders of reading: the results are the same on all, and reading twice changes nothing.
- [x] 9 portions left; phone and tablet each log one without internet: 7 left, not 8.
- [x] The same recipe changed on two offline devices: the newer one is used, the other is kept in the bin as "older version" for 4 weeks. "Newer" is only used when neither device knew the other's change.
- [x] A phone whose clock is a year ahead does not win against a change made later with knowledge of its own.
- [x] Deleted on one, changed on the other at the same time: the changed one stays.
- [x] A device that was away for 6 months brings back nothing that was deleted.
- [x] Two filled devices joined for the first time lose nothing.

**After M6.1:** the seven points hold for the rules in memory (`test/domain/sync/`). What they need is stored since version 5 of the data, see [Who wrote what](DATA_FORMAT.md#who-wrote-what) (D-055).

#### M6.2 What goes into the cloud files

**Goal:** Only what the user agreed to leaves the phone, and it survives a broken transfer.

**Screens:** - · **Needs:** M6.1, M4.8 · **Tier:** strong, health data · **Gate:** S

**From M4.8 (D-056):** a file with a password is version 6, so the next ordinary version is 7.

**Build:** Separate files for recipes and foods, for the day with pots, and for body data and targets; optional password; versions of the format.

**Note from M2.3:** the entry that is left of an erased product, own weight or target still names its barcode, food or day, because its id is made of it ([`DATA_FORMAT.md`](DATA_FORMAT.md), "What stays after erasing"). Such entries go only into the file of their own area, never into a common one, and the text the user agrees to says that they stay.

**Accepted when:**

- [x] With only the first switch on, no word or number from days, pots, weight or targets is in any file; tested with marked data.
- [x] Switching an area off again removes its files from the cloud, and the app says that the provider may keep old versions for a while.
- [x] Setting a password later writes new locked files and deletes the open ones. Another device then asks for the password and overwrites nothing until it has it.
- [x] A half-uploaded or damaged file is ignored, the last good one stays in use, and the app says so.
- [x] A file from a newer app is not touched.

**The maintainer:** Agrees to which data goes where.

#### M6.3 Nextcloud

**Goal:** The user's own server as the meeting place.

**Screens:** Sync, SyncOn (Nextcloud) · **Needs:** M6.2 · **Tier:** strong, sign-in · **Gate:** D, S

**Build:** Sign-in through the browser with an app password of its own, reading and writing files, signing out.

**Where the files lie:** the maintainer wants no folder of each app in the root of his cloud (2027-01-01). The user picks or names a folder above, such as one for all backups, and the app makes its own folder inside it.

**From M6.2 (D-057):** implement `CloudFolder` (`lib/data/cloud_folder.dart`). It maps its errors to the three kinds, has a time limit, finds a file by name right after writing it, and deletes all files of a name.

**Accepted when:**

- [ ] Works against the current and the previous Nextcloud version in a container in CI: write, read, list, replace, delete.
- [ ] Only encrypted addresses (https). A wrong certificate is refused with a plain message.
- [ ] The app password lies in Android's secret store only, and signing out deletes it on the server too. The user's real password is never seen by the app.
- [ ] An address with a subfolder, with a slash at the end, and without "https://" all work.
- [ ] Another device replacing a file at the same moment loses nothing.

**The maintainer:** Tries it with a real Nextcloud.

#### M6.4 Google Drive

**Goal:** The same with the user's own Drive.

**Screens:** Sync, SyncOn (Google Drive) · **Needs:** M6.2, M2.11 · **Tier:** strong, sign-in · **Gate:** D, S

**Build:** Sign-in through the browser, only the permission for the app's own files, reading and writing.

**Where the files lie:** the maintainer wants no folder of each app in the root of his cloud (2027-01-01). The user picks or names a folder above, such as one for all backups, and the app makes its own folder inside it. With `drive.file` the app sees only what it made or what the user picked for it, so how to get a folder above is to be tried in M2.11.

**From M6.2 (D-057):** implement `CloudFolder` (`lib/data/cloud_folder.dart`). It maps its errors to the three kinds, has a time limit, finds a file by name right after writing it, and deletes all files of a name. Drive allows two files with one name, so it keeps the id that the upload returned.

**Accepted when:**

- [ ] The sign-in page asks for `drive.file` and nothing more; a test compares the address.
- [ ] Two devices with the same account see each other's files without any picking.
- [ ] An ended or withdrawn sign-in leads to "sign in again"; nothing is lost and nothing is sent twice.
- [ ] A full Drive, no connection in the middle and "too many requests" are retried later, with growing pauses.
- [ ] Works on an emulator without Google Play services.
- [ ] The sign-in keys lie in Android's secret store only; signing out makes them invalid at Google.

**The maintainer:** Puts the web page and privacy text online, enters both test and release app in the Google project, and submits it for Google's check.

#### M6.5 Turning it on, and off again

**Goal:** A clear yes before anything is sent, and an easy no.

**Screens:** Sync, Consent, SyncPass (cloud), SyncOn, SyncFail, More (devices) · **Needs:** M6.3 · **Tier:** strong, consent for health data · **Gate:** S

**Build:** The pages, the sync rhythm (when the app opens, after changes, on a tap), turning off.

**From M6.2 (D-057):** rounds go on, also with every area off, until `notRemoved` is gone. The page has words for `full`, `signInRefused` and `passwordNotSet`. Both passwords are kept until `setPassword` has answered, in the secret store and in NFC form. `forget()` runs when the folder changes, and the pages are read again on `hasNews`. "Remove device" takes away the files of a lost phone or an old device id. The page with the cooked pots is slower once other days were read: measure it on a phone, and show progress while a new phone is filled.

**Accepted when:**

- [ ] Nothing is sent before "I agree": a test counts zero connections up to that tap.
- [ ] The two switches for day and body data are off at the start. The page names the place and what is sent. The day and time of the yes is stored on the device.
- [ ] Turning it off asks whether the files in the cloud go too, and does what was chosen; the data on the phone stay.
- [ ] Without a password the page says that the provider could read the files; the app suggests one.
- [ ] After 3 days without success SyncFail appears once, and calculating and logging go on as usual.
- [ ] Each connected device is listed with its last contact and can be removed.

#### M6.6 Two devices, tester round 5

**Goal:** Proof that the same data appears on two devices, for both providers.

**Screens:** - · **Needs:** M6.4, M6.5, M5.8 · **Tier:** standard · **Gate:** -

**Build:** A scripted test with two emulators, then real phones; fixes.

**Accepted when:**

- [ ] Both offline: phone changes a recipe and logs a meal, tablet makes a recipe and eats a portion. After both were online, both show the same recipes, days, pots and targets.
- [ ] A week of made-up use with 200 changes per device ends without a difference.
- [ ] A new phone: sign in, and everything is there, including days if that switch was on.
- [ ] One phone copied to another by Android's own transfer: both work side by side as two devices.
- [ ] The same again with a password, and with the second device entering it wrongly first.

**The maintainer:** Uses phone and a second device for some days, with Drive and with Nextcloud.

### M7 One collection shared with others

#### M7.1 Rules of the shared collection, without a network

**Goal:** Recipes and foods together, everything else apart.

**Screens:** - · **Needs:** M6.1, M4.4 · **Tier:** strong, privacy · **Gate:** M, S

**Build:** What belongs to the collection, who changed what, two versions of one recipe, leaving. Uses the format of M4.4 and the merging of M6.1.

**Accepted when:**

- [ ] Marked words from days, pots, body data, targets, notes about the device and recipes outside the collection never appear in a shared file.
- [ ] Own foods and products used by a shared recipe go along; products keep their source and licence note.
- [ ] Changed by both without knowing of each other: both versions are offered; "keep both" makes a second recipe. Until someone chooses, both are kept.
- [ ] Deleted by one person: it goes to the bin of everyone and can be brought back there.
- [ ] Leaving keeps a copy of all recipes with new ids; later changes on either side no longer reach the other.
- [ ] Everything works with three people, not only two. A hostile file from a member changes nothing outside the collection.

#### M7.2 The shared collection on screen

**Goal:** See what the others changed.

**Screens:** Shared, SharedOn, Both, RecipeMenu (shared), Recipes (mark), More (shared) · **Needs:** M7.1, M3.6 · **Tier:** standard · **Gate:** -

**Build:** The pages, tested with a made-up second person.

**Accepted when:**

- [ ] "Kim changed Lasagne: 500 g instead of 400 g minced beef" is computed from the two versions, in all three languages.
- [ ] Both versions of the pancakes stand side by side with who, when, ingredients and calories per portion; "mine", "Kim's" and "keep both" each do exactly that.
- [ ] "Put into our shared recipes" says who will see it. A shared recipe carries its mark everywhere.
- [ ] Someone who shares nothing sees one row in "More" and nothing else.

#### M7.3 Shared collection through Nextcloud

**Goal:** Two people with their own accounts change the same recipe.

**Screens:** Invite, Join (Nextcloud) · **Needs:** M7.2, M6.3, M6.5 · **Tier:** strong, access for other people · **Gate:** S

**Build:** A shared folder made and shared by the app, invite and join, taking someone out.

**Accepted when:**

- [ ] Two accounts on one server: invite, join, change on both sides, each sees the other's change.
- [ ] Two servers: works, or the app says plainly that this server does not allow it. The result is written into the README.
- [ ] Invite says what the other person will see, before the button.
- [ ] Someone taken out no longer gets changes. The page says that copies already made cannot be called back.
- [ ] "All" or picked recipes: exactly those are in the folder.

#### M7.4 Shared collection through Google Drive

**Goal:** The same with two Google accounts, built the way the trial proved.

**Screens:** Invite, Join · **Needs:** M7.3, M6.4, M2.11 · **Tier:** strong, access for other people · **Gate:** S

**Build:** Folder and files, invitation, picking the files in Google's window. Not built if the trial failed and the maintainer chose Nextcloud only.

**Accepted when:**

- [ ] The pass criterion of M2.11 holds inside the app: two changes each way without picking again.
- [ ] Picking the wrong file, only some files, or none leads back with a plain sentence.
- [ ] Signed in with another address than the invited one: the app says which one is needed.
- [ ] What happens on a new phone is exactly what the Join page says.
- [ ] The invited address is used for the invitation and stored nowhere else.

#### M7.5 Two and three people, tester round 6

**Goal:** Proof with separate accounts, for both providers.

**Screens:** - · **Needs:** M7.4 · **Tier:** standard · **Gate:** -

**Build:** Scripted test with several accounts, then two real people; fixes.

**Accepted when:**

- [ ] Two people work for a week with 100 changes each, partly without internet; at the end both have the same collection.
- [ ] A third person joins later and gets everything; one leaves and the other two go on.
- [ ] An own second device beside a shared collection makes no doubles.
- [ ] A search through all shared files finds nothing but recipes and foods.

**The maintainer:** Tries it with a second person.

### M8 Tests and store release

#### M8.1 About, privacy, licences, delete everything

**Goal:** Everything the app owes its users in writing.

**Screens:** About, Sources, More · **Needs:** M5.6, M7.2 · **Tier:** standard · **Gate:** -

**Build:** About, credits with links, the privacy page, the package licences, "delete everything".

**Accepted when:**

- [ ] Both food sources are named with licence and link, and our changes such as translations are named.
- [ ] Each sentence of the privacy page is compared with what the app does; a table names the test for each.
- [ ] "Delete everything" asks twice, offers a file first, and removes data, sign-ins and, if wished, the cloud files. Afterwards the app is like new.
- [ ] The page says that the app is no medical device and gives no medical advice.

**The maintainer:** Has the privacy text and the wording of the targets checked.

#### M8.2 Access for everyone, all languages, both looks

**Goal:** One check over the whole app, after each step checked itself.

**Screens:** all · **Needs:** M8.1, M3.7, M4.7, M5.8, M7.4 · **Tier:** standard · **Gate:** -

**Build:** Pictures of all 105 screens in 3 languages, light and dark, normal and largest text, made automatically; fixes.

**Accepted when:**

- [ ] 105 x 3 x 2 x 2 = 1,260 pictures exist; a tester other than the coder looks at each and no text is cut off or left in another language.
- [ ] With the screen reader alone: cook the chili, log a portion, set a target, send a recipe, save a file.
- [ ] Every button is at least 48 x 48 and has a name; contrast holds everywhere.
- [ ] The word lists of the three languages are compared with `GLOSSARY.md`.

#### M8.3 Corrections from the Polish proofreader

**Goal:** Polish that sounds like Polish.

**Screens:** all (texts) · **Needs:** M3.7, M8.1 · **Tier:** standard · **Gate:** -

**Build:** The proofreader's list for app texts and the 300 most common foods goes in.

**Accepted when:**

- [ ] Every correction is in the app or answered with a reason. The 300 foods lose the mark "translated by software".
- [ ] A corrected name still leads to the same food; search tests of M2.6 pass again.

**The maintainer:** Orders the proofreader and passes on the list.

#### M8.4 Everything at once, tester round 7

**Goal:** The complete test version.

**Screens:** all · **Needs:** M8.2, M7.5, M6.6 · **Tier:** standard, two agents who built none of it · **Gate:** -

**Build:** Every point of `SCOPE.md` on the finished build, on emulators and real phones; fixes.

**Accepted when:**

- [ ] Each row of section 13 is passed on the lowest, a middle and the newest Android version.
- [ ] An update from every earlier test version keeps all data.
- [ ] 1,000 recipes, 5,000 day entries and 500 own foods: every page opens within one second on the slowest supported phone.
- [ ] No connection is made without a function the user turned on; watched over a whole day.
- [ ] No known fault that loses data or shows a wrong number is open.

**The maintainer:** The final test on the own phone, against the list of what was agreed.

#### M8.5 Icon, store texts and drafts of the forms

**Goal:** Everything the store wants to know.

**Screens:** About (icon) · **Needs:** M8.1 · **Tier:** standard · **Gate:** -

**Build:** Icon (in the app since 2026-12-30: the mamba with the bow tie serving a bowl, chosen by the maintainer), store texts and pictures in three languages, drafts for the data safety form, the health declaration and the target age.

**Accepted when:**

- [ ] Each answer in the drafts names the place in the code or test that proves it.
- [ ] Store pictures use made-up data only.
- [ ] The store texts promise nothing about health or losing weight.

**The maintainer:** Approves icon and texts.

#### M8.6 Signed release and download

**Goal:** A version ready for the store and for GitHub.

**Screens:** - · **Needs:** M8.4, M8.5 · **Tier:** strong, signing · **Gate:** S, R

**Build:** Release build, app bundle, download with checksum, instructions for the key.

**Brought forward (D-028):** the app bundle with the upload key and Google Play's internal test, as [`google-play.md`](google-play.md) describes. Still part of this step: the download from GitHub, the final icon and texts (M8.5), and everything below for the release.

**Accepted when:**

- [ ] Before the first test by outside people: a beta goes to them only through a release that the maintainer starts himself; the automatic upload keeps going to the internal test only (D-028).
- [ ] The release has the final app id, the right version number, no test code and only the permissions of the written list.
- [ ] The maintainer makes the key on his own computer; no agent sees it.
- [ ] An installation from GitHub can later be updated, or the README says plainly that store and download are two different installations.
- [ ] Google sign-in works in the release version, which has another signature than the test version.

**The maintainer:** Makes and keeps the release key, signs, tags the release.

#### M8.7 Closed test and store release

**Goal:** Everyone can install it.

**Screens:** - · **Needs:** M8.6, M8.3 · **Tier:** standard · **Gate:** R

**Build:** Closed test, fixes from it, the public release.

**Accepted when:**

- [ ] Every report from the testers is fixed, or answered as an issue.
- [ ] The version from the store installs on a phone that never had a test version, and the first meal works without internet.

**The maintainer:** Opens the store account, finds the testers, sends the forms, presses "release".

