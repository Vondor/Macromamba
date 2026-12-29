# Architecture

<!-- Keep this current with every structural change; agents read it before planning. -->

## Overview

Flutter with SQLite on the phone, no server (D-014). The parts are designed with the first build steps ([`BUILD_PLAN.md`](BUILD_PLAN.md)). What is already fixed is below.

## Components

| Component | Responsibility | Depends on |
|---|---|---|
| `lib/main.dart`, `lib/app.dart` | Start and the app shell. So far an empty screen with the app's name, light or dark as the phone is set | Flutter, material_ui |
| `lib/domain/nutrition/` | The one place that adds up meals: `Meal` for the pot, a portion, 100 g of the finished dish and a plate; `Nutrients.sum` for a day; `Amount` keeps known, at least, traces and unknown apart; `roundForDisplay` is the only rounding. Results are cases and numbers, never words. Takes any list of nutrients | Dart only |
| `lib/data/` | The store of the user's data: tables, migrations, the one way to write ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Not used by a screen yet | sqflite, `lib/platform/` |
| `lib/platform/` | What needs Android itself: the folder that Android never copies | `MainActivity.kt` |
| `android/` | The Android wrapper: app ID `io.github.vondor.macromamba` (D-015), manifest, launch window | Flutter's Gradle plugin |
| `test/` | Tests of the app and of the check scripts | |
| `tools/` | The checks, the build and the emulator start, the same ones CI runs | |

Calculations and rules go into `lib/domain/`, and whatever needs Android itself behind a small Dart interface in `lib/platform/` ([`BUILD_PLAN.md`](BUILD_PLAN.md) section 2).

## Android build

- **Versions:** Android 7.0 (API 24) is the lowest, API 36 the target; Flutter 3.50.4's own range, written out in `android/app/build.gradle.kts`. CI starts the app on both. The build plan did not fix them; chosen by Claude in step M2.1 and open to change.
- **Version number:** `tools/build-apk.sh` passes the number from `tools/build-version.sh` (D-004) as version name, and `MAJOR * 100000000 + YYMMDD * 100 + N` as Android's version code. The `version` in `pubspec.yaml` is a placeholder.
- **Signing:** the release build is signed with Android's debug key, which each computer makes for itself. Such builds cannot update each other across computers and are not published; the test key comes with step M2.10.
- **Permissions:** the APK holds none, compared with `tools/permissions.txt`. AndroidX's `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`, a permission of the app's own that asks the user for nothing, is removed in the manifest. A package that registers a receiver in code through AndroidX would then crash on Android 12L and older; the line then goes back and the name into the list. The debug and profile builds, for developers only, ask for the internet permission so that Flutter's tools can reach the running app.

## Android's backups and phone-to-phone copy

Cloud backup is off: `allowBackup="false"`, and for Android 12 and later `res/xml/data_extraction_rules.xml` excludes everything from it.

A **direct copy from phone to phone** (when somebody sets up a new phone) is another thing. On Android 11 and lower, `allowBackup="false"` switches it off too. On Android 12 and later, some manufacturers' phones ignore `allowBackup` for it, and we set no rules for it, so Android's default applies: **the copy may take the app's files, databases and settings** to the new phone, though not its cache or its no-backup folder ([Android's documentation](https://developer.android.com/identity/data/autobackup)). The data then goes from the user's old phone to the user's new one, not into a cloud. The app expects this: the phone's own id lies in the no-backup folder, so the new phone gets an id of its own ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Keys and passwords, when they come, must go into the secret store, which such a copy does not carry over.

## Data storage

On the user's phone, with versioned migrations and a copy before each one ([`DATA_FORMAT.md`](DATA_FORMAT.md)). Shared data lies in the user's own Google Drive or Nextcloud, never on a server of the project (D-006).

## Boundaries

Calculating works fully without a network. Only the barcode lookup and the sharing use it. A barcode lookup sends the barcode, the app's name and version and a contact address of the project, but no user or device id.
