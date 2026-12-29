# Threat model

| ID | Asset | Threat | Mitigation | Test or check |
|---|---|---|---|---|
| T-01 | Body data, targets and food diary | They leave the phone without the user knowing | Sharing is off until turned on; the user sees what a shared collection contains; the diary and body data are not part of it (Q-007) | follows with the code |
| T-02 | Barcode lookup | It tells an outside service more than needed | Only the barcode is sent, no user or device id | follows with the code |
| T-03 | Shared recipes and collections | A broken or hostile file from somebody else | Treated as untrusted: checked before import, never run, a preview before saving | follows with the code |

Untrusted input (downloaded files, text from outside, plugin or AI output) is listed here with how it is contained.
