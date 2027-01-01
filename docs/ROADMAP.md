# Roadmap

| Milestone | Goal | Stage | Status |
|---|---|---|---|
| M0 | Project setup: rules, docs, CI, repository settings | Alpha | in progress |
| M1 | Scope approved, open questions answered, estimate and offer | Alpha | in progress |

## M0: project setup

- M0.1 Rules and docs filled from the template (`AGENTS.md`, `docs/`). Status: in review. PR: #1

- M0.2 CI runs the product's formatter, linter and tests. Status: done, with step M2.1. PR: #2

- M0.3 Repository settings, labels and the `Protect main` ruleset applied (maintainer). Status: open. PR: -

## M1: what we build

- M1.1 Product description ([`SCOPE.md`](SCOPE.md)) approved by the maintainer. Status: done, ordered in full (D-012). PR: #1

- M1.2 Licence settled (D-001, done) and trademark registers searched (Q-005). Status: open. PR: -

- M1.3 Technology, building order and an estimate that a separate planning agent has checked. Status: order, estimate, pictures (D-013) and build steps done; technology approved (D-014). PR: #1

## M2: the first calculation

All steps (M2 to M8) are described in [`BUILD_PLAN.md`](BUILD_PLAN.md).

- M2.1 The empty app with its automatic checks. Status: done. PR: #2

- M2.2 Food file opened and described in [`FOOD_DATA.md`](FOOD_DATA.md). Status: done; list agreed (D-017). PR: #1

- M2.7 The calculation, without screens. Status: done. PR: #3

- M2.3 The database, first version ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Status: done; the maintainer agreed to the first data format (D-016). PR: #4

- M2.4 Look, shared parts, tabs and languages. Status: done. PR: #5

- M2.5 The basic foods in the app ([`FOOD_DATA.md`](FOOD_DATA.md)). Status: done. PR: #6

- M2.6 Find a food ([`FOOD_DATA.md`](FOOD_DATA.md#how-a-food-is-found)). Status: done. PR: #7

- M2.8 Cook a meal ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-unfinished-meal)). Status: done. PR: #8

- M2.9 Everything in it, finished weight, source of the values ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-finished-weight)). Status: done. PR: #9, #11

