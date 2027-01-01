# Third-party code and dependencies

Every direct dependency, with its licence, why it is needed, and who approved it (a human gate). Indirect and test-only dependencies stay within the licence allowlist below.

## Licence allowlist

MIT, BSD-2-Clause, BSD-3-Clause, ISC, Apache-2.0, Zlib, Unlicense, CC0-1.0, MPL-2.0, LGPL-2.1-or-later, LGPL-3.0-or-later, GPL-3.0-or-later, and OFL-1.1 for fonts (D-014). (Proposed; becomes binding when the maintainer merges it.)

A part under the GPL or LGPL that is not ours is checked first: it can block a later App Store release (`LICENSE-EXCEPTION.md`).

## Direct dependencies

`tools/check-licenses.sh` compares this table with `pubspec.lock`: the name is the package's name there, the version the locked one (Flutter's version for the parts of the SDK).

| Name | Version | Licence | Why | Approved (Q-n / D-n) |
|---|---|---|---|---|
| Flutter | 3.50.4 | BSD-3-Clause | the framework and Dart 3.14.4 (from Flutter's download server) | D-014 |
| flutter | 3.50.4 | BSD-3-Clause | part of the Flutter SDK: the app | D-014 |
| flutter_localizations | 3.50.4 | BSD-3-Clause | part of the Flutter SDK: texts of Flutter's own parts in German and Polish | D-014 |
| flutter_test | 3.50.4 | BSD-3-Clause | part of the Flutter SDK, tests only | D-014 |
| material_ui | 1.14.0 | BSD-3-Clause | buttons, dialogs, fields | D-014 |
| intl | 0.20.3 | BSD-3-Clause | numbers, dates, plurals | D-014 |
| sqflite | 2.4.8 | BSD-2-Clause | the database; uses the phone's own SQLite | D-014 |
| sqflite_common_ffi | 2.4.8 | BSD-2-Clause | tests only: database tests without a phone | D-014 |
| flutter_zxing | 4.2.0 | MIT | reads barcodes on the phone, brings the camera (below) | maintainer, 2026-12-31 (D-039) |
| cryptography | 2.9.0 | Apache-2.0 | the password for a saved file: Argon2id and XChaCha20-Poly1305 (below) | open: waits for the maintainer (M4.8) |
| flutter_lints | 6.0.0 | BSD-3-Clause | development only: code checks | D-014 |
| Figtree | 2.002 | OFL-1.1 | the font; `assets/fonts/`, the unchanged variable font (upright, weights 300 to 900) and its licence, from [google/fonts](https://github.com/google/fonts) commit `d50d12f162efc7bde4ce60f64b03949c56c9f317`, `ofl/figtree/`. Copyright 2022 The Figtree Project Authors | D-014 |

Each licence was read in step M2.1 (2026-12-29) in the package's own licence file; the SDK parts carry Flutter's `LICENSE`. The licence texts of packages are what Flutter puts into the app for its licence page (step M8.1).

## What comes with these

- **Indirect packages** are not listed one by one; `pubspec.lock` pins them and the check above compares the whole text of each licence file with the texts that were read (`tools/known-licences.txt`). A new or changed text fails until someone has read it. All are BSD-3-Clause, BSD-2-Clause, MIT or Apache-2.0.
- **Flutter's engine** is a part of Flutter and brings its own third-party code, listed in `sky_engine`'s `LICENSE` in the SDK. Its notices are not held against the allowlist: the engine comes with Flutter as approved (D-014), and some of its parts have licences of their own that the allowlist does not name.
- **With flutter_zxing** come, each licence read in its own file on 2026-12-31:
  - in the app, compiled from the package's own copies: [zxing-cpp](https://github.com/zxing-cpp/zxing-cpp) 3.2.1 (Apache-2.0), which reads the barcodes; a part of [zint](https://github.com/zint/zint)'s library with zueci (both BSD-3-Clause), which draws them; stb_image (MIT or public domain). No file is downloaded for it when the app is built.
  - Flutter's own packages `camera` and `image_picker` (BSD-3-Clause; one file of `image_picker` is under Apache-2.0) and what they need; on Android the camera is Google's CameraX from AndroidX (Apache-2.0), without Google Play services. The app does not use `image_picker`; its parts and the permissions that the camera package asks for beyond the camera are taken out of the APK in `android/app/src/main/AndroidManifest.xml`, and `tools/check-apk.sh` fails if they come back.
  - `image` and `archive` (MIT; `LICENSE-other.md` in each names what was ported from elsewhere, under Apache-2.0, BSD, MIT, Zlib and bzip2's own licence, which is like BSD). The app calls neither.
- **cryptography** is written in Dart alone, so nothing of it is built or downloaded for the phone; `cryptography_flutter` is not used. What it needs (`collection`, `crypto`, `ffi`, `meta`, `typed_data`, all Dart's own, BSD-3-Clause) was in the app before. Its licence was read on 2027-01-01; its Poly1305 follows `poly1305-donna-16.h` by Andrew Moon (MIT or public domain), as the package says itself. There are open reports of wrong results in other parts of it, so the app uses two of its algorithms only, whole and not as a stream, and `test/data/locked_file_test.dart` compares both with published values and with a file made by OpenSSL. A new version has to pass these tests.
- **Android parts** (AndroidX, the Kotlin library) come into the APK through Flutter's and the packages' build files from Google's and Maven's repositories, not through `pubspec.lock`; the check does not see them. **One of them our own code uses directly:** `FileProvider` of `androidx.core` 1.13.1 (Apache-2.0), which Flutter brings along, to lend a sent file to the app the user picks (`SentFiles.kt`, D-044). So there is no package for it.
- **Not included: the Material icon font** of the Flutter SDK. Its licence file there is CC-BY-4.0, which the allowlist does not name. The app has icons of our own instead (`lib/widgets/app_icon.dart`), and `tools/check-apk.sh` fails if an icon font is in the APK.
- **For tests only,** the package `sqlite3` (brought by `sqflite_common_ffi`) downloads a ready-built SQLite from its project's GitHub releases when tests run, and checks its hash. It is not in the app.

## Tools of the build

Used in GitHub Actions, not in the app. Actions of GitHub's own `actions/` are not listed.

| Name | Version | Licence | Why | Approved (Q-n / D-n) |
|---|---|---|---|---|
| [r0adkll/upload-google-play](https://github.com/r0adkll/upload-google-play) | 1.1.5, commit `e738b9dd8f2476ea806d921b64aacd24f34515a5` | MIT | Uploads the app bundle to Google Play's internal test. It gets the service account, so it is pinned to the commit; read a new version before changing it | D-028 |
| [bundletool](https://github.com/google/bundletool) | 1.18.3, SHA-256 in `tools/get-bundletool.sh` | Apache-2.0 | Google's own tool, with which `tools/check-aab.sh` looks into the app bundle | D-028 |

## Data

| Name | What for | Licence | What it asks of us | Status |
|---|---|---|---|---|
| [Bundeslebensmittelschlüssel (BLS) 4.0](https://blsdb.de/download), Max Rubner-Institut | 7,140 basic foods and dishes, shipped with the app | CC BY 4.0 | Credit the Max Rubner-Institut, name the licence and say that we changed the data. How: below | in `assets/foods/`; foods and nutrients agreed (D-017) |
| [FoodData Central](https://fdc.nal.usda.gov/download-datasets), U.S. Department of Agriculture (USDA) | Portion weights: what a piece, a spoon or a cup of a food weighs | public domain, CC0 1.0 | Nothing; they ask to be named as the source | 581 weights in `assets/foods/kitchen-weights.tsv` (D-033, D-034) |
| [EFSA](https://www.efsa.europa.eu), Dietary Reference Values (2017) and Overview on Tolerable Upper Intake Levels (2025) | Single numbers: how much of a vitamin, mineral or fibre a day needs, and upper levels | The overview says: "Reproduction is authorised provided the source is acknowledged." | Name EFSA as the source: at the end of the list of nutrients and on the page of each one. No logo, and no text or table of theirs | in `lib/domain/nutrition/daily_amount.dart` (D-027) |
| [WHO](https://www.who.int/news-room/fact-sheets/detail/sodium-reduction), Sodium reduction | One number: the limit for salt | cited as a source; terms not checked | Named with what it is used for | as above |
| Regulation (EU) 1169/2011, Annex XIII | Three numbers: calories, protein, saturated fat | cited as a source; the notice of EUR-Lex could not be opened yet | Named with what it is used for | as above |
| [Open Food Facts](https://world.openfoodfacts.org/terms-of-use) | Packaged products by barcode | ODbL (database), DbCL (contents), CC BY-SA 3.0 (pictures) | Credit with a link; derived databases under the same licence. Kept apart from the other data | asked one product at a time when a barcode is looked up, nothing shipped; without pictures (M4.2, D-039). How: below |

**Credit for the basic foods** (`assets/foods/basic-foods.tsv`, the Polish names in `assets/foods/polish-names.tsv` and the sample in `test/data/basic_foods_sample.tsv`), which the app shows too: on the tab More and on the page that says where a food's values come from (step M2.9; a page of its own follows in M8.1). The texts are in `lib/l10n/`, name `whatWeChangedText`; whoever changes the list below changes them too:

> Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0 — Deutsche Nährstoffdatenbank. Karlsruhe. DOI: 10.25826/Data20251217-134202-0

Licence: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/), text in `LICENSES/CC-BY-4.0.txt`. **What we changed:** 29 of 138 nutrients taken, without origin, references and notes; unknown values, traces and values that are only a lower limit marked, also where the source has a 0; vitamin B6 converted from µg to mg; stray spaces taken out of names; sorted by code; **a Polish name added for every food, which our software translated from the German one** and the Max Rubner-Institut has not checked. All other numbers are the source's own. The rules: [`FOOD_DATA.md`](FOOD_DATA.md). CC-BY-4.0 is a licence for this data only and is not on the allowlist for packages above.

**Kitchen weights** (`assets/foods/kitchen-weights.tsv`): BLS has no weights for pieces, spoons or cups, so there is a list of our own (Q-006, D-033). Its rows with the origin `fdc:` come from the USDA, converted and rounded by us; the other weights are ours, and the USDA is never named for them ([`FOOD_DATA.md`](FOOD_DATA.md#kitchen-weights)). The app names the source on the tab More, and on the page about a food if a weight there comes from it; there and beside each suggestion it calls every other weight our own estimate. It shows:

> U.S. Department of Agriculture, Agricultural Research Service, Beltsville Human Nutrition Research Center. FoodData Central. [Internet]. [cited 2026-12-30]. Available from https://fdc.nal.usda.gov/.

**Open Food Facts:** the app keeps what the user has confirmed in a table of its own (`product`, [`DATA_FORMAT.md`](DATA_FORMAT.md)) and never mixes it with the basic foods. Wherever it shows such values before they are confirmed, and on the page about a product or a food copied from one, it names Open Food Facts, https://world.openfoodfacts.org, and the licences: the [Open Database License 1.0](https://opendatacommons.org/licenses/odbl/1.0/) for the database and the [Database Contents License 1.0](https://opendatacommons.org/licenses/dbcl/1.0/) for its contents. The maintainer approved the connection on 2026-12-31. The file to take along keeps them in a part of its own (`products`), each with the source and the licence (D-042). Open: the project asks those who use its interface to fill in a form, which is up to the maintainer, and a legal check of what the licence asks of files that users pass on.

## Code adapted from other projects

| File | Origin | Licence | Copyright | Approved |
|---|---|---|---|---|
