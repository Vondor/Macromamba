# Glossary

Plain-language term map: the word users see, the internal term, and a one-line explanation. Every user-facing feature keeps this current.

| Users see | Internal term | Meaning |
|---|---|---|
| Meal, recipe | recipe | Ingredients with amounts and a number of portions. In the app a meal is what is being cooked, and a recipe is a meal that was saved under a name |
| My meal | open meal, `draft` | The one unfinished meal. Beginning something new puts it into the bin, and the app offers the way back |
| Bin | `deleted_at`, `BinStore` | Deleted recipes, own foods, cooked pots and unfinished meals. They can be brought back for 4 weeks, then the app erases them when it is opened |
| Bring back | restore | The thing is as it was before it was deleted |
| Gone soon | `daysLeft` 0 | The 4 weeks are over, and the thing goes when the app is opened again |
| Empty the bin | erase | Everything in it is gone for good at once |
| Copy of a recipe | copy | A recipe of its own from the start. Changing one never changes the other |
| Note | `note`, `tidyNote` | What somebody wrote about a recipe, up to whole cooking instructions. Plain text; the app reads no amounts in it and changes none |
| Changes not saved yet | `draft` with `origin_id` | Somebody began to change a recipe and has neither kept nor forgotten the changes. The recipe is still as it was |
| The pot | (none) | Everything in a meal together |
| Piece, slice, clove, teaspoon, tablespoon, cup, can, pack | `KitchenUnit` | How somebody enters an amount without scales. Spoons are level, a cup holds 250 ml |
| US units | `Units.us` | Ounces, pounds, and the cups and spoons of the USA (a cup is 237 ml), never the British ones. Only shown and typed; stored is metric |
| oz, lb | `WeightUnit` | Ounce (28.35 g) and pound (16 ounces, 453.6 g). A screen reader says the words |
| Your own weight | `unit_weight` | What one piece or spoon of a food weighs in this kitchen. It counts before ours, from then on |
| Our own estimate | `WeightOrigin.estimate` | A weight that comes from no database |
| Portion | portion | One share of a cooked meal |
| Cooked ahead | `pot`, `PotStore` | What was cooked and how many portions are left. A copy of the recipe at that moment, so a later change of the recipe changes nothing in it |
| Set what's left | `corrected` | The user has counted the portions. What was eaten stays as it was written |
| For several days, meals a day | `meals_per_day`, `Division` | One pot for more than one day: how many of its portions are eaten a day. The days are the portions divided by it |
| Per day | `perDay` | What the portions of one day have together. Only this pot, not everything somebody eats that day |
| Simple view, gym view | display profile | Which numbers and amounts come first; the data is the same |
| Look | look | The light or the dark colours of the app |
| Same as the phone | `phone` | Language or look follow the phone's settings |
| Calorie chart: bar, plate, bowl or snake | chart, `MealChart` | How the calories split between carbs (plain), fat (dots), protein (stripes) and, if there is much of it, the rest (crosses). The user picks one of the four in the settings |
| The calories come from | energy shares | The parts of the chart are shares of the calories, while the numbers are grams. 1 g of fat has more than twice the calories of 1 g of carbs or protein |
| Where the calories come from is unknown | `SharesUnknown` | A value is missing, so the chart has no parts |
| Alcohol, Other | rest, `KnownShares.rest` | Fourth part of the chart: calories from neither carbs, fat nor protein. "Alcohol" if nearly all of it is, otherwise "Other", such as fibre and the acids of fruit |
| Often used | often used | Foods to pick without typing: the ones most often in the user's own recipes and the open meal, filled up from a fixed list. What is in the pot already is left out when adding a food |
| (the name of a food) | everyday name | What people call a food, such as "Mince". The exact name of the food file stands below it |
| My foods, mine | own food, `food` | Foods the user typed in or copied and changed. They stand in the search among the others |
| per 100 g, per 100 ml | `values_per`, `isPer100Millilitres` | For what the values on a package are. The app counts 100 ml as 100 g. "Per 100 g or 100 ml" stands where nobody has said which |
| Entries in "My day" | `day_entry`, `FileEntry` | Everything that was logged as eaten, on all days |
| Copy and change | copy | An own food that begins with the values of another one, which stays as it is |
| Typed in, copied | `copied_from_source` | Where an own food's values come from |
| Save or get data; save the file, get data from a file | data file, `DataFile` | All recipes with their folders, own foods, scanned packages, own weights, cooked pots and days in one file, to take them to another phone or another Macromamba. Reading it only adds |
| Send to someone, send recipes, send this folder | `Sending`, `SendPage` | Picked recipes with the own foods and scanned packages in them, as a file for somebody else |
| New recipe, New recipes | `Receiving`, `ReceivePage` | A file that another app has handed over, beside what is on this phone; nothing is saved yet |
| Pick a messenger | chooser | Android's own window with the apps that can send the file |
| Privacy, full privacy text | `PrivacyPage`, `docs/privacy.md` | The short page in the app, and the whole privacy policy, which opens outside the app |
| Change it everywhere | `copyFoodInto` | The open meal and all recipes take over the food's new name and values; amounts stay |
| At least | at least | A sum in which a value is missing; the true value may be higher |
| Unknown | unknown | There is no value. Never shown as 0 |
| A little, some, a good part of a day, a day's worth | `DayWord` | How much of what a healthy adult needs in a day is in a portion: under 15 %, from 15 %, from 30 %, from 100 % |
| Maybe more | `isAtLeast` | Beside an "at least" that is little so far: a value is missing, so nobody knows |
| Amount for a day | `DailyAmount`, goal | What a healthy adult needs in a day, always the higher need of women and men |
| Daily limit | `DailyAmount`, limit | What to stay below: salt and saturated fat (for the latter our own choice, `isOwnLimit`). A full bar is no success |
| Upper limit | `upperLevel` | The most that EFSA calls safe every day for a long time. Only for six vitamins and minerals |
| Maybe above the upper limit | `isMaybeAboveUpperLevel` | Much vitamin A: the upper limit counts only the form from animals, the app's value also the one from plants |
| Compare with a day | `daily` | Switch in the settings: turns bars, words and summary off |
| Scan a package | `ScanPages` | Read or type the barcode, to get the food's values from the phone or from Open Food Facts |
| Scanned | `product` | A packaged food from Open Food Facts that the user compared with the package |
| Corrected by you | own food with `copied_from_source` = `product` | A scanned food whose name or values the user changed |
| Folder | `folder`, `FolderStore` | Where a recipe lies: in one or in none. "Without a folder" and "No folder" say that it is in none |
| Traces | traces | There is some in it, but too little to measure |
| Finished weight | `finished_weight_g` | What the whole pot weighs after cooking, without the pot itself; gives the values per 100 g of the finished meal |
| Where the values come from | source | The database a food's values are from, its name there, the licence and what we changed |
| My day, today | `day_entry`, `ShownDay` | What the user logged on one calendar day, with its total. Earlier days are on the same page. The day and the time are those of the place where it was logged |
| Weeks | `Week`, `WeeksPage` | What was eaten per day from a Monday to a Sunday. "On average per day" counts only days that are over and completely known |
| Eaten before, again | `Eating.again` | What was logged recently and often, with its last amount. "Again" logs it once more |
| Just a number | `number` | Something eaten of which only the calories are known, mostly a guess |
| Goal | `TargetGoal` | Reach a weight, build muscle, or lose fat and keep muscle |
| My target | `DailyTarget`, `Targets` | What somebody wants to eat per day or per meal: suggested or typed in, each from a day on. It is shown beside what was eaten and forbids nothing |
| Slim weight | `slimKg` | What the user would weigh without excess fat; protein targets use it |
