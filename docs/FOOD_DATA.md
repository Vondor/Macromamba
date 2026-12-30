# The basic foods: what is in the file, and what the app takes from it

Steps M2.2, M2.5 and M3.1 of [`BUILD_PLAN.md`](BUILD_PLAN.md). The file was downloaded and read on 2026-12-29 by Claude (claude-opus-5-6). The app's own food file is described [at the end](#the-apps-food-file). The maintainer agreed to all foods and the list of nutrients (D-017).

## The source

| | |
|---|---|
| Name | Bundeslebensmittelschlüssel (BLS), version 4.0, December 2025 |
| Publisher | Max Rubner-Institut (MRI), Karlsruhe |
| Page | https://blsdb.de/download (the download link on it changes with every visit) |
| DOI | 10.25826/Data20251217-134202-0 |
| Download | `BLS_4_0_2025_DE.zip`, 14,263,306 bytes, SHA-256 `12b7a6ba62807ec9b301eb276f897dc85f99b2292311618dec3749a12d984c91` |

| File in the zip | What it is | SHA-256 |
|---|---|---|
| `BLS_4_0_Daten_2025_DE.xlsx` | the data, one sheet | `524bbefe25b691f5cb3de7a9f3e27fa2967aebfeabf217d99414ba7806e78c60` |
| `BLS_4_0_Components_DE_EN.xlsx` | codes, names, units and formulas of the nutrients | `359aefcd2086f45e62ff3dbd0c8536306e594a5806ac325d8bf86f484561bdf4` |
| `BLS_4_0_Dokumentation_DE.pdf` | the manual, in German | `6d83913f9b705399f86795a9c3afcb2d0454d1129bfb24ce53da911c5a6a24b6` |

**Licence: CC BY 4.0.** It is stated on the download page, which also asks to name the Max Rubner-Institut as publisher. The manual (section 9.3) names app development as an allowed use, but not the licence. The app therefore shows the citation, the licence with a link, and that we changed the data (we leave out columns, mark unknown values, traces and lower limits, give vitamin B6 in mg, and add Polish names that software translated):

> Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0 — Deutsche Nährstoffdatenbank. Karlsruhe. DOI: 10.25826/Data20251217-134202-0

## Rows, columns and names

