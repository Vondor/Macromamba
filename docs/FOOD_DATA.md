# The basic foods: what is in the file

Step M2.2 of [`BUILD_PLAN.md`](BUILD_PLAN.md). The file was downloaded and read on 2026-12-29 by Claude (claude-opus-5-6). The food data is not in this repository yet: the maintainer agrees to it first (Q-009).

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

**Licence: CC BY 4.0.** It is stated on the download page, which also asks to name the Max Rubner-Institut as publisher. The manual (section 9.3) names app development as an allowed use, but not the licence. The app therefore shows the citation, the licence with a link, and that we changed the data (we leave out columns and mark unknown values):

> Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0 — Deutsche Nährstoffdatenbank. Karlsruhe. DOI: 10.25826/Data20251217-134202-0

## Rows, columns and names

- **7,140 foods**, one per row, and 418 columns: code, German name, English name, then three columns for each of 138 nutrients (value, origin, reference), and a note that only 4 foods have.
- **Every food has a German and an English name.** 34 are the same in both languages, such as Tofu. There is no Polish (step M3.7).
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

### Totals that hide a gap

Some columns are always calculated from others, and the file counts a missing part as 0. So **a 0 in the file can mean "unknown"**. These rules keep hard rule 12 (`AGENTS.md`):

1. **Salt** is unknown where sodium is `-`. All 26 such foods have salt 0 in the file, for example Topinambur.
2. **Sugar, saturated fat, vitamin A, vitamin D, folate and niacin** are unknown where the total is 0 and one of their parts is `-`.
3. **Carbohydrates and calories** are marked "at least" where starch is `-` (142 foods, mostly mushrooms, sprouts and some fruit) or fat is `-` (3 additives). 27 of the 142 show 0 carbohydrates, such as rocket.

A total above 0 with a missing part stays as it is. It can be a little too low, and the file does not say by how much.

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

The source's own full formula gives the stated calories in all of these foods (within 1.5 kcal) except one: P560100, Bitterlikör 11 % vol, says 150 kcal where its own values give 162. We keep the stated value.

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

## Proposed list of nutrients (Q-009)

"Has an answer" means a number or traces, after the rules above.

| Group | Nutrients | Has an answer |
|---|---|---|
| Always visible | calories, protein, fat, carbohydrates | practically all foods (fat unknown in 3) |
| With a tap | sugar, saturated fat, fibre, salt | 99.0 to 99.8 % |
| With a tap, only where present | alcohol | 99.1 % |
| Vitamins | A, D, E, K, B1, B2, niacin, pantothenic acid, B6, biotin, folate, B12, C | 92.3 % (A) to 99.7 % |
| Minerals | potassium, calcium, magnesium, phosphorus, iron, zinc, iodine | 99.2 % or more, iodine 88.1 % |

Left out: single fatty acids, amino acids, single sugars and the rarely used trace elements. They can be added later from the same file. All 7,140 foods are proposed, including the few additives, because a missing food costs a user more than an extra one.
