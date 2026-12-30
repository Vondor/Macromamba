# Research behind the targets and daily amounts

Every number the app suggests is listed here with its source and with what the source does not show. The sources of the targets were read on 2026-12-29, some only as an abstract (marked); those of the daily amounts on 2026-12-30.

| Claim in the app | Source | What it does not show |
|---|---|---|
| Energy at rest: 10 x weight (kg) + 6.25 x height (cm) - 5 x age, plus 5 for men or minus 161 for women | [Mifflin and others, 1990](https://pubmed.ncbi.nlm.nih.gov/2305711/) (abstract), 498 healthy adults aged 19 to 78 | The value of one person: it was accurate for [about 87% of non-obese and 75% of obese adults](https://pure.psu.edu/en/publications/bias-and-accuracy-of-resting-metabolic-rate-equations-in-non-obes/) (abstract) |
| Times activity: 1.4 to 1.5 for office work, up to 2.0 to 2.4 for hard physical work, plus 0.3 for regular sport | [German Nutrition Society, energy](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Energie-2015.pdf) | How active one person really is; people have to judge that themselves |
| Building muscle: about 360 to 480 kcal (1,500 to 2,000 kJ) more a day to start with, then adjust | [Slater and others, 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6710320/) | That everyone needs a surplus: beginners and people with more body fat can also gain muscle without one |
| Protein: 1.6 g per kg a day, up to 2.2 g as the cautious upper end | [Morton and others, 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/) | A sharp limit: the range of uncertainty is 1.03 to 2.20 g |
| More protein while losing fat | [Helms and others, 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC4033492): 2.3 to 3.1 g per kg of lean mass, for lean competitive bodybuilders | That it applies to people with more body fat |
| Protein is calculated with a normal weight for people who carry more fat | [German Nutrition Society, protein](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Protein-2021.pdf) (uses BMI 22); a [comparison in patients](https://pure.hva.nl/ws/files/26999754/PIIS2405457722000250.pdf) shows that today's weight overestimates the need most at a high BMI | Which weight fits a muscular person; BMI cannot tell muscle from fat |

## How much of a day a portion is (D-027)

For healthy adults who are neither pregnant nor breastfeeding. Where women and men differ, the app takes the higher amount and names the other one behind a tap. In the code: `lib/domain/nutrition/daily_amount.dart`; `test/domain/nutrition/daily_amount_test.dart` holds this table a second time.

- **[DRV]** EFSA, [Dietary Reference Values for nutrients, Summary report](https://www.efsa.europa.eu/sites/default/files/2017_09_DRVs_summary_report.pdf) (2017). Read in the original.
- **[UL]** EFSA, [Overview on Tolerable Upper Intake Levels](https://www.efsa.europa.eu/sites/default/files/2024-05/ul-summary-report.pdf), version 11 (August 2025). Read in the original.
- **[WHO]** [Sodium reduction](https://www.who.int/news-room/fact-sheets/detail/sodium-reduction): less than 2,000 mg sodium a day, which it gives as less than 5 g of salt. Read in the original.
- **[EU]** Regulation (EU) 1169/2011, [Annex XIII](https://eur-lex.europa.eu/legal-content/EN/TXT/?uri=CELEX:32011R1169), part B. **Not yet read in the original**: the page could not be opened; the numbers were read in two copies that agree.

| Nutrient | A day | Women, if less | Upper level | Source, table |
|---|---|---|---|---|
| Calories | 2,000 kcal, only to compare | | | EU |
| Protein | 50 g, only to compare | | | EU; the 0.83 g per kg behind the tap: DRV 3 |
| Saturated fat | 20 g; the EU's reference amount, [used as a limit by our own choice](#our-own-choices-not-from-a-study) | | | EU; EFSA's advice behind the tap: DRV 2 and its text |
| Salt | limit 5 g | | | WHO |
| Fibre | 25 g | | | DRV 2 |
| Vitamin A | 750 µg RE | 650 | 3,000 µg RE, preformed only | DRV 9, 11; UL 3, note e |
| Vitamin B1 | 1.0 mg | | none | DRV 9, 11: 0.1 mg per MJ, times 10 MJ |
| Vitamin B2 | 1.6 mg | | none | DRV 9, 11 |
| Niacin | 16 mg NE | | not comparable | DRV 9, 11: 1.6 mg per MJ, times 10 MJ |
| Pantothenic acid | 5 mg | | none | DRV 9, 11 |
| Vitamin B6 | 1.7 mg | 1.6 | 12 mg | DRV 9, 11; UL 3 |
| Biotin | 40 µg | | none | DRV 9, 11 |
| Folate | 330 µg DFE | | not comparable | DRV 9, 11 |
| Vitamin B12 | 4 µg | | none | DRV 9, 11 |
| Vitamin C | 110 mg | 95 | none | DRV 9, 11 |
| Vitamin D | 15 µg, with hardly any sun on the skin | | 100 µg | DRV 9, 11; UL 3 |
| Vitamin E | 13 mg | 11 | 300 mg, under review at EFSA | DRV 9, 11; UL 3 |
| Vitamin K | 70 µg | | none | DRV 9, 11 |
| Calcium | 1,000 mg (18 to 24 years; then 950) | | 2,500 mg | DRV 5, 7; UL 1 |
| Iodine | 150 µg | | 600 µg | DRV 5, 7; UL 1 |
| Iron | 16 mg (women before menopause; others 11) | | none; only a "safe level" | DRV 5, 7; UL 2 |
| Magnesium | 350 mg | 300 | not comparable | DRV 5, 7 |
| Phosphorus | 550 mg | | none | DRV 5, 7 |
| Potassium | 3,500 mg | | none | DRV 5, 7 |
| Zinc | 11.7 mg, at 600 mg phytate a day | 9.3 | 25 mg | DRV 5, 7; UL 1 |

What the numbers do not show:

- **What one person needs.** They cover nearly everybody, so less is not a lack.
- **Vitamin K:** EFSA means K1 only, the food file counts K1 and K2.
- **Upper levels are about eating that much every day for a long time.** One meal above one proves nothing. EFSA defines the level by the "total chronic daily intake" (UL, page 1), and every warning in the app says so. "Not comparable" means that EFSA counts only what is added to food or in supplements, while the app's value counts all.
- **Vitamin A above 3,000 µg:** EFSA's level is for preformed vitamin A only, which is in foods from animals (DRV, section on vitamin A). The app's value adds the form from plants, so the app says "maybe above the upper limit" and why. That liver has by far the most is read in the app's food file: 19,775 µg in 100 g of raw minced beef liver (U080100). For the form from plants EFSA has no upper level, for lack of data; that does not mean that any amount is safe.
- **Losses in cooking:** the values are those of the ingredients as they were put in.
- **Carbohydrates, sugar, fat and alcohol are not compared:** there is no amount to reach, and the advice on sugar is about added and free sugars, which the food file does not tell apart.

## Our own choices, not from a study

- **10 MJ (about 2,400 kcal) as the day for vitamin B1 and niacin.** EFSA's table 1 has 8.5 to 9.0 MJ for women and 10.5 to 11.2 MJ for men of 18 to 59 at medium activity.
- **600 mg phytate as the step for zinc.** EFSA has four, from 300 to 1,200 mg.
- **Saturated fat: 20 g as a limit.** The EU gives it as a reference amount for labels. EFSA sets no number, because it found no threshold; it advises "as low as is possible within the context of a nutritionally adequate diet" (DRV, section on saturated fatty acids). The app says that the limit is our choice.
- **Salt: below 5 g** is the WHO's own recommendation, not our choice.
- **The words:** under 15 % of a day "a little", from 15 % "some", from 30 % "a good part", from 100 % "a day's worth". 15 % and twice as much are borrowed from the EU's rules for labels, which mean them per 100 g and for their own daily values.

- Calculating the calories for the **wanted** weight instead of today's.
- Suggesting BMI 25 as slim weight, and letting people change it.
- Using about 2.2 g per kg of slim weight for "lose fat, keep muscle". For most people this falls into the range of Helms and others, converted from lean mass.

## Still open

- **Formula for people who train a lot (Q-008).** A [review of formulas in athletes](https://pubmed.ncbi.nlm.nih.gov/37632665/) (abstract) found Mifflin's formula unreliable for them and the one by ten Haaf and Weijs the most precise. That one was made for [recreational athletes aged 18 to 35](https://pmc.ncbi.nlm.nih.gov/articles/PMC4183531), so older users need a check.
- The wording of the targets needs a legal check before a release.
