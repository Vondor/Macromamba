# Google Play

The way into Google Play's **internal test**, brought forward from step M8.6 of [`BUILD_PLAN.md`](BUILD_PLAN.md) (D-028). Up to 100 invited people can then install Macromamba from the Play Store and get every later version as a normal update.

What the store gets is an **app bundle** (`.aab`). A phone can't install it; Google makes the APK for each phone from it. The first one is uploaded by hand, because Google only then knows the app. After that, every merge into `main` that changes the app can go there by itself.

Moving a version on to a closed test or to everyone is always done by hand in Play Console.

## For the maintainer: the steps in order

### 1. Put the upload key into GitHub

The upload key proves to Google that a new version comes from you. Phones never see it: Google signs what they get with a key of its own (Play App Signing), and can replace a lost upload key.

If you have no upload key yet, make one on your own computer, outside any repository, and keep the file and its password in your password manager:

```sh
keytool -genkeypair -v -storetype PKCS12 -keystore upload.jks -alias upload -keyalg RSA -keysize 4096 -validity 10000
```

The key and everything else that is secret lies in GitHub in the **environment `play`**, not in the repository's own secrets: GitHub opens an environment only for the branches it allows, and `play` allows only `main` (Settings → Environments → play → Deployment branches: selected branches, `main`; no reviewer, so that uploads can run by themselves). In the folder where the file lies, with your file's name in the first line:

```sh
base64 -w0 upload.jks | gh secret set SIGNING_KEYSTORE_B64 --env play -R Vondor/Macromamba
gh secret set SIGNING_STORE_PASSWORD --env play -R Vondor/Macromamba
gh secret set SIGNING_KEY_ALIAS --env play -R Vondor/Macromamba
gh secret set SIGNING_KEY_PASSWORD --env play -R Vondor/Macromamba
```

The last three ask for the value, one after the other: the password of the file, the name of the key in it (`upload` in the command above) and the password of the key. In a file made with the command above both passwords are the same. Never write a password behind the command: it would stay in the terminal's history.

`gh secret list --env play -R Vondor/Macromamba` then shows the names, never the values.

The SHA-256 of the key's certificate, which is no secret, stands in [`tools/upload-certificate.sha256`](../tools/upload-certificate.sha256). A bundle signed with any other key is refused, so a new key needs a new line there, in a pull request.

### 2. Make the first app bundle

Every merge that changes the app makes one, so take the newest green run (step 3), or start one by hand:

```sh
gh workflow run google-play.yml -R Vondor/Macromamba --ref main
```

Or on GitHub: Actions → Google Play → Run workflow, branch `main`. It builds, signs, checks, and tries the app on Android 7 and 16. A start by hand uploads nothing to Google.

### 3. Download it

