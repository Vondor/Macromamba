# Macromamba

An Android app that tells you what is in the meals you cook, per portion, without typing in nutrition values yourself. No login, and it works without internet; only looking up a scanned package needs it.

## Status

Release stage: **Alpha**. See [`docs/ROADMAP.md`](docs/ROADMAP.md).

## Install

There is nothing to install yet: so far the app only adds up a meal in grams and is tried out by the team. [`docs/SCOPE.md`](docs/SCOPE.md) describes what it will do.

## Build and check

You need Flutter 3.50.4 (exactly; `tools/ci/install-flutter.sh DIR` installs it on Linux), for the APK also the Android SDK (`ANDROID_HOME`) and JDK 17 or later, and for the other checks [`reuse`](https://reuse.software) and [ShellCheck](https://www.shellcheck.net).

```sh
sh tools/check-format.sh      # Dart formatting
sh tools/check-analysis.sh    # static analysis, warnings are errors
sh tools/check-tests.sh       # tests
sh tools/check-licenses.sh    # licences of all packages
reuse lint                    # licence headers
git ls-files -z '*.sh' | xargs -0 shellcheck
sh tools/build-apk.sh         # release APK: build/app/outputs/flutter-apk/
sh tools/check-apk.sh         # its permissions and backup setting
sh tools/smoke-test.sh        # start and close it on a connected phone or emulator
sh tools/restart-test.sh      # on an emulator: start it anew while it opens; deletes the app's data
sh tools/meal-test.sh         # on an emulator: kill it with an open meal; deletes the app's data
sh tools/send-test.sh         # on an emulator: send a recipe as far as the window with the apps; deletes the app's data
sh tools/receive-test.sh      # on an emulator: get a recipe from another app; deletes the app's data
sh tools/build-store-check.sh # a second app that tries the database, for an emulator
sh tools/store-check.sh       # run it there; it deletes the app's data
```

## Contributing

Read [`AGENTS.md`](AGENTS.md) and [`CONTRIBUTING.md`](CONTRIBUTING.md). Security problems: [`SECURITY.md`](SECURITY.md).

## Licence

GPL-3.0-or-later, see [`LICENSE`](LICENSE), with a permission for Apple's App Store in [`LICENSE-EXCEPTION.md`](LICENSE-EXCEPTION.md). Documentation is CC-BY-SA-4.0, small configuration files CC0-1.0; see `REUSE.toml` and `LICENSES/`.
