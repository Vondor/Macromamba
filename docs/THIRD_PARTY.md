# Third-party code and dependencies

Every direct dependency, with its licence, why it is needed, and who approved it (a human gate). Indirect and test-only dependencies stay within the licence allowlist below.

## Licence allowlist

MIT, BSD-2-Clause, BSD-3-Clause, ISC, Apache-2.0, Zlib, Unlicense, CC0-1.0, MPL-2.0, LGPL-2.1-or-later, LGPL-3.0-or-later, GPL-3.0-or-later. (Proposed; becomes binding when the maintainer merges it.)

A part under the GPL or LGPL that is not ours is checked first: it can block a later App Store release (`LICENSE-EXCEPTION.md`).

## Direct dependencies

| Name | Version | Licence | Why | Approved (Q-n / D-n) |
|---|---|---|---|---|

## Data (planned, nothing included yet)

| Name | What for | Licence | What it asks of us | Status |
|---|---|---|---|---|
| [Bundeslebensmittelschlüssel (BLS) 4.0](https://blsdb.de/download), Max Rubner-Institut | 7,140 basic foods and dishes, shipped with the app | CC BY 4.0 | Credit the Max Rubner-Institut and name the licence. A `-` in the data means "no value", not zero | proposed |
| [Open Food Facts](https://world.openfoodfacts.org/terms-of-use) | Packaged products by barcode | ODbL (database), DbCL (contents), CC BY-SA 3.0 (pictures) | Credit with a link; derived databases under the same licence. Kept apart from the other data | proposed; needs a legal check |

BLS has no weights for pieces, spoons or cups, so the project needs its own list for them (Q-006).

## Code adapted from other projects

| File | Origin | Licence | Copyright | Approved |
|---|---|---|---|---|