- M2.10 First test version on a phone ([`TEST_BUILD.md`](TEST_BUILD.md)). Status: the build is done (PR: #10); tester round 1 and its fixes with PR: #12; the maintainer's own try is still open.

## M3: kitchen amounts, many recipes, portions, simple and gym view

- M3.1 Weights of pieces, spoons and cups ([`FOOD_DATA.md`](FOOD_DATA.md#kitchen-weights), D-033). Status: the list is done, 556 foods; a second agent checked every row, and its corrections are in. The maintainer has not looked through it yet. The app uses it since M3.2.

- M3.2 Enter pieces, spoons and cups ([`ARCHITECTURE.md`](ARCHITECTURE.md#pieces-spoons-and-cups), D-034 to D-036). Status: done; a separate agent tested it, and its findings are fixed. It was not tried on a real phone.

- M3.3 Save recipes, change and copy them ([`ARCHITECTURE.md`](ARCHITECTURE.md#saved-recipes)). Status: done; tested by a separate agent. PR: #16

- M3.4 The bin ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-bin), D-031). Status: done; not tried on a real phone yet.

- M3.5 Cooking for several days and comparing portion counts ([`ARCHITECTURE.md`](ARCHITECTURE.md#several-days), D-026). Status: done. PR: #21

- M3.6 The simple view and the gym view ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-simple-view-and-the-gym-view), D-047). Status: built. Round 2 of the testers is open; not tested by a separate agent and not tried on a real phone yet.

- M3.7 Food names in Polish ([`FOOD_DATA.md`](FOOD_DATA.md#polish-names)). Status: done; a second agent translated 200 names back, 1 was another food (limit: fewer than 4). A native speaker has not read them yet. PR: #17

- M3.8 US units, an extra wish outside the ordered scope ([`ARCHITECTURE.md`](ARCHITECTURE.md#metric-and-us-units), D-052). Status: built; not tested by a separate agent and not tried on a real phone yet.

- M3.9 Cook more or less of a recipe, an extra wish ([`ARCHITECTURE.md`](ARCHITECTURE.md#more-or-less-of-a-recipe), D-041). Status: done; not tried on a real phone yet.

- M3.10 Folders in the store and in the file, an extra wish ([`DATA_FORMAT.md`](DATA_FORMAT.md#folders), D-042). Status: done; the new version of the store is not tried on a real phone yet.

- M3.11 Folders for recipes: the pages, an extra wish ([`ARCHITECTURE.md`](ARCHITECTURE.md#folders), D-043). Status: done; not tried on a real phone yet.

- M3.12 A note for each recipe, an extra wish ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-note-of-a-recipe), D-053). Status: built; the new version of the store is not tried on a real phone yet.

- Chart of a meal: bar, plate, bowl or snake, chosen in the settings ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-chart-of-a-meal), D-024). Status: done. PR: #19

- A portion beside what a day needs ([`ARCHITECTURE.md`](ARCHITECTURE.md#a-portion-beside-a-day), D-027). Status: done for one portion. The page of the day has no such comparison, as in its picture (M5.2). PR: #22

## M4

- M4.1 Scan a barcode ([`ARCHITECTURE.md`](ARCHITECTURE.md#scanning-a-package), D-039). Status: built, not tried on a real phone: how fast and from which packages the camera reads is open. A test reads drawn EAN-13, EAN-8 and UPC-A codes.

- M4.2 Look the product up and check it (D-039). Status: built, not tried on a real phone nor against the real Open Food Facts; made from its published source code. A new package gets into the day in 4 taps from its page, a known one in 3. Open for the maintainer: Open Food Facts' usage form. Whether the values are per 100 g or 100 ml is stored since D-048.

- M4.3 Own foods, moved before M3.4 ([`ARCHITECTURE.md`](ARCHITECTURE.md#own-foods)). Status: done; correcting scanned products came with M4.2. PR: #20

- M4.4 Send one recipe, several or a folder ([`ARCHITECTURE.md`](ARCHITECTURE.md#sending-recipes), D-044). Status: built, not tried on a real phone nor with a real messenger; `tools/send-test.sh` tries it on the emulators of CI as far as Android's window with the apps.

- M4.5 Get recipes from a friend ([`ARCHITECTURE.md`](ARCHITECTURE.md#receiving-recipes), D-046). Status: built, not tried on a real phone nor with a real messenger, which the step asks for; `tools/receive-test.sh` tries it on the emulators of CI.

- M4.6, early part: "Save the file" for recipes and own foods ([`DATA_FORMAT.md`](DATA_FORMAT.md#the-file-to-take-along), D-029). Status: done, since D-048 with cooked pots and days; targets and settings in the file and everything else of the step are open.

- M4.7, early part: "Get data from a file", which only adds ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-file-to-take-along), D-029). Status: done; replacing what is on the phone, going back afterwards and everything else of the step are open. Not tried on a real phone yet.
- M4.8 A password for the saved file ([`DATA_FORMAT.md`](DATA_FORMAT.md#with-a-password), D-056). Status: built and tested by a separate agent, which opened the files with an independent program too; on the emulators of CI opening stays under 3 seconds. Not tried on a real phone yet. The password for the cloud is part of M6.5.

## M5

- M5.1 The cooked pot ([`ARCHITECTURE.md`](ARCHITECTURE.md#cooked-pots), D-032). Status: done; not tried on a real phone yet. What was eaten is stored for the day (M5.2).

- M5.2 The day ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-day), D-037). Status: done; a separate agent tested it, and its findings are fixed. It was not tried on a real phone.

- M5.3 What did you eat? ([`ARCHITECTURE.md`](ARCHITECTURE.md#logging-what-was-eaten), D-038). Status: done; a separate agent tested it, and its findings are fixed. It was not tried on a real phone. Scanning a package joined with M4.2.

- M5.4 Earlier days ([`ARCHITECTURE.md`](ARCHITECTURE.md#earlier-days), D-045). Status: done; pots and days are in the file to take along since D-048. Not tested by a separate agent and not tried on a real phone yet.

- M5.5 Target rules, without screens ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-target-rules), D-049). Status: built; not tested by a separate agent yet. Open for the maintainer: Q-008. Some sources could be read only as an abstract or through a tool ([`RESEARCH.md`](RESEARCH.md#sources-of-the-targets)).

- M5.6 and M5.7 Setting a target for a weight, for muscle or for less fat ([`ARCHITECTURE.md`](ARCHITECTURE.md#setting-a-target), D-051). Status: built; not tested by a separate agent and not tried on a real phone yet. Body weight and height also in US units (M3.8).

- M5.8 Own numbers, and the day with a target ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-day-with-a-target), D-051). Status: built; not tested by a separate agent and not tried on a real phone yet. Open: targets in the file to take along.

- M5.9 The tab the app opens with, an extra wish. Status: done; not tried on a real phone yet.

- M5.10 The last weeks, an extra wish ([`ARCHITECTURE.md`](ARCHITECTURE.md#the-last-weeks), D-045). Status: done. Not tested by a separate agent and not tried on a real phone yet.

## M6

- M6.1 Joining the data of several devices, without a network ([`DATA_FORMAT.md`](DATA_FORMAT.md#joining-several-devices), D-050). Status: the rules are built, and since version 5 of the data the phone stores what they need (D-055). No device reads another one yet (M6.3). A separate tester tried them with 80,000 random histories; what it found about pots and saved files is corrected.
- M6.2 The files for the user's own cloud, without a connection ([`DATA_FORMAT.md`](DATA_FORMAT.md), D-057). Status: built and tested by a separate agent; nothing in the app uses them yet, and nothing leaves the phone. Next is M6.3, the connection to Nextcloud.

## M8: tests and store release

- M8.1, early part: the page Privacy under More with the way to [`privacy.md`](privacy.md) and a private contact, because Google Play asks for it. Status: done; the page About, the licences, "Delete everything" and everything else of the step are open. The opening of the browser was not tried on a phone yet.

- M8.6, only Google Play's internal test, brought forward ([`google-play.md`](google-play.md), D-028). Status: build, signing and checks are done; the maintainer's steps in GitHub and Play Console are open. PR: #24

<!-- One line per step with a blank line between items, so parallel steps setting their own status never touch neighbouring lines. -->
