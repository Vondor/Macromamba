# Research behind the targets and daily amounts

Every number the app suggests is listed here with its source and with what the source does not show. The sources of the targets were read on 2026-12-29 and checked again on 2026-12-31 for step M5.5; what was read only in part or in another place is marked. Those of the daily amounts were read on 2026-12-30.

## The claims behind the targets

| Claim in the app | Source | What it does not show |
|---|---|---|
| Energy at rest: 10 x weight (kg) + 6.25 x height (cm) - 5 x age, plus 5 for men or minus 161 for women | [Mifflin and others, 1990](https://pubmed.ncbi.nlm.nih.gov/2305711/) (abstract), 498 healthy adults aged 19 to 78 | The value of one person: it was accurate for [about 87% of non-obese and 75% of obese adults](https://pure.psu.edu/en/publications/bias-and-accuracy-of-resting-metabolic-rate-equations-in-non-obes/) (abstract) |
| Times activity: 1.4 to 1.5 for office work, up to 2.0 to 2.4 for hard physical work, plus 0.3 for regular sport | [German Nutrition Society, energy](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Energie-2015.pdf) | How active one person really is; people have to judge that themselves |
| Building muscle: about 360 to 480 kcal (1,500 to 2,000 kJ) more a day to start with, then adjust | [Slater and others, 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6710320/) | That everyone needs a surplus: beginners and people with more body fat can also gain muscle without one |
| Protein: 1.6 g per kg a day, up to 2.2 g as the cautious upper end | [Morton and others, 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/) | A sharp limit: the range of uncertainty is 1.03 to 2.20 g |
| More protein while losing fat | [Helms and others, 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC4033492): 2.3 to 3.1 g per kg of lean mass, for lean competitive bodybuilders | That it applies to people with more body fat |
| Protein is calculated with a normal weight for people who carry more fat | [German Nutrition Society, protein](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Protein-2021.pdf) (uses BMI 22); a [comparison in patients](https://pure.hva.nl/ws/files/26999754/PIIS2405457722000250.pdf) shows that today's weight overestimates the need most at a high BMI | Which weight fits a muscular person; BMI cannot tell muscle from fat |

## The numbers of the targets

`lib/domain/targets/target_numbers.dart` has these numbers and no others; a test compares both. "Own choice" means that no source gives this number. How they work together: [`ARCHITECTURE.md`](ARCHITECTURE.md#the-target-rules).

| In the code | Number | What it is | Source |
|---|---|---|---|
| `restPerKilogram` | 10 | energy at rest: kcal per kg | [Mifflin](#sources-of-the-targets) |
| `restPerCentimetre` | 6.25 | kcal per cm | [Mifflin](#sources-of-the-targets) |
| `restPerYear` | 5 | kcal less per year of age | [Mifflin](#sources-of-the-targets) |
| `restForMen` | 5 | added for men | [Mifflin](#sources-of-the-targets) |
| `restForWomen` | -161 | added for women | [Mifflin](#sources-of-the-targets) |
| `formulaFromAge` | 19 | youngest person the formula was made from | [Mifflin](#sources-of-the-targets) |
| `formulaToAge` | 78 | oldest one | [Mifflin](#sources-of-the-targets) |
| `spreadOfRest` | 0.1 | most people's energy at rest lies within this share of the result | [Accuracy](#sources-of-the-targets) |
| `sittingTenths` | 14 | mostly sitting: times 1.4 | [EFSA, DGE](#sources-of-the-targets) |
| `standingTenths` | 18 | on one's feet: times 1.8 | [EFSA, DGE](#sources-of-the-targets) |
| `physicalTenths` | 20 | hard physical work: times 2.0, the lower end of DGE's 2.0 to 2.4 | [EFSA, DGE](#sources-of-the-targets) |
| `trainingLowTenths` | 1 | training 1 to 2 times a week: 0.1 more; not at all: nothing | own choice |
| `trainingMediumTenths` | 2 | 3 times: 0.2 more | own choice |
| `trainingHighTenths` | 3 | 4 times or more: 0.3 more | [DGE](#sources-of-the-targets): 0.3 for 30 to 60 minutes 4 to 5 times a week; the same for more often is our own choice |
| `surplusFrom` | 360 | kcal more a day to build muscle: 1,500 kJ | [Slater](#sources-of-the-targets) |
| `surplusTo` | 480 | the upper end: 2,000 kJ | [Slater](#sources-of-the-targets) |
| `proteinFrom` | 1.6 | g of protein per kg a day | [Morton](#sources-of-the-targets); counting it for slim weight is our own choice |
| `proteinTo` | 2.2 | the cautious upper end; also for losing fat | [Morton](#sources-of-the-targets); for losing fat our own choice |
| `lowestBmi` | 18.5 | below it is underweight | [WHO](#sources-of-the-targets); to suggest nothing there is our own choice |
| `slimBmi` | 25 | the top of the normal range | [WHO](#sources-of-the-targets), where it ends just below 25; to use it as slim weight is our own choice |
| `mostSlimBmi` | 30 | the highest slim weight somebody can set, if they weigh as much today | [WHO](#sources-of-the-targets): obesity begins there; as a limit our own choice |
| `noSurplusBmi` | 30 | nothing is added for muscle from here on | own choice, after a remark of [Slater](#sources-of-the-targets) |
| `adultAge` | 18 | no suggestion below | scope of the app, own choice within it: EFSA counts adults from 18 |
| `leastCaloriesWomen` | 1200 | no suggestion below for losing weight or building muscle | [AHA](#sources-of-the-targets) as the lower end of 1,200 to 1,500 for losing weight; as a limit our own choice |
| `leastCaloriesMen` | 1500 | the same for men | [AHA](#sources-of-the-targets) as the lower end of 1,500 to 1,800; as a limit our own choice |
| `veryFewCalories` | 800 | no suggestion below for anybody, also for staying; own numbers below it are marked, never refused | [AHA](#sources-of-the-targets): only in medical care |
| `largeGap` | 750 | kcal below today's use; more is marked as a large step | [AHA](#sources-of-the-targets): 500 or 750 a day; as a mark our own choice |
| `oldestAge` | 100 | above, a slip | own choice |
| `lowestHeight` | 130 | cm; below, a slip | own choice |
| `highestHeight` | 230 | cm; above, a slip | own choice |
| `lowestWeight` | 30 | kg; below, a slip | own choice |
| `highestWeight` | 300 | kg; above, a slip | own choice |
| `mostOwnCalories` | 20000 | kcal of one's own; above, a slip | own choice |
| `mostOwnProtein` | 1000 | g of one's own; above, a slip | own choice |
| `fatShare` | 0.3 | fat as a share of the calories, in an example | [EFSA](#sources-of-the-targets): 20 to 35 %; the 30 % are our own choice |
| `caloriesPerGramProtein` | 4 | kcal per g | [EU](#sources-of-the-targets) |
| `caloriesPerGramCarbs` | 4 | kcal per g | [EU](#sources-of-the-targets) |
| `caloriesPerGramFat` | 9 | kcal per g | [EU](#sources-of-the-targets) |
| `kilojoulesPerKilogram` | 100 | kJ less a day for each kg less in the end | [Hall](#sources-of-the-targets) |
| `kilojoulesPerCalorie` | 4.184 | kJ in one kcal | definition of the unit; to use this one is our own choice |
| `yearsToHalf` | 1 | about half of the change | [Hall](#sources-of-the-targets) |
| `yearsToMost` | 3 | about 95 % of the change | [Hall](#sources-of-the-targets) |
| `wishedCaloriesStep` | 100 | rounding for "reach a weight" | own choice, from the approved pictures |
| `trainingCaloriesStep` | 10 | rounding for people who train | own choice, from the approved pictures |

### Sources of the targets

- **Mifflin:** [Mifflin and others, 1990](https://pubmed.ncbi.nlm.nih.gov/2305711/), 498 healthy adults of 19 to 78. **Abstract only.** It explains 71 % of the differences between people.
- **Accuracy:** [Frankenfield, 2013](https://pubmed.ncbi.nlm.nih.gov/23631843/), **abstract only**: within 10 % of the measured value for 87 % of adults without and 75 % with obesity. An [earlier review](https://pure.psu.edu/en/publications/comparison-of-predictive-equations-for-resting-metabolic-rate-in-/) (abstract only) calls the formula the most reliable of four, with noteworthy errors for single people, and says that older adults were underrepresented.
- **EFSA:** [Dietary Reference Values, Summary report](https://www.efsa.europa.eu/sites/default/files/2017_09_DRVs_summary_report.pdf), read in the original. Counts Mifflin's among five equally valid formulas for healthy adults (section on energy) and uses 1.4, 1.6, 1.8 and 2.0 for a day (table 1, note c), "only a rough indication". Fat 20 to 35 % (table 2). Pregnancy needs 70, 260 and 500 kcal more in its three parts, breastfeeding only with the breast in the first six months 500 (page 12 and table 1): the formula has none of it, so there is no suggestion. No number for 80 years and older, for lack of data.
- **DGE:** the German Nutrition Society on [energy](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Energie-2015.pdf): 1.4 to 1.5 for work that is only sitting, 1.6 to 1.7 with some walking and standing, 1.8 to 1.9 mainly walking and standing, 2.0 to 2.4 for hard physical work, 0.3 more for sport of 30 to 60 minutes 4 to 5 times a week. Read through a tool that summarises the page.
- **Slater:** [Slater and others, 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6710320/), full text read through such a tool. The authors say that nobody knows the exact surplus and that these numbers were never tested in people who train with weights. They also say that muscle can grow while eating less than one uses, more likely in people with overweight or obesity who are new to training. They name no border; BMI 30 is ours.
- **Morton:** [Morton and others, 2018](https://pmc.ncbi.nlm.nih.gov/articles/PMC5867436/), full text read through such a tool. 1.62 g per kg of **body weight**, with an uncertainty from 1.03 to 2.20; only people who were not eating less than they use.
- **WHO:** the cut-offs of the [body mass index for adults](https://apps.who.int/nutrition/landscape/help.aspx?helpid=392&menu=0): underweight below 18.5, normal up to 24.9, overweight from 25.
- **AHA:** the American guideline for overweight and obesity of 2013 (AHA, ACC and TOS), recommendations 3a and 4e, read in the [original](https://omfellowship.org/wp-content/uploads/2018/12/2013-AHA-ACC-TOS-Guideline-for-the-Management.pdf). 1,200 to 1,500 kcal for women and 1,500 to 1,800 for men, or 500 or 750 kcal less a day; below 800 only with medical supervision. It is about people with overweight who should lose weight, so its amounts say nothing about somebody small who stays at a healthy weight.
- **EU:** Regulation (EU) 1169/2011, Annex XIV, the factors for labels, read in the [copy of the United Kingdom](https://legislation.gov.uk/eur/2011/1169/annex/XIV/data.pdf).
- **Hall:** [Hall and others, 2011](https://pmc.ncbi.nlm.nih.gov/articles/PMC3880593), full text read through such a tool. A rule of thumb for the average adult with overweight: 100 kJ a day are about 1 kg in the end, half of it after about 1 year, 95 % after about 3. Not for exercise, and people differ.

### What the rules cannot say

- **How exact a target is for one person.** Within 10 % holds for most people at rest; how active somebody is comes on top, without a number in any source. For the example of 1,917 kcal that is 1,725 to 2,108.
- **When the wanted weight is reached.** By Hall's rule it never quite is: our formula takes 14 kcal a day off per kg (sitting), the rule needs 24. For 15 kg, 210 kcal less a day are about 9 kg in the end, half of it after a year. So the target alone probably leads **towards** the wanted weight and not all the way. `WeightOutlook` holds this; the page says it in words, without its numbers.
- **How long building muscle or losing fat with training takes.** No source found that fits, so the app has no number.
- **How long a training lasts.** The app asks how often, and our steps mean 30 to 60 minutes. Longer training needs more than the target says.
- **That 2.2 g of protein is safe for everybody.** EFSA calls twice the daily amount safe for adults, which is 1.66 g per kg, and found too little data for an upper level. The [German Nutrition Society](https://www.dge.de/fileadmin/dok/gesunde-ernaehrung/faq/DGE-FAQ-Protein-2021.pdf) says that much protein can make weak kidneys worse. The app does not ask about kidneys, so both results for people who train say that somebody with weak kidneys should ask a doctor first.
- **Who is muscular.** The body mass index cannot tell muscle from fat, so the slim weight can be changed.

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

- **Formula for people who train a lot (Q-008).** Built is Mifflin for everyone, as in the approved pictures. What speaks against it:
  - In [ten Haaf and Weijs, 2014](https://pmc.ncbi.nlm.nih.gov/articles/PMC4183531) (90 athletes of 18 to 35 who trained at least 3 hours and twice a week, 9 hours on average) the usual formulas, Mifflin's among them, were within 10 % for fewer than half; their own was for 83 % of men and 76 % of women, but these were the people it was made from.
  - A [review of 29 studies](https://pubmed.ncbi.nlm.nih.gov/37632665/) (abstract only) found ten Haaf's the most precise, within 10 % for 80 %. A [second review](https://pmc.ncbi.nlm.nih.gov/articles/PMC10286600/) names 72 % of men and 66 % of women among elite athletes for it, and 47 to 82 % for Mifflin in other groups.
  - Their formula, from the [original's abstract](https://pubmed.ncbi.nlm.nih.gov/25275434/), in kJ a day: 49.940 x kg + 2,459.053 x height in m - 34.014 x age + 799.257 for men + 122.502. The people it was made from had a BMI of 22.2 ± 2.1.
  - What it changes: for the man of the pictures (30, 182 cm, 80 kg) 2,001 instead of 1,793 kcal at rest, times 1.6 about 330 kcal a day more. That is most of the surplus for building muscle, so with Mifflin it may hardly be one. For losing fat an estimate that is too low does less harm.
  - **Recommended:** ten Haaf only for building muscle, from 18 to 35 years, below BMI 25 and with 3 hours of training a week or more, Mifflin for all others. The app would have to ask for the hours too.
  - What speaks against ten Haaf for all: nobody above 35, nobody who trains little and hardly anybody with much body fat was measured, and at the 36th birthday the target would fall by about 300 kcal.
- The wording of the targets needs a legal check before a release.
