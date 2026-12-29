# Test versions for phones

Step M2.10 of [`BUILD_PLAN.md`](BUILD_PLAN.md). A test version is the app as it will be released, but called **Macromamba Test** and with an id of its own, `io.github.vondor.macromamba.test`. So it stands on a phone beside the later release and shares no data with it.

**Removing the app from the phone deletes the meals in it.** There is no way yet to save them (step M4.6). An update keeps them.

## Make one

On GitHub: Actions → Test build → Run workflow, branch `main`. Or:

```sh
gh workflow run test-build.yml -R Vondor/Macromamba --ref main
```

It runs only when somebody starts it, and only for `main` (D-021). When all of it has passed, the run has an artifact `macromamba-test-<version>` with the APK and its SHA-256, for 30 days. What the other artifacts named `not-for-phones-...` hold is not checked to the end. Artifacts of a public repository can be downloaded by everybody who is signed in to GitHub.

## Put it on a phone with a cable

1. On the computer, install `adb` and `gh` (on Kubuntu: `sudo apt install adb gh`), and sign in with `gh auth login`.
2. On the phone, open Settings → About phone, tap "Build number" seven times, and switch on "USB debugging" in the new "Developer options". The names differ a little between phones.
3. Connect the phone and allow the computer on the phone's screen.
4. Download the newest test version and install it. The same commands update it later:

```sh
run=$(gh run list -R Vondor/Macromamba -w test-build.yml -s success -L 1 --json databaseId -q '.[0].databaseId')
gh run download "$run" -R Vondor/Macromamba -p 'macromamba-test-*' -D ~/macromamba-test/"$run"
adb install -r ~/macromamba-test/"$run"/*/*.apk
```

| `adb` says | What to do |
|---|---|
| `no devices` or `unauthorized` | Look at the phone: it asks for your consent. Otherwise plug the cable in again. |
| `INSTALL_FAILED_VERSION_DOWNGRADE` | The phone has a newer test version already. |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | The one on the phone has another key. It can't be updated; removing it deletes its meals. |

The phone shows the version in its settings under Apps → Macromamba Test.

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