- **7,140 foods**, one per row, and 418 columns: code, German name, English name, then three columns for each of 138 nutrients (value, origin, reference), and a note that only 4 foods have.
- **Every food has a German and an English name.** 34 are the same in both languages, such as Tofu. There is no Polish; [ours](#polish-names) is a translation.
- The German names are all different. One English name appears twice (Beetroot stewed: G613152 and X5A9040).
- Names are up to 132 characters long, and three have stray spaces.
- **Codes** are unique and have 7 characters, but 772 of them hold a second letter, such as `V4A6100`. Treat a code as text.
- Values are per **100 g of the edible part**: peel and bones are already taken off.

| Unit per 100 g | Columns | Codes |
|---|---|---|
| kJ | 1 | ENERCJ |
| kcal | 1 | ENERCC |
| g | 91 | WATER, PROT625, FAT, CHO, FIBT, ALC, OA, ASH, NACL, ACEAC, CITAC, LACAC, MALAC, TARAC, POLYL, MANTL, SORTL, XYLTL, MNSAC, GLUS, FRUS, GALS, DISAC, SUCS, MALS, LACS, SUGAR, OLSAC, STARCH, FIBLMW, FIBHMW, FIBINS, FIBSOL, FIBHMWS, FIBHMWI, FASAT, F4:0, F6:0, F8:0, F10:0, F12:0, F14:0, F15:0, F16:0, F17:0, F18:0, F20:0, F22:0, F24:0, FAMS, F14:1CN5, F16:1CN7, F18:1CN7, F18:1CN9, F20:1CN9, F22:1CN9, FAPU, FAPUN3, F18:3CN3, F18:4CN3, F20:5CN3, F22:5CN3, F22:6CN3, FAPUN6, F18:2CN6, F18:2C9T11, F18:3CN6, F20:2CN6, F20:3CN6, F20:4CN6, FAX, AAE9, ALA, ARG, ASP, CYSTE, GLU, GLY, HIS, ILE, LEU, LYS, MET, PHE, PRO, SER, THR, TRP, TYR, VAL, NT |
| µg | 23 | VITA, VITAA, RETOL, CARTB, CAROTPAXB, VITD, CHOCAL, ERGCAL, VITK, VITK1, VITK2, VITB6, BIOT, FOL, FOLFD, FOLAC, VITB12, ID, CU, MN, FD, CR, MO |
| mg | 22 | VITE, TOCPHA, TOCPHB, TOCPHG, TOCPHD, TOCTRA, THIA, RIBF, NIAEQ, NIA, PANTAC, VITC, NA, CLD, K, CA, MG, P, S, FE, ZN, CHORL |

The names behind the codes are in the components file.

## Special values, and how we read them

There are 985,320 values. No number is negative.

| In the file | Count | Meaning in the manual | We read it as |
|---|---|---|---|
| a number, also 0 | 869,501 | the value | the value |
| `-` | 110,083 | no data, not zero | **unknown** |
| empty | 59 | not explained; only zinc | **unknown** |
| `TR` | 1,806 | traces, more than zero | **traces** |
| `<LOD` | 2,733 | too little to detect | **traces** |
| `<LOQ` | 746 | too little to measure | **traces** |
| `<LOD or <LOQ` | 392 | one of the two | **traces** |

"Traces" adds nothing to a total, but the app shows the word and not a 0.

A few numbers carry binary noise, such as 0.006900000000000001. The app gets the 15 digits that a spreadsheet shows: 0.0069.

### Totals that hide a gap

Some columns are always calculated from others, and the file counts a missing part as 0. So **a 0 in the file can mean "unknown"**, and a number can be too low. These rules keep hard rule 12 (`AGENTS.md`). They hold only where the file says that the total was calculated (`Formelberechnung`), which is so for all totals they change.

1. **A total of 0 with an unknown part is unknown.**
2. **A total above 0 is "at least"** where a part is unknown that can weigh much.
3. **A total of 0 is "traces"** where no part is unknown, but one is there in traces or as a number above 0.

| Total | Its parts, for rules 1 and 3 | Parts that make it "at least" (rule 2) | Rule 1 | Rule 2 | Rule 3 |
|---|---|---|---|---|---|
| Salt | sodium | - | 26 | - | 7 |
| Sugar | the single sugars | glucose, fructose, sucrose | 69 | 42 | 50 |
| Carbohydrates | the single sugars, starch | starch, glucose, fructose, sucrose | 56 | 143 | 43 |
| Calories | those of rule 2, for rule 1 only | starch, fat, glucose, fructose, sucrose | 4 | 184 | - |
| Saturated fat | the 13 saturated fatty acids of the file | palmitic (F16:0) and stearic acid (F18:0) | 47 | 22 | 6 |
| Niacin | niacin itself (NIA), tryptophan (TRP) | both | 15 | 72 | 30 |
| Vitamin A | RETOL, CARTB, CAROTPAXB | - | 545 | - | 126 |
| Vitamin D | CHOCAL, ERGCAL | - | 213 | - | 72 |
| Vitamin K | VITK1, VITK2 | - | 227 | - | 53 |
| Folate | FOLFD, FOLAC | - | 253 | - | 27 |

The last three columns count the foods that a rule changes. Examples:

- **Salt:** Topinambur has 0 in the file, but its sodium is `-`.
- **Starch** is `-` in 142 foods, mostly mushrooms, sprouts and some fruit. 27 of them show 0 carbohydrates, such as rocket. Fat is `-` in 3 additives.
- **Main sugars:** glucose, fructose or sucrose is `-` in 86 foods. 18 are spirits such as vodka: the file says 0 carbohydrates although all three are `-`, so carbohydrates are unknown and the calories "at least". For sweet chestnut, sugar, carbohydrates and calories are "at least".
- **Only galactose** is `-` in 24 foods whose sugar is 0 otherwise, such as starches and feta (and in rocket, where starch is `-` too). Their sugar is unknown; we do not assume a 0. Where such a food has carbohydrates (13), the number stays. Where it has 0 (11, cheeses, vinegars and gelatine), they are unknown like the sugar, also if other sugars are there in traces. The calories stay.
- **Niacin:** Appenzeller (M301300) has 0.1 mg in the file because its tryptophan is `-`. The protein in it would add several milligrams.
- **Saturated fat:** in full-fat soya flour (H764400) stearic acid is `-`.
- **Vitamin A, rule 3:** 96 of the 126 foods have a known part above 0, while the file says 0. In 94 of them the parts give at most 0.5 µg, which the source rounds to whole micrograms. In two they give more: 1.67 µg in coated peanuts (H810100) and 2.37 µg in a coconut praline (S581900). Why the file has 0 there is not known. They follow the same rule: "traces" is not exact for them, but does not claim that there is nothing.

What the rules leave as it is, and may be a little too low:

- **Saturated fat** above 0 where only other fatty acids than the two are `-` (2,576 foods). In half of these foods the two make up more than 92 % of the known saturated fat, so little is missing, and marking a third of all foods would hide the marks that matter.
- **Sugar** above 0 where only galactose, maltose or lactose is `-` (676 foods), and carbohydrates and calories with it.
- **Vitamin A, D, K and folate** above 0 with a missing part (1,433, 536, 33 and 1 foods).
- **Calories** where alcohol is `-` (65 foods, nearly all raw fruit, juices or cooked fruit), or organic acids are.
- **Oligosaccharides** are `-` in nearly all foods, so neither carbohydrates nor calories count them as a gap; the same for sugar alcohols.
- **Calories of 0** stay 0 even with traces of protein (5 foods).
- A 0 for **fibre or protein** was measured, set or worked out in another way by the source.

### Another unit: vitamin B6

The file has vitamin B6 in µg, food labels in the EU have mg. `tools/make_foods.py` moves the decimal point by three places in the written number, so nothing is rounded: 168 µg become 0.168 mg. This is the only unit we change.

## Do the calories add up?

4 x protein + 4 x carbohydrates + 9 x fat was compared with the stated calories in the 7,090 foods that have all four numbers. **424 foods are more than 20 % apart**, and each has an explanation. The largest missing part is:

| Reason | Foods | Example |
|---|---|---|
| Fibre (2 kcal per g) | 257 | Himbeere roh |
| Alcohol (7 kcal per g) | 113 | Apfelwein |
| Organic acids (3 kcal per g) | 45 | Johannisbeere rot, roh |
| Rounding (drinks with under 1 kcal) | 5 | Grüntee (Getränk) |
| Sugar alcohols (2.4 instead of 4 kcal per g) | 3 | Sorbit Pulver (E 420) |
| Oligosaccharides (counted twice in the source formula, as carbohydrate and on their own) | 1 | Glukosesirup maltosehaltig |

So the app must show the **stated calories** and never recalculate them from the basic four.

The source's own full formula gives the stated calories in all of these foods (within 1.5 kcal) except one: P560100, Bitterlikör 11 % vol, says 150 kcal where its own values give 162. We keep the stated value. The same for one food that is not among the 7,090, because its fat is only there in traces: R466000, dried apple pectin, says 186 kcal where its values give 182.

In 105 foods, water, protein, fat, carbohydrates, fibre, alcohol, acids and ash add up to more than 105 g per 100 g (highest: fresh yeast, 117 g). The parts come from different measurements. We do not correct this.

<details><summary>All 424 foods, by reason</summary>

- Fibre: C217000 C237000 F081100 F083902 F092100 F092152 F140100 F140132 F140152 F302100 F302152 F302400 F304100 F304152 F306100 F307100 F324902 F340902 F341902 F3A2902 F3A4902 F3B2902 F3B4902 F401100 F408000 F411100 F513100 F514100 F514152 F563100 G081400 G093100 G093132 G093200 G093232 G101152 G101162 G102100 G103100 G104100 G107100 G108100 G109100 G210132 G210232 G210252 G210262 G210282 G211162 G211182 G212152 G213100 G213132 G213152 G213182 G220100 G220132 G220142 G220152 G220162 G221182 G230100 G230142 G230152 G230162 G230182 G250100 G250200 G250400 G280100 G312200 G312232 G312252 G312262 G312282 G321152 G322100 G322142 G322152 G322182 G322200 G322232 G322242 G322252 G322282 G324152 G324182 G332100 G332152 G332162 G332182 G332200 G332232 G332252 G332262 G332902 G342100 G342142 G342152 G342182 G344100 G344132 G344152 G345032 G345902 G346132 G410100 G410132 G410902 G414100 G414132 G420100 G420132 G420152 G420182 G430100 G430132 G430152 G430162 G430182 G431100 G460152 G482100 G482132 G482142 G482152 G482162 G482182 G485082 G485100 G485132 G485142 G485152 G490042 G490100 G490132 G490152 G490162 G490182 G490200 G490232 G490242 G490252 G490262 G490282 G490400 G490500 G491702 G491802 G530100 G530132 G530142 G530152 G530902 G543032 G581132 G583132 G583182 G611100 G611152 G620902 G650100 G650132 G650142 G650152 G650200 G650232 G650242 G650252 G650902 G660100 G660132 G660152 G660162 G660182 G660802 G693100 G710802 G710902 G730902 G995000 H731400 K430100 K430132 K430162 K430182 K702100 K702152 K702182 K702400 K702432 K702902 K703100 K703152 K703182 K703400 K703432 K703902 K713062 K713100 K713142 K713152 K713182 K713400 K713432 K713902 K718902 K724100 K724152 K724182 K724400 K724432 K724902 K740100 K740152 K740182 K740400 K740432 K750100 K750152 K750162 K750182 K750200 K750252 K750262 K750282 K750400 K750432 K750902 N410100 N420900 N440900 N4A0000 N4A1000 N4A2000 N500900 N540100 R161200 R231000 X200650 X2A1140 X530343 X530353 X565043 X566063 X566412 X572512 X5A6010 X5A6020 X5A9050 Y840412 Y847840 Y848912 Y852312 Y853512 Y865312 Y8A3040
- Alcohol: N014000 N316000 N410800 N500800 N630800 N720800 P153000 P154000 P161000 P165000 P166000 P172000 P174000 P177000 P192000 P194000 P195000 P196000 P197000 P1A1100 P1A1110 P1A1130 P1A3000 P1A3110 P1A4000 P219000 P230000 P231000 P232000 P273000 P273100 P281000 P285000 P285100 P287000 P288100 P288300 P288600 P289000 P2A1000 P2A2000 P2A6100 P2A6110 P2A7000 P2A7100 P2B1000 P2B1100 P2B1200 P330000 P341300 P341600 P350000 P353100 P355000 P3A2000 P431000 P432000 P461000 P462000 P463000 P464000 P510000 P530000 P540100 P546000 P550000 P560000 P560100 P571000 P5A1000 P5A2000 P5A5000 P610000 P620000 P640000 P712000 P721000 P722000 P730000 P733000 P740000 P741000 P742000 P743000 P752100 P754100 P7A1000 P7A1100 P7A2000 P7A3000 P7A4000 P8A2000 P8A3000 P9A4000 P9A5000 P9A5100 P9A5110 P9A6000 P9A7000 P9A7100 P9A7110 P9A8000 P9A8100 P9A9000 P9B1000 P9B2000 P9B3000 P9B4000 X365062 X369243 X381063 X497143 Y848160
- Organic acids: F081600 F2B1902 F2C1902 F302600 F321100 F321152 F321600 F322100 F323100 F323152 F402100 F403100 F403600 F406100 F407100 F508100 F511600 F601100 F601300 F601600 F602100 F602300 F602600 G012902 G345042 G345062 G345082 G345100 G345152 G345600 G346100 G346152 G561802 N001000 N311000 N440100 R121000 R122000 R123100 R124000 R551000 R552000 R554000 X3A9000 Y843212
- Rounding: N415000 N416000 N419000 N610100 N611000
- Sugar alcohols: S162000 S341000 S342000
- Oligosaccharides: S151000

</details>

## Ten foods as check values for step M2.5

Per 100 g, read twice: with a spreadsheet library and directly from the raw file.

| Code | German name | English name | kcal | Protein g | Fat g | Carbohydrates g |
|---|---|---|---|---|---|---|
| C133000 | Hafer Flocken | Oat flakes | 348 | 13.22 | 6.65 | 53.3 |
| C352000 | Reis poliert, roh | White rice raw | 351 | 7.931 | 0.62 | 77.1 |
| E111100 | Hühnerei roh | Chicken egg raw | 135 | 13.175 | 9 | 0.34 |
| F110100 | Apfel roh | Apple raw | 58 | 0.424 | 0.5 | 11.7 |
| F503100 | Banane roh | Banana raw | 79 | 1.319 | 0.4 | 15.89 |
| H725100 | Linse reif | Lentil mature | 323 | 23.357 | 1.7 | 44.8 |
| M111300 | Vollmilch frisch, 3,5 % Fett, pasteurisiert | Whole milk, fresh, 3.5 % fat, pasteurised | 62 | 3.55 | 3.49 | 4.03 |
| Q120000 | Olivenöl | Olive oil | 899 | 0 | 99.9 | 0 |
| T410100 | Lachs roh | Salmon raw | 180 | 19.9 | 11.2 | 0 |
| V4A6100 | Hähnchen Brust, ohne Haut, roh | Chicken breast, without skin, raw | 109 | 21.81 | 2.42 | 0 |

## List of nutrients (D-017)

"Has an answer" means a number, "at least" or traces, after the rules above.

| Group | Nutrients | Has an answer |
|---|---|---|
| Always visible | calories, protein, fat, carbohydrates | 99.2 % (carbohydrates) to 100 % |
| With a tap | sugar, saturated fat, fibre, salt | 99.0 to 99.8 % |
| With a tap, only where present | alcohol | 99.1 % |
| Vitamins | A, D, E, K, B1, B2, niacin, pantothenic acid, B6, biotin, folate, B12, C | 91.6 % (K) and 92.3 % (A) to 99.7 % |
| Minerals | potassium, calcium, magnesium, phosphorus, iron, zinc, iodine | 99.2 % or more, iodine 88.1 % |

Left out: single fatty acids, amino acids, single sugars and the rarely used trace elements. They can be added later from the same file. All 7,140 foods are in, including the few additives, because a missing food costs a user more than an extra one.

## The app's food file

`assets/foods/basic-foods.tsv`, made by `tools/make_foods.py` from the data file above, all 7,140 foods with the 29 nutrients of the list. **No row of the source is left out.** Making it needs Python 3 and nothing else; building the app does not need Python, because the file is in the repository:

```
python3 -I tools/make_foods.py BLS_4_0_Daten_2025_DE.xlsx
```

- **Fewer foods or nutrients** need no other app code: a food goes with its reason into `tools/foods/left-out.txt`, a nutrient is taken out of `tools/foods/nutrients.txt`, and the tool runs again. The tests name the numbers and follow.
- **After every run** the SHA-256 that the tool prints goes into `test/make_foods_test.py`, so that the file and the tool's result cannot drift apart unseen.
- **The tool stops** without writing anything if the source has another checksum, an unknown kind of value, another unit, a code twice or a food without a name. A new version of the source is described here first.

### Form

Text in UTF-8, one food per line, tabs between the columns, sorted by code. Lines with `#` at the start are comments. The first other line holds the name and version of the form, the number of foods and the credit; a file with another number of foods is refused. The second holds the titles: `code`, a name per language such as `name:de`, then the nutrients with their unit such as `FE[mg]` (`ug` is µg).

| Written | Meaning |
|---|---|
| `0.9`, `0` | the value per 100 g |
| `-` | unknown |
| `tr` | traces |
| `>=2.9` | at least; never `>=0`, which is `-` |

Why text and not a database: `lib/data/basic_foods.dart` reads it from the APK straight into memory. Nothing is copied to the phone's storage, so nothing there can be half-written, outdated after an update or different on old versions of SQLite; a change shows in a comparison of two versions; and the [search](#how-a-food-is-found) can go through 7,140 names in memory with its own rules for typing errors and letters. The Polish names are in a [file of their own](#polish-names), because this one is generated and they are corrected by hand. The values of a food are read when it is asked for. The file has 1.4 MB, in the APK about 0.45 MB.

A recipe keeps a copy of the name and values ([`DATA_FORMAT.md`](DATA_FORMAT.md)), so a new food file changes none.

### Unknown and traces, counted

As the tool prints it. "Unknown" is what the source leaves open plus the zeros of rule 1. Zinc has 59 empty cells instead of `-`.

| Nutrient | Unknown in the source | Unknown | Traces | At least |
|---|---|---|---|---|
| ENERCC | 0 | 4 | 0 | 184 |
| PROT625 | 0 | 0 | 23 | 0 |
| FAT | 3 | 3 | 25 | 0 |
| CHO | 0 | 56 | 43 | 143 |
| SUGAR | 0 | 69 | 50 | 42 |
| FASAT | 23 | 70 | 6 | 22 |
| FIBT | 14 | 14 | 39 | 0 |
| NACL | 0 | 26 | 7 | 0 |
| ALC | 65 | 65 | 111 | 0 |
| VITA | 6 | 551 | 126 | 0 |
| VITD | 136 | 349 | 72 | 0 |
| VITE | 152 | 152 | 30 | 0 |
| VITK | 373 | 600 | 53 | 0 |
| THIA | 31 | 31 | 43 | 0 |
| RIBF | 23 | 23 | 61 | 0 |
| NIAEQ | 9 | 24 | 30 | 72 |
| PANTAC | 98 | 98 | 32 | 0 |
| VITB6 | 49 | 49 | 70 | 0 |
| BIOT | 466 | 466 | 54 | 0 |
| FOL | 4 | 257 | 27 | 0 |
| VITB12 | 95 | 95 | 115 | 0 |
| VITC | 164 | 164 | 256 | 0 |
| K | 16 | 16 | 3 | 0 |
| CA | 14 | 14 | 5 | 0 |
| MG | 18 | 18 | 9 | 0 |
| P | 27 | 27 | 2 | 0 |
| FE | 22 | 22 | 5 | 0 |
| ZN | 59 | 59 | 0 | 0 |
| ID | 852 | 852 | 60 | 0 |

## Everyday names

`assets/foods/everyday-names.tsv` holds what people call the most common foods in German, English and Polish, because the names of the source are exact and not what anybody would say. It is written by hand (step M2.6, by Claude, claude-opus-5-6): our own choice of foods and words, open to corrections by people who speak the language.

Text in UTF-8 with tabs, sorted by code. The first line that is no comment holds the name and version of the form and the number of foods, the second the languages. Several names stand in one place with `|` between them. **The first one is shown in the app** and belongs to one food only; the others are only found, and several foods may share them ("Hähnchen" for the whole bird and the breast). `test/data/everyday_names_test.dart` checks all of that.

- Names are written as in the middle of a sentence; the app makes the first letter a capital.
- A food without a name here is shown with its name in the food file, in Polish with its [translation](#polish-names). Below an everyday name the name of the food file is always shown, because only that says exactly which food it is; in Polish the translation and below it the original.
- **No name is better than a wrong one.** A name must not promise something with clearly different calories: raw or cooked, dried or fresh, powder or ready, breaded, sweetened, another fat level, with or without skin. If there are both, the first name says which one it is ("dried chickpeas", "hot chocolate powder"). So "pierogi", "kaszanka", "double cream" and "squid" find nothing: the source has only something else that sounds like it. `test/data/names_and_calories_test.dart` compares about 100 names with the calories such a food has.
- The source calls pure back fat (W411000, W412000) "Pork bacon (loin)" in English. These two are found by that name only if all of it is typed.
- Not in the source at all: many spices, such as oregano, marjoram and cumin. They find nothing, and neither do ground paprika, protein powder, black beans and turkey mince. "Cinnamon" and "caraway" find only pastries, bread and sausages that have it in their name; they are not hidden, because people look for those too. In English "paprika" is therefore the vegetable.
- **Beans, chickpeas and lentils:** the plain word belongs to the tinned ones as their second name and to the dried ones further behind, so the tinned come first. Dried ones have about 2.5 times the calories, and few people cook with their dry weight. Whoever types "dried" or "dry" gets the dried ones first.

## Polish names

`assets/foods/polish-names.tsv` has a Polish name for each of the 7,140 foods (step M3.7). **Software translated them** (Claude, claude-opus-5-6) from the German name, with the English one as a check. The recurring parts of the names (raw, drained, fat in dry matter, sauces) came from a word list with the right Polish endings; everything else was translated name by name. Every name was read once. No translation service was used.

Text in UTF-8 with tabs, sorted by code. The first line that is no comment holds the name and version of the form and the number of foods, the second the titles `code` and `pl`. **The file is corrected by hand;** nothing generates it. `lib/data/polish_names.dart` reads it, and only if the app is in Polish. It has 0.36 MB, in the APK about 0.08 MB.

- **In the app:** an everyday name goes first, then the Polish name. Wherever a food is chosen, the original name stands below, because a wrong name leads to a wrong food: in the search results alone in quotation marks, on the page for the amount as "Tłumaczenie automatyczne z „...”" (translated by software from). The page about a food shows both. German and English are as in the source. Eleven words are the same in Polish, such as tofu, and have no such line.
- **The food comes first** in a name, then what was done to it: "Pierś z kurczaka, bez skóry, surowa". "Raw" stands with the part that is raw. Everything that changes the calories is kept: raw, cooked, dried, drained, fat content, skin, breadcrumbs, sugar.
- **German specialities** keep their name with a short explanation: "Leberkäse (pieczeń z farszu)". Where Polish words say it all, no German word stands in brackets.
- **False friends:** German "Kompott" is cooked fruit, "duszone (deser)", and not the Polish drink; a German "Pirogge" is baked and not called "pieróg"; "Most" has alcohol here.
- **Checked by CI** (`test/data/polish_names_test.dart`): every food has a name and every name its food; none is a copy of the original except the eleven words listed there; no two have the same words, in whatever order, and no two are shown under one name; what the German name says about raw, cooked, dried, drained, fat, skin, sugar and so on is in the Polish one, with the same numbers. If a name fails, the list in the failure names it. The test can't tell whether a word is the right one.
- **For a proofreader:** [`POLISH_NAMES.md`](POLISH_NAMES.md) lists the names that are least sure, with the reason.

## How a food is found

`lib/domain/food_search.dart` looks at the everyday names, the name in the app's language (in Polish the translated one) and the original German name. Nothing that is typed leaves the phone or is stored.

**Amounts** beside the food are left out: "500 g flour", "2 tbsp oil", "3 eggs". A number without a unit may say which food it is ("flour 405", "milk 3.5"), so it is left out only if no food has it.

**Amounts in words** at the start are left out too, in all three languages: "some butter", "a pinch of salt", "etwas Butter", "trochę masła". Without this "some" was taken for a mistyped "sole". Alone they are searched like any word, and no name of a food begins with one (`test/data/every_food_test.dart`).

**The same letters.** Capitals, accents and umlauts don't matter: Käse, KAESE and kase are the same. Each word is also compared without its ending, for plurals and Polish cases.

**What fits.** Every word that is typed has to fit a word of one name of the food, or of all its everyday names together ("gouda cheese"). Best first:

1. the word itself, then another form of it;
2. a word that begins like it, better the fewer letters are missing. So "butt" finds Butter before Buttermilk;
3. in German the end of a word (Milch in Buttermilch);
4. the letters somewhere inside of a word. This is a guess and comes after all others.

**One typing mistake** in a word of at least four letters (a letter too many, missing, wrong, or two swapped) is forgiven only if nothing better than a guess was found. So an exact hit always comes before a corrected one. A corrected word counts as the start of a longer one from six letters on; otherwise "cumin" would be curing salt.

**The order.** Each food gets points for its best name, and points for how plain it is; the fewest come first, and among equals the shorter name.

- First comes a food whose main everyday name is exactly what was typed, then one whose whole name in the food file is, then one with another everyday name.
- Words at the start of a name count more than those behind a comma, in brackets or after "with".
- Cooked, frozen, canned, dried and special foods (alcohol-free, vegan) come after plain ones, dishes and cakes after ingredients, and foods on the everyday list before the others.
- A few foods that nearly everybody means (`_staples` in `lib/data/food_catalogue.dart`) come before others that fit as well: "chic" is chicken before chicory.
- Words that say nothing about the values (fresh, organic, chopped, grated) may be left out. A food that has them in its everyday name still comes first.

**Every food can be reached:** a test searches each of the 7,140 by its full name in each language and wants it among the first three.

**The user's own foods** are searched in the same way by the name they were given, and stand before the others where both fit equally well (`lib/app/own_foods.dart`). They are marked "mine".

"Often used" (`lib/domain/often_used.dart`) shows eight foods: the ones this user cooks with, the most used first and among equals the one used last, filled up from a fixed list of our own. Counted are the ingredients of saved recipes and of the open meal, not what was taken out of it. It is read again after every change of the meal. The page that adds a food to the open meal leaves out what is in the pot already, and the next ones take its place; where a new meal begins, all are offered.

Foods that a newer food file no longer has, and deleted own ones, take up no place there.

### How fast it is

A food should be on the screen within 100 ms after a key. `tools/ci/store_check.dart` types into the search page on the emulators of CI. It takes the slowest key up to the drawing (search, building and laying out the page, waiting for the frame) and adds a typical drawing (the median). Only the rows in sight are built.

The slowest single drawing is printed but not judged. The emulators draw without a graphics chip on a shared processor, and with the same code it took between 28 and 78 ms in four runs. So a single key can take longer than 100 ms there; the highest sum of all worst values was 136 ms.

**It measures up to three times** and passes with the first round in which every key was within 100 ms. The limit is the same in each round. Other work on the shared processor can only make a round slower: the search for one letter took between 3 and 56 ms in 15 runs and then once 100 ms, with the same code. What is slow by itself is slow in all three rounds and fails. A wrong answer is never tried again, and each slow round is printed.

It begins when the keyboard is up. The first version of the check typed while the keyboard was still opening and measured more than 400 ms.

An emulator is not a phone, so step M2.10 tries it by hand on a real one.

## Kitchen weights

`assets/foods/kitchen-weights.tsv` says what a piece, a spoon or a cup of 556 foods weighs (step M3.1, D-033): 956 weights, of which 579 are worked out from the source and 377 are our own. Since step M3.2 the app reads it at the start (`lib/data/kitchen_weights.dart`) and suggests these weights, which the user can change ([`ARCHITECTURE.md`](ARCHITECTURE.md#pieces-spoons-and-cups)). Beside each one the app says whether it comes from the USDA or is our own estimate, and what one of it is: a spoon is level, a cup holds 250 ml, a banana is without its peel.

### The source

[FoodData Central](https://fdc.nal.usda.gov/download-datasets) of the U.S. Department of Agriculture (USDA). It is in the public domain, published under CC0 1.0; no permission is needed, and they ask to be named. The maintainer approved its use. Downloaded on 2026-12-30:

| Data | File | Released | SHA-256 |
|---|---|---|---|
| SR Legacy | `FoodData_Central_sr_legacy_food_csv_2018-04.zip` | April 2018, the last one | `b80817294b8850530aaedf2e515c02593b1824f763a0ff356e5c2081643e6fd0` |
| Survey foods (FNDDS 2021-2023) | `FoodData_Central_survey_food_csv_2024-10-31.zip` | October 2024 | `5ccc25ec2777a8982fbb61378a42f415316173eb11e48c9a8ba4cb19f5a4f29c` |
| Foundation Foods | `FoodData_Central_foundation_food_csv_2026-10-29.zip` | October 2026 | `c3158a5d1b758f56ef20ec76d93603d2bf872e739d51f5f3079e3ef46181351a` |

Foundation Foods was only looked at; no weight comes from it. The branded foods were left out, because their data comes from companies.

### Form

After the comments: a line with the name of the format, its version, the number of foods and the citation, a line with the columns, then one row per food and unit, in the order of the food codes.

| Column | Meaning |
|---|---|
| `code`, `unit`, `grams` | the food in `basic-foods.tsv`, the unit, and what one of it weighs |
| `origin` | `own`, or `fdc:` and the id of the food in the source |
| `source_food`, `portion`, `portion_g` | the name of that food, the portion in its own words, and the grams the source gives for it |
| `holds` | how many pieces are in that portion, or how many ml for spoons and cups |
| `note` | `-`, or one or more of these, separated by `; `: `first`, `shows: ...`, `confirmed: ...` |

`first` marks the unit a food opens with where the usual order ([`ARCHITECTURE.md`](ARCHITECTURE.md#pieces-spoons-and-cups)) would be silly. `shows:` lists what the app says about the size of one, as names of `SizeNote`. `confirmed:` gives the reason for a weight outside the usual range. The app refuses a note that it does not know.

The columns of the source are `-` for our own values. So everybody can see which food a weight comes from. Sometimes it is only a similar one, such as wheat flour for spelt flour. All liquid oils take the spoons of olive oil, so that they do not differ by rounding alone.

### Definitions

- **Grams are of the edible part**, like the values of the food: an egg without its shell, a banana without its peel, a cherry without its stone. Tinned food that is drained in the food file is weighed drained.
- **Spoons are level:** a teaspoon is 5 ml, a tablespoon 15 ml. **A cup is 250 ml.** The source's cup has 236.6 ml, its tablespoon 14.8 ml and its teaspoon 4.93 ml, so its weights are converted: `portion_g` / `holds` x 5, 15 or 250. Where it has only a cup, the spoon is worked out from that.
- **Rounding:** below 2 g to 0.1 g, below 10 g to 0.5 g, below 100 g to 1 g, from there on to 5 g. The weights are not more exact than that. One exception: a tablespoon of liquid oil is rounded to 0.5 g, because nothing has more calories per gram. It comes to 13.7 g, so it is 13.5 g and not 14 g.
- **Units:** `piece`, `slice`, `clove`, `teaspoon`, `tablespoon`, `cup`, `can` and `pack`. A food has only those that somebody would use for it. Where sizes differ, one usual size is given.

### Our own values

Written by Claude (claude-opus-5-6), without a source, from what is usual in German, British and Polish kitchens and shops; none was weighed. We use one

- where the source has no such portion, such as quark or a pretzel;
- where American sizes do not fit, such as cucumbers (400 g here, 300 g there), onions, bread slices, sausages, tins and packs;
- where the source's value is hard to believe: a cup of lamb's lettuce would weigh nearly twice as much as one of spinach.

**Spoons of fat are never our own guess**, because a mistake there costs the most calories. A tablespoon is 13.5 g of oil, 14 g of butter, margarine or coconut fat, and 13 g of lard or ghee; a teaspoon is 4.5 g, of butter and margarine 5 g. The first version of the list had 10 g and 3.5 g for all of them, as the plan did; the app would have counted about 30 kcal too little per tablespoon (D-033).

`B782100` is called flatbread and also pita in the search. Its piece of 80 g is a pita. A large loaf, as Turkish bakers make it, weighs several times as much and is its pack, with 400 g; a pack of pitas weighs about the same. Both are our own estimates, and the app says at the piece which one it means. A new unit or a second food for it would have changed the format or the source's data.

Chips, crisps, tortilla chips and salt sticks have no piece, because nobody counts them; they are entered in grams (D-036).

American eggs fit: a large one has 50 g without its shell, a European one of size M weighs 53 to 63 g with it.

### Checks

`test/data/kitchen_weights_test.dart` runs with the other tests: every food exists, no unit twice, only known units, every origin named, the grams follow from the portion and are a plain number above 0, and the examples of the plan. **These fail** unless a note confirms them: a weight outside the usual range of its unit, a tablespoon that is not 2.5 to 3.5 teaspoons, a cup that is not 14 to 19.5 tablespoons, and a spoon or cup with more than 1.45 g per ml. `grep confirmed: assets/foods/kitchen-weights.tsv` lists those, now 34, such as a whole cabbage or a cup of popcorn.

| Unit | Usual range in g | Unit | Usual range in g |
|---|---|---|---|
| teaspoon | 1 to 12 | can | 100 to 450 |
| tablespoon | 3 to 30 | pack | 5 to 500 |
| cup | 15 to 350 | clove | 2 to 6 |
| piece | 1 to 400 | slice | 5 to 60 |

`tools/check_kitchen_weights.py` compares every weight that names the source with the unpacked downloads: id, name, portion and grams. It needs them, so it is run by hand after a change to the list.

## Units and rounding

The one list of nutrients is `Nutrient.all` in `lib/domain/nutrition/nutrient.dart`; the app refuses a food file whose units differ from it. Vitamin B6 is in mg, [converted](#another-unit-vitamin-b6) from the source's µg. Vitamin A is in retinol equivalents (VITA, not VITAA), niacin and folate are the equivalents too (NIAEQ, FOL).

Calories, grams and salt are rounded as in [`BUILD_PLAN.md`](BUILD_PLAN.md) section 6. **Milligrams and micrograms: two decimals below 1, one below 10, whole numbers from 10 on**, everywhere: 0.90 mg, 1.4 mg, 28 mg. Less than half of the last step is "less than 0.01 mg", and "at least" is rounded down.

This follows the European Commission's [guidance on tolerances for nutrition labels](https://food.ec.europa.eu/system/files/2021-11/labelling_nutrition-vitamins_minerals-guidance_tolerances_1212_da.pdf) (December 2012, section 6, table 4; read in the Danish edition), which gives most vitamins and minerals two significant digits. Our own choices, open to change:

- never more than two decimals, so 0.034 mg shows as 0.03 mg;
- never coarser than whole numbers, so 123 mg stays 123 mg;
- the same rule for vitamin A, folate, calcium, phosphorus, magnesium, iodine and potassium, which the guidance gives three digits. It differs only below 100: 12.3 mg shows as 12 mg.