When the run is green, open it under [Actions → Google Play](https://github.com/Vondor/Macromamba/actions/workflows/google-play.yml), and at the bottom under "Artifacts" download `macromamba-google-play-<version>`. Unpack the zip file: the `.aab` in it is what Google wants. It is kept for 30 days. The artifacts named `not-for-google-play-...` are not checked to the end.

### 4. Create the app in Play Console

[Play Console](https://play.google.com/console) → Create app:

| Field | Value |
|---|---|
| App name | Macromamba |
| Package name, if it asks | `de.serpentsoftware.macromamba`. **It can never be changed** (D-015); otherwise Google takes it from the first bundle |
| Default language | English (United Kingdom), en-GB |
| App or game | App |
| Free or paid | Free |

If it asks about Play App Signing, accept that Google makes and keeps the app signing key.

### 5. The first internal test

1. Test and release → Testing → Internal testing → Create new release.
2. Upload the `.aab` from step 3. The release name fills itself in.
3. Next, then save and publish the release to the internal test.

Google may warn that the **version code is very high**. That is harmless: it is made of the date (26123005 is the sixth build of 30 December 2026), and the limit of 2,100,000,000 is far away.

### 6. Invite the testers

1. Internal testing → Testers → Create email list, with the Google accounts of the testers. Tick the list and save.
2. Copy the link to join the test and send it to them. It appears only when the release is published, and the first time it can take some hours until it works.
3. Each tester opens the link on the phone with the invited account, accepts, and installs Macromamba from the Play Store.

**The Play version starts empty.** It is another app than Macromamba Test, stands beside it and shares no data with it. Recipes, their folders, own foods, scanned packages and own weights of pieces and spoons can be taken along: in Macromamba Test open More → Save or get data and tap "Save the file", then open the same page in the Play version, tap "Get data from a file" and pick that file. What is under "Cooked ahead" is not in the file. A meal that is not saved as a recipe is not in it either, so save it as a recipe first. Keep the test version until everything is there.

### 7. Later versions by themselves

Do this last, once the internal test has worked.

1. In [Google Cloud Console](https://console.cloud.google.com/): create a project, switch on the **Google Play Android Developer API** in it, and create a service account. It needs no role there. Under its Keys → Add key → Create new key → JSON, a file is downloaded.
2. In Play Console → Users and permissions → Invite new users: the e-mail address of the service account. Give it this one app only, with the right to release to testing tracks and nothing for production. This is possible only once the app exists there (step 4).
3. Store the file, and then delete it from the computer:

```sh
gh secret set PLAY_SERVICE_ACCOUNT_JSON --env play -R Vondor/Macromamba < the-downloaded-file.json
```

4. Switch the uploads on:

```sh
gh variable set PLAY_UPLOAD --body on -R Vondor/Macromamba
```

From then on, every merge into `main` that changes the app goes to the internal testers, after the checks of this workflow. The app's tests run before, on the pull request; so before you switch this on, make "All checks" a required check of `main`. To stop that: `gh variable delete PLAY_UPLOAD -R Vondor/Macromamba`.

**While Play Console calls the app a draft, Google refuses these uploads** and the run turns red. Then upload by hand as in step 5 and leave the uploads off until the app is no draft any more. If publishing the internal test is not enough for that, Play Console's dashboard lists what is missing.

## What Google asks about the app

Under App content in Play Console; needed at the latest for a closed test. Right as long as the app asks only for the camera and the internet, for looking up a package:

| Question | Answer |
|---|---|
| Privacy policy | `https://github.com/Vondor/Macromamba/blob/main/docs/privacy.md`. The app links to it under More → Privacy, and both name `dev@serpentsoftware.de` as the private contact |
| Data safety | Saved by the maintainer on 2026-12-31. Data is collected: yes. Encrypted on the way: yes. Accounts: none. Deletion on request: no. The only type is App activity → In-app search history: collected, not shared, not ephemeral, optional, for app functionality. That is the barcode of a package, which a lookup sends to Open Food Facts, only when the user starts it and after the page has said so, without an id; Open Food Facts sees the internet address. Nothing goes to us. Sending recipes came later (M4.4): the user picks the recipes and the app that gets them, and nothing goes to us. Check before the next release whether the form asks about that. Getting recipes (M4.5) changes no answer: the file is read on the phone, nothing leaves it, and no permission came with it |
| Camera | Reads barcodes on the phone; no picture is stored or sent |
| Ads | None |
| Access to the app | Everything works without an account |
| Health apps | **Nutrition and weight management.** The app is no medical device; below the amounts for a day it says so in plain words and to ask a doctor |

Whatever changes [`tools/permissions.txt`](../tools/permissions.txt) or sends something (for example step M6) changes these answers, [`privacy.md`](privacy.md) and the page Privacy in the app (`lib/screens/privacy_page.dart`) too.

## If something goes wrong

| Message | What to do |
|---|---|
| `The upload key is not complete` | Step 1: the message names the missing secrets. |
| `the keystore can't be opened` | The file or its password is not the right one: store both again. |
| `the keystore has no key with the name in SIGNING_KEY_ALIAS` | `keytool -list -keystore upload.jks` shows the name. |
| `could not be signed: does SIGNING_KEY_PASSWORD fit?` | Store the key's password again. |
| `Package not found` | The app is not in Play Console yet, or no bundle was uploaded by hand: steps 4 and 5. |
| `Only releases with status draft may be created on draft app` | See the end of step 7. |
| `The caller does not have permission` | The service account lacks the right in Play Console (step 7), or got it only just now: try again later. |
| `Version code ... has already been used` | Google has this version already, for example uploaded by hand. The next merge has a higher one. |
| `is signed with another key` | The key in the environment `play` is not the one in `tools/upload-certificate.sha256`. |
| Play Console: signed with the wrong key | The first upload decided which upload key counts. Use that key, or ask Google for a reset in Play Console under App signing. |

## How it works

[`google-play.yml`](../.github/workflows/google-play.yml) runs after a merge into `main` that changes more than documentation or tests, and when somebody starts it. Without the upload key it does nothing after a merge and says so; a start by hand fails with a message.

1. `tools/build-aab.sh` builds the bundle with the version of the commit, as `tools/build-apk.sh` does for the APK.
2. In a job of its own, which builds nothing, `tools/sign-aab.sh` puts the upload key in place of the debug key. Only this step gets it; the file is gone when the script ends, also after an error.
3. `tools/check-aab.sh` looks at the key, the id, the name, the version, that no debugger can get in, and, with Google's bundletool, at what comes out of the bundle: no permissions, cloud backup off, the app itself, the foods unchanged.
4. Emulators with Android 7 and 16 start the APK made of this very bundle, put a food into a meal and kill the app.
5. The jobs after the signing compare the file with the one that was checked. Only then is the bundle handed out, and after a merge uploaded, if `PLAY_UPLOAD` is `on`. Only the upload step gets that key.

**Why the emulators run here** and the workflow does not wait for [`ci.yml`](../.github/workflows/ci.yml): after a merge CI starts no emulator. A workflow that starts when another one has ended (`workflow_run`) would also have the secrets when a pull request from outside had started the first, so a small mistake in its conditions could hand them out. This one starts only for code that is merged.

**Two merges shortly after each other** go one after the other. If several wait, only the newest is made; it holds the changes of the others. Do not start an older run again after a newer one has been uploaded.

**Who could read the keys:** only jobs of a workflow that runs on `main` and names the environment `play`. Neither a pull request nor a workflow on another branch can, not even by somebody who may write to the repository; such code would first have to be merged.

CI makes, signs and checks a bundle for every pull request that changes the app too, with a key that is thrown away. On a computer, with Java and `ANDROID_HOME`:

```sh
sh tools/build-aab.sh
sh tools/sign-aab.sh --throwaway build/google-play/macromamba.aab
sh tools/check-aab.sh build/google-play/macromamba.aab build/google-play/certificate.sha256
```
