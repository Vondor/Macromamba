# The docs folder: a map

Start here instead of reading the big files in full. Each file below has one line saying what it is for. Read only the files your task needs, and only the part you need.

- **The code is the truth.** Where a document and the code disagree, the document is the bug: fix it in your pull request.
- **Decisions: search, don't read.** Look up the numbers your task names, for example `grep -n '^| D-003 ' docs/DECISIONS.md`, and search for the number in later rows too, since a later row can revise an earlier one.
- **Roadmap: read the newest block.** The milestone table is at the top; the last block is the current work.

| File | What it is |
|---|---|
| [`DECISIONS.md`](DECISIONS.md) | The ledger: every decision (D-nnn) and open question (Q-nnn), with who decided it. |
| [`SCOPE.md`](SCOPE.md) | What the finished app does, and what it does not. |
| [`RESEARCH.md`](RESEARCH.md) | Studies behind the calorie and protein targets, the amounts for a day with their sources, and what they do not show. |
| [`ROADMAP.md`](ROADMAP.md) | Milestones and their steps with status and pull request. |
| [`BUILD_PLAN.md`](BUILD_PLAN.md) | Every build step with its tests, order, screens and expected packages. |
| [`FOOD_DATA.md`](FOOD_DATA.md) | What is in the source of the basic foods, how missing values are read, check values, the app's food file, everyday names, weights of pieces, spoons and cups, how the search orders foods, rounding. |
| [`POLISH_NAMES.md`](POLISH_NAMES.md) | For the Polish proofreader (M8.3): the food names the translation is least sure of. |
| [`ARCHITECTURE.md`](ARCHITECTURE.md) | The parts, how they depend on each other, where data lives. |
| [`DATA_FORMAT.md`](DATA_FORMAT.md) | What the app stores, every table and column, and how migrations work. |
| [`TEST_BUILD.md`](TEST_BUILD.md) | How to make a test version, get it onto a phone and update it; the test key. |
| [`google-play.md`](google-play.md) | How a version gets into Google Play's internal test: the maintainer's steps, the upload key, later versions by themselves. |
| [`privacy.md`](privacy.md) | The privacy policy for users, in English and German; the store and the app link to it. |
| [`GLOSSARY.md`](GLOSSARY.md) | The plain words users see, and the internal terms behind them. |
| [`THIRD_PARTY.md`](THIRD_PARTY.md) | Every dependency with its licence, and the licence allowlist. |
| [`THREAT_MODEL.md`](THREAT_MODEL.md) | What we protect, from whom, and what stops each threat. |

Add a line here for every new document.
