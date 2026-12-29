# Decisions

One row per decision. Numbers are handed out by the coordinator and never reused. Rephrase the maintainer's words, never quote him; attribute by question number, and say who decided (**Vondor**, or the AI by tool and model, e.g. "decided by Claude (model-name 1.2)").

**Reserved rows.** Every handed-out number exists here as a `Reserved` row (written by the first pull request of a Sprint or phase, plus a spare block for fix agents). A pull request replaces its own row and never appends at the end, so parallel pull requests do not conflict.

| ID | Status | Decision | Source |
|---|---|---|---|
| D-000 | Decided | The project is called **Macromamba** (macros plus mamba); decided by Vondor (2026-12-29). The trademark registers are searched before the release (Q-005). | |
| D-001 | Decided | Code licence **GPL-3.0-or-later with an App Store permission** ([`LICENSE-EXCEPTION.md`](../LICENSE-EXCEPTION.md)), so that an Apple version stays possible; documentation CC-BY-SA-4.0, small configuration files CC0-1.0 (`REUSE.toml`); decided by Vondor (2026-12-29). The text of the permission was written by Claude (claude-opus-5-6) and is checked in the law review of the offer. The first source file brings `LICENSES/GPL-3.0-or-later.txt`, because REUSE rejects a licence text that no file uses. | Q-001, Q-002 |
| D-002 | Decided | Every commit is signed off under the DCO. Agents of the maintainer's team sign off every commit in his own git identity as committer, a standing permission for all his projects (2026-12-18, as in KassenSturz); never in their own or anyone else's name; decided by Vondor (team standard). | AGENTS.md §7.10 |
| D-003 | Decided | Pull requests that touch no human gate are merged by the maintainer's own agent team itself once CI is green, under its rules in Agent-Teams (default for every project, 2026-12-18); every other human gate stays with the maintainer; decided by Vondor (team standard, as KassenSturz D-154). | AGENTS.md §3.2 |
| D-004 | Decided | Build numbers are `MAJOR.YYMMDD.N`, computed from git by `tools/build-version.sh`; no step pull request edits a version file; decided by Vondor (team standard). | AGENTS.md §7.11 |
| D-005 | Decided | **What the app is:** a calculator for home-cooked meals that serves two groups in one app, people who want a quick simple answer and people who train and want exact numbers. Three uses: cooking ahead for days, tracking a day, and cooking ahead plus something extra. Many saved recipes, more nutrients than the basic four; decided by Vondor (2026-12-29). | [`SCOPE.md`](SCOPE.md) |
| D-006 | Decided | **Sharing without a server of ours:** own devices, one collection shared with someone else, and single recipes, through the users' own Google Drive or Nextcloud; decided by Vondor (2026-12-29). | [`SCOPE.md`](SCOPE.md) |
| D-007 | Decided | **Users do not type in every ingredient:** the app brings food data with it; decided by Vondor (2026-12-29). Which sources: proposed by Claude (claude-opus-5-6) in `THIRD_PARTY.md`. | [`THIRD_PARTY.md`](THIRD_PARTY.md) |
| D-008 | Decided | **Optional daily target with three goals:** reach a weight (calculated for the wanted weight, not today's), build muscle, lose fat and keep muscle; decided by Vondor (2026-12-29). | [`RESEARCH.md`](RESEARCH.md) |
| D-009 | Decided | **Protein counts per kg of slim weight,** not of today's weight for someone who carries more fat. The question was raised by Vondor, the rule proposed by Claude (claude-opus-5-6) from the sources in `RESEARCH.md` (2026-12-29); open to correction until the scope is approved. | [`RESEARCH.md`](RESEARCH.md) |
| D-010 | Decided | **Languages:** German, English and Polish; decided by Vondor (2026-12-29). | Q-004 |
| D-011 | Decided | **A shared collection holds recipes and foods only,** never the diary, body data or targets, because those can be health data; decided by Claude (claude-opus-5-6) after a data protection check (2026-12-29); open to correction by the maintainer. | Q-007 |
| D-012 | Decided | **Full scope ordered:** everything in `SCOPE.md`, including the shared collection. Pictures of every screen, light and dark, are approved before app code is written; a trial of the Google Drive sharing may come first. Decided by Vondor (2026-12-29). | Q-004 |
| D-013 | Decided | The pictures of all 105 screens, each in light and dark, are approved as the basis for building; details may still change. Decided by Vondor (2026-12-29). | D-012 |
| D-014 | Decided | **Technology:** Flutter 3.50.4, SQLite through sqflite 2.4.8, material_ui 1.14.0, intl 0.20.3; for tests and code checks sqflite_common_ffi 2.4.8 and flutter_lints 6.0.0; the font Figtree, with OFL-1.1 added to the licence allowlist. Every later package is asked for on its own. Decided by Vondor (2026-12-29), proposed by Claude (claude-opus-5-6). | Q-003 |
| D-015 | Decided | **App ID:** `io.github.vondor.macromamba`, permanent after the first release. Decided by Vondor (2026-12-29), proposed by Claude (claude-opus-5-6). | `BUILD_PLAN.md`, M2.1 |
| D-016 | Decided | **First data format** as described in [`DATA_FORMAT.md`](DATA_FORMAT.md): one file on the phone, unknown stays unknown, deleted things kept for 28 days, a checked copy before every migration. It may change freely until the first test version (M2.10). Decided by Vondor (2026-12-29), proposed by Claude (claude-opus-5-6). | `BUILD_PLAN.md`, M2.3 |
| D-017 | Decided | **Basic foods:** all 7,140 foods of the BLS 4.0 with the nutrient list in [`FOOD_DATA.md`](FOOD_DATA.md). Decided by Vondor (2026-12-29), proposed by Claude (claude-opus-5-6). | Q-009 |
| D-018 | Decided | **A new meal starts with 1 portion**, so that the page says "the whole pot"; a guess such as 4 would give a wrong number that nobody notices. Decided by Claude (claude-opus-5-6), open to correction by the maintainer. | [`ARCHITECTURE.md`](ARCHITECTURE.md#the-unfinished-meal), M2.8 |
| D-019 | Decided | **Starting something new puts the open meal into the bin and offers the way back to it**, on the first page and on that of the new meal, also after a restart. Decided by Claude (claude-opus-5-6), open to correction by the maintainer. | [`ARCHITECTURE.md`](ARCHITECTURE.md#the-unfinished-meal), M2.8 |
| D-020 | Decided | **The finished weight stops counting when the ingredients change** (added, another amount, taken out, put back), because the pot was weighed with other things in it and every value per 100 g would be wrong without a word. The page of the meal says so and offers to weigh again or, for a corrected typing mistake, to keep the old weight with one tap. The number of portions does not matter to it. Decided by Claude (claude-opus-5-6), open to correction by the maintainer. | [`ARCHITECTURE.md`](ARCHITECTURE.md#the-finished-weight), M2.9 |

# Open questions

| ID | Asked by | Question | Options (R = recommended) | Answer |
|---|---|---|---|---|
| Q-001 | Claude | Which licence does the app get? | GPL-3.0-or-later, another open source licence, or not open source | GPL-3.0-or-later (D-001) |
| Q-002 | Claude | Should a later Apple version stay possible? With the GPL this needs an added permission, which is easy only while there is a single author | R: keep it possible | Yes, with an added permission (D-001) |
| Q-003 | Claude | Language, UI toolkit, storage and build tool | R: Flutter and SQLite | R (D-014) |
| Q-004 | Claude | Play Store for everyone, free and without ads? (Languages: D-010) | R: yes; assumed in `SCOPE.md` | R, stated as an assumption in the ordered offer and not corrected (D-012) |
| Q-005 | Claude | What do the trademark registers (DPMA, EUIPO, WIPO) show for the name? | R: search all three before the offer | |
| Q-006 | Claude | Where do the weights for one piece, spoon or cup come from? | R: an own list for the most common foods | |
| Q-007 | Claude | What does a shared collection contain? | R: recipes and foods only, never the diary, body data or targets | R (D-011) |
| Q-008 | Claude | Which formula estimates the energy use of people who train a lot? | see `RESEARCH.md` | |
| Q-009 | Claude | Which foods and nutrients from the BLS file does the app ship? | R: all 7,140 foods with the list in [`FOOD_DATA.md`](FOOD_DATA.md) | R (D-017) |
