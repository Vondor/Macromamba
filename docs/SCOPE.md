# What Macromamba does

An Android app that tells you what is in a meal you cook, per portion, without you having to type in the nutrition values yourself. It needs no login, and calculating works without internet.

The maintainer ordered this scope on 2026-12-29 (D-012). Points with a Q number are open (`DECISIONS.md`).

## Who it is for

- **Home cooks** who want a quick answer and will not read instructions.
- **People who train,** weigh everything, cook for the week and want exact numbers.

The app starts in the simple view. One switch in the settings turns on the gym view.

| | Simple view | Gym view |
|---|---|---|
| Shown first | Calories per portion | Protein and calories per portion |
| Amounts | Pieces, spoons, cups or grams | Grams |
| Portions | One meal | Several portion counts side by side |
| Target per meal | Off | Optional, for example 50 g protein |

## Three ways to use it

1. **Prepping for days.** Cook once, split the pot into portions and see what one portion has. The app remembers how many portions are left.
2. **Tracking the day.** Log each meal as you eat it: a saved recipe, a packaged product a single food, or just a number for a restaurant meal. The app adds up the day. Changing a recipe later does not change past days.
3. **Prepping, plus something extra.** Tap "ate one portion" for the prepped meal, then add the snack or the restaurant meal on top. The day's total includes both.

All three share the same recipes and foods. Someone who only wants to calculate a meal never has to log anything.

## Meals and ingredients

- Pick ingredients, enter amounts, say how many portions. The app shows the values for the whole meal and per portion.
- About 7,000 basic foods come with the app and work offline. Packaged products are found by barcode, with a quick check before saving. Anything missing can be added once by hand (sources: [`THIRD_PARTY.md`](THIRD_PARTY.md)).
- Amounts work without scales: pieces, slices, spoons, cups and tins have a suggested weight that can be changed (Q-006, D-035). The app says what one of them is: a cup holds 250 ml, a spoon is level, a banana is weighed without its peel.
- Calories, fat, carbohydrates and protein are always there. Sugar, salt, fibre and others open with a tap, where the food has those values.
- The same pot can be compared in several portion counts, for example 7 and 21.
- Cooking for several days: enter days and meals per day, for example 7 days with 3 meals, and the app makes 21 portions of it. It shows what one portion has and what the pot gives per day, and how many days the rest will last. Any number of days and portions works, and someone who cooks one meal never has to use it.
- The weight of the cooked meal can be entered too, for values per 100 g of the finished dish.
- Any number of recipes can be saved, reused, changed and copied. Deleted ones can be brought back for 4 weeks.
- Everything can be saved to a file and restored on a new phone. The file can have a password, which is off by default (M4.8). Without one, anyone who gets the file can read it. Recipes sent to somebody have none.

## Added later: US units

An extra wish of the maintainer, not part of the ordered scope above (step M3.8, D-052). A setting switches from metric units, which are the default, to US ones. The app then shows and takes ounces and pounds instead of grams, and US cups and spoons; and pounds, feet and inches for body weight and height. The American sizes are meant, not the British ones, and the setting's name says so. Everything stays stored in metric, so switching never changes a value.

## Added later: other extra wishes

Wishes of the maintainer from 2026-12-31, not part of the ordered scope above:

- **Cook more or less of a recipe** (M3.9): the number of portions scales all ingredients, for example from 1 to 21, and one portion keeps its values.
- **Folders for recipes** (M3.10, M3.11): a recipe is in one folder or in none.
- **A note for each recipe** (M3.12): any words, up to whole cooking instructions. It goes along with the recipe.
- **Sending several recipes or a whole folder** in one file (M4.4, M4.5). What the receiver has is never changed.
- **Logging without recipes, with few taps** (M5.3): the page of the day is enough for somebody who never cooks from a recipe.
- **The last weeks** (M5.10): averages per week and a chart.
- **The tab the app opens with** (M5.9): cooking, the recipes or the day.

Every value is free for everyone. Nothing in the app is behind a payment.

## Daily target

The target is optional. The app asks for a goal, and for height, age and sex, because the formula needs them. Then it suggests calories and protein per day. Anyone can type in their own numbers instead.

| Goal | The app asks | Calories | Protein |
|---|---|---|---|
| Reach a weight | What weight do you want to have, and how much do you train? | What a person of that weight uses in a day | Shown, no target |
| Build muscle | What do you weigh, and how much do you train? | What the person uses today, plus about 360 to 480 kcal (from BMI 30 on nothing more) | 1.6 to 2.2 g per kg of slim weight |
| Lose fat, keep muscle | What weight do you want to have, and how much do you train? | What a person of the wanted weight uses in a day | About 2.2 g per kg of slim weight |

- **Slim weight** is today's weight for someone who is slim, and otherwise the weight they would have when slim. The app suggests the top of the normal range (BMI 25), and people can change it, because muscular people weigh more without being fat.
- A target counts from the day it is set or changed. Earlier days keep theirs, and it can be removed at any time.
- Each person has their own goal, also when two people share recipes.
- The app calls the target an estimate and does not offer it to anyone under 18 or to women who are pregnant or breastfeeding.
- Where the numbers come from: [`RESEARCH.md`](RESEARCH.md).

## Sharing

Three ways, all without a server run by the project (D-006):

- the user's own devices, through their Google Drive or Nextcloud
- one collection shared with someone else, through a shared folder there. It holds recipes and foods only, never the diary, body data or targets
- single or several recipes, or a folder, sent through any messenger

Google Drive and Nextcloud stay in the settings, for those who want them. Before anything is sent there, the app says what and where, and asks. A password can protect the data.

## How it behaves

- The first result takes less than a minute, without account, setup or explanation.
- Extreme amounts are simply calculated, without a lecture. Only a number that looks like grams typed as pieces, such as 160 onions, is asked about, and it counts all the same (D-036).
- Every screen has a light and a dark look.
- Every food shows where its values come from. A missing value is shown as unknown, never as zero.

## Where people get it

The app is in German, English and Polish (D-010). Food names without a Polish original are translated by software, the most common ones are proofread, and the original name stays visible.

From the Play Store for everyone, free and without ads.

## What it does not do

- No account and no tracking.
- No medical or dietary advice.
