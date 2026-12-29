# Threat model

| ID | Asset | Threat | Mitigation | Test or check |
|---|---|---|---|---|
| T-01 | Body data, targets and food diary | They leave the phone without the user knowing | Sharing is off until turned on; the user sees what a shared collection contains; the diary, body data and targets are not part of it (D-011); Android's automatic cloud backup is off for this data (a direct phone-to-phone copy: [`ARCHITECTURE.md`](ARCHITECTURE.md)) | `tools/check-apk.sh` for the backup setting; the rest follows with the code |
| T-02 | Barcode lookup | It tells an outside service more than needed | Only the barcode, the app's name and version and a contact address of the project are sent, no user or device id; no product pictures are loaded | follows with the code |
| T-03 | Shared recipes and collections | A broken or hostile file from somebody else | Treated as untrusted: checked before import, never run, a preview before saving | follows with the code |
| T-04 | The key of the test versions | Somebody else signs an app that phones take as an update of the test version | Only in GitHub's secret store and with the maintainer; one step of one workflow gets it, on demand and for `main` only, never for a pull request. Whoever may write to the repository could still read it ([`TEST_BUILD.md`](TEST_BUILD.md#the-test-key)) | `tools/check-test-apk.sh` compares the key of every test version |

Untrusted input (downloaded files, text from outside, plugin or AI output) is listed here with how it is contained.
