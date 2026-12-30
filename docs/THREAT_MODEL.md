# Threat model

| ID | Asset | Threat | Mitigation | Test or check |
|---|---|---|---|---|
| T-01 | Body data, targets and food diary | They leave the phone without the user knowing | Sharing is off until turned on; the user sees what a shared collection contains; the diary, body data and targets are not part of it (D-011); Android's automatic cloud backup is off for this data (a direct phone-to-phone copy: [`ARCHITECTURE.md`](ARCHITECTURE.md)) | `tools/check-apk.sh` for the backup setting; the rest follows with the code |
| T-02 | Barcode lookup | It tells an outside service more than needed | Only the barcode, the app's name and version and a contact address of the project are sent, no user or device id; no product pictures are loaded | follows with the code |
| T-03 | Shared recipes and collections | A broken or hostile file from somebody else | Treated as untrusted: checked before import, never run, a preview before saving | follows with the code |
| T-04 | The key of the test versions | Somebody else signs an app that phones take as an update of the test version | Only in GitHub's secret store and with the maintainer; one step of one workflow gets it, on demand and for `main` only, never for a pull request. Whoever may write to the repository could still read it ([`TEST_BUILD.md`](TEST_BUILD.md#the-test-key)) | `tools/check-test-apk.sh` compares the key of every test version |
| T-05 | The user's recipes and own foods | A damaged or hostile file picked in "Get data from a file" | At most 32 MiB; every field is checked before anything is shown, and one wrong or unknown field refuses the whole file; a preview and a question; reading only adds, in one transaction; names are only ever shown as text, and no device id is taken from a file (D-029). Android lets the app into the picked file only, and an address that is not of the kind `content:` is refused | `test/data/data_file_test.dart`, `test/screens/data_file_test.dart` |
| T-06 | The file made by "Save as a file" | Somebody else reads it where the user put it | It is not encrypted until step M4.8, and the page says so before saving. It has recipes and own foods only, no diary, body data, settings or device id | `test/data/data_file_test.dart` for the content |

Untrusted input (downloaded files, text from outside, plugin or AI output) is listed here with how it is contained.
