# Test versions for phones

Step M2.10 of [`BUILD_PLAN.md`](BUILD_PLAN.md). A test version is the app as it will be released, but called **Macromamba Test** and with an id of its own, `io.github.vondor.macromamba.test`. So it stands on a phone beside the later release and shares no data with it.

**Removing the app from the phone deletes the meals in it.** Save everything as a file first: More → Save or get data → Save the file. A meal that is not saved as a recipe is not in it, so save it as a recipe first. In the Play version, the same page gets them from the file. The file stays where you put it, and anyone who gets it can read it unless you set a password. An update keeps them.

## Make one

On GitHub: Actions → Test build → Run workflow, branch `main`. Or:

```sh
gh workflow run test-build.yml -R Vondor/Macromamba --ref main
```

It runs only when somebody starts it, and only for `main` (D-021). When all of it has passed, the run has an artifact `macromamba-test-<version>` with the APK and its SHA-256, for 30 days. What the other artifacts named `not-for-phones-...` hold is not checked to the end. Artifacts of a public repository can be downloaded by everybody who is signed in to GitHub.

## Put it on a phone without a computer

1. In the phone's browser, sign in to GitHub and open [the finished test builds](https://github.com/Vondor/Macromamba/actions/workflows/test-build.yml?query=branch%3Amain+is%3Asuccess). The newest is at the top. In GitHub's own app the files can't be loaded.
2. Open it and, at the bottom under "Artifacts", tap `macromamba-test-<version>`. The browser loads a **zip file**; Android can't install that.
3. Open the zip in the phone's file app (Files, My Files) and unpack it. In it are `macromamba-test-<version>.apk` and a small file with its SHA-256.
4. Tap the APK. The first time, Android asks whether the file app may install apps: allow it, go back and tap the APK again. An update goes the same way.

If the list is empty or the run has no artifacts any more (they are kept for 30 days), [make a new one](#make-one).

## Put it on a phone with a cable

1. On the computer, install `adb` and `gh` (on Kubuntu: `sudo apt install adb gh`), and sign in with `gh auth login`.
2. On the phone, open Settings → About phone, tap "Build number" seven times, and switch on "USB debugging" in the new "Developer options". The names differ a little between phones.
3. Connect the phone and allow the computer on the phone's screen. Then look whether it is there:

```sh
adb devices
```

One line has to end with `device`. If there are several (another phone, an emulator), choose one first, with its number from the start of the line: `export ANDROID_SERIAL=<number>`. It holds until the terminal is closed.

4. Paste this as a whole, in any folder. It takes the newest finished test build of `main` and copies it into the phone's Download folder:

```sh
(
set -e
run=$(gh run list -R Vondor/Macromamba -w test-build.yml -b main -s success -L 1 --json databaseId -q '.[].databaseId')
[ -n "$run" ] || { echo "There is no finished test build yet."; exit 1; }
folder=$(mktemp -d)
gh run download "$run" -R Vondor/Macromamba -p 'macromamba-test-*' -D "$folder"
adb push "$folder"/macromamba-test-*/macromamba-test-*.apk /sdcard/Download/
)
```

It ends with `1 file pushed`.

5. On the phone, open the file app (Files, My Files), go to Download and tap `macromamba-test-<version>.apk`. The first time, Android asks whether the file app may install apps: allow it, go back and tap the APK again. The same steps later update the app and keep the meals.

The computer only copies the file, because some phones let it install apps only with an account of their maker. Where that is no problem, `adb install -r` instead of `adb push`, without the folder at the end, saves the tap.

**If there is no finished build yet**, look whether one is running or has failed: `gh run list -R Vondor/Macromamba -w test-build.yml -L 3`. A running one takes a while; paste the commands again when it is done. If there is none, or its files are gone after 30 days (`no artifact matches` or `no valid artifacts found`), [make one](#make-one).

| Message | What to do |
|---|---|
| `more than one device/emulator` | Choose one with `ANDROID_SERIAL`, as in step 3. |
| `no devices` or `unauthorized` | Look at the phone: it asks for your consent. Otherwise plug the cable in again. |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | The phone has a newer test version already. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | The one on the phone has another key. It can't be updated; removing it deletes its meals. |
| On the phone: the app was not installed | One of the two reasons above, which the phone doesn't name. Compare the versions first (More, at the bottom). |

The version stands in the app at the bottom of More, and in the phone's settings under Apps → Macromamba Test.

## The test key

Android takes an update only if it has the key of the app that is there. The maintainer made the key himself; the file and its password lie with him and as two secrets of the repository, `MACROMAMBA_TEST_KEYSTORE_BASE64` and `MACROMAMBA_TEST_KEYSTORE_PASSWORD` (PKCS12, alias `macromamba-test`). If both are lost, no later version can update the one on a phone. The release gets another key (M8.6).

**Who could read it:** pull requests from forks get no secrets, and no workflow for pull requests asks for these. Whoever may write to the repository could read them with a workflow of their own on a branch; so write access is trust in this key too. Each run prints the SHA-256 of the key's certificate, which is no secret and has to be the same every time.

## How it works

[`test-build.yml`](../.github/workflows/test-build.yml):

1. `tools/build-test-apk.sh` builds the test version, and the same once more with a version code lower by one.
2. In a job of its own, which builds nothing, `tools/sign-test-apk.sh` signs both. Only this step gets the key; the file is gone when the script ends, also after an error. Without the secrets it stops and says so.
3. `tools/check-test-apk.sh` looks at key, id, name and version code, `tools/check-apk.sh` at the rest, among it that there are no permissions.
4. On Android 7 and 16, `tools/update-test.sh` cooks a weighed meal for two in the older one, installs the newer one over it and compares the page of the meal word for word. Then the new one is tried without any data.
5. Only then is this very file handed out.

Both are the same code, so this shows that an update keeps the data, not that a migration is right. **Every change of the data format needs a migration with a copy and a test of its own** ([`DATA_FORMAT.md`](DATA_FORMAT.md#migrations)).

CI tries building, signing and updating for every pull request too, for the emulator's processor only and with a key that is thrown away. On a computer: `sh tools/build-test-apk.sh`, then `sh tools/sign-test-apk.sh --throwaway build/test-build/newer.apk build/test-build/older.apk`.

**The version code** is `YYMMDD` and the counter of the day's merges on `main` ([`ARCHITECTURE.md`](ARCHITECTURE.md#android-build)), so it rises with every merge, also with the second one of a day. A second run for the same commit gives the same number, and Android installs that over the first.
