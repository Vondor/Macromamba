# Glossary

Plain-language term map: the word users see, the internal term, and a one-line explanation. Every user-facing feature keeps this current.

| Users see | Internal term | Meaning |
|---|---|---|
| Meal, recipe | recipe | Ingredients with amounts and a number of portions. In the app a meal is what is being cooked, and a recipe is a meal that was saved under a name |
| My meal | open meal, `draft` | The one unfinished meal. Beginning something new puts it into the bin, and the app offers the way back |
| Copy of a recipe | copy | A recipe of its own from the start. Changing one never changes the other |
| Changes not saved yet | `draft` with `origin_id` | Somebody began to change a recipe and has neither kept nor forgotten the changes. The recipe is still as it was |
| The pot | (none) | Everything in a meal together |
| Portion | portion | One share of a cooked meal |
| Simple view, gym view | display profile | Which numbers and amounts come first; the data is the same |
| Look | look | The light or the dark colours of the app |
| Same as the phone | `phone` | Language or look follow the phone's settings |
| The coloured snake | meal bar | How the calories split between carbs (plain), fat (dots) and protein (stripes) |
| Often used | often used | Foods to pick without typing: the ones most often in the user's own recipes and the open meal, filled up from a fixed list. What is in the pot already is left out when adding a food |
| (the name of a food) | everyday name | What people call a food, such as "Mince". The exact name of the food file stands below it |
| My foods, mine | own food, `food` | Foods the user typed in or copied and changed. They stand in the search among the others |
| Copy and change | copy | An own food that begins with the values of another one, which stays as it is |
| Typed in, copied | `copied_from_source` | Where an own food's values come from |
| Change it everywhere | `copyFoodInto` | The open meal and all recipes take over the food's new name and values; amounts stay |
| At least | at least | A sum in which a value is missing; the true value may be higher |
| Unknown | unknown | There is no value. Never shown as 0 |
| Traces | traces | There is some in it, but too little to measure |
| Finished weight | `finished_weight_g` | What the whole pot weighs after cooking, without the pot itself; gives the values per 100 g of the finished meal |
| Where the values come from | source | The database a food's values are from, its name there, the licence and what we changed |
| Day | diary day | What the user logged on one day, with its total |
| Goal | target mode | Reach a weight, build muscle, or lose fat and keep muscle |
| Slim weight | reference weight | What the user would weigh without excess fat; protein targets use it |
