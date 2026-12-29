// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

/// The made-up foods of docs/BUILD_PLAN.md section 6, per 100 g. The iron
/// values are from the acceptance points of step M2.7.
const sugar = Nutrient('sugar', NutrientUnit.gram);
const fibre = Nutrient('fibre', NutrientUnit.gram);
const iron = Nutrient('iron', NutrientUnit.milligram);
const vitaminD = Nutrient('vitaminD', NutrientUnit.microgram);

/// The columns of the table, in its order.
const columns = [
  Nutrient.calories,
  Nutrient.protein,
  Nutrient.fat,
  Nutrient.carbohydrates,
  sugar,
  fibre,
  Nutrient.salt,
];

Nutrients _food(List<double> row, {double? ironMg}) => Nutrients({
  for (final (i, nutrient) in columns.indexed) nutrient: Amount.known(row[i]),
  if (ironMg != null) iron: Amount.known(ironMg),
});

final beef = _food([212, 20, 14, 0, 0, 0, 0.2], ironMg: 2.4);
final beans = _food([105, 8, 0.6, 15, 1.5, 6.5, 0.6], ironMg: 1.6);
final tomatoes = _food([21, 1.2, 0.2, 3.5, 3.3, 1, 0.1], ironMg: 0.5);
final onion = _food([30, 1.2, 0.2, 5, 4.9, 1.8, 0], ironMg: 0.2);
final oil = _food([884, 0, 100, 0, 0, 0, 0]);
final rice = _food([350, 7.5, 0.8, 78, 0.2, 1.4, 0], ironMg: 0.8);
final butter = _food([741, 0.7, 83, 0.6, 0.6, 0, 0]);
final chicken = _food([105, 23.5, 1.2, 0, 0, 0, 0.2]);
final broccoli = _food([34, 3.8, 0.2, 2.7, 2.2, 3, 0.1]);
final banana = _food([93, 1.1, 0.2, 20, 17, 2, 0]);
final skyr = _food([63, 11, 0.2, 4, 4, 0, 0.1]);

Ingredient ingredient(Nutrients food, double grams) =>
    Ingredient(per100Grams: food, grams: grams);

/// 4 portions, finished weight 1,900 g.
final chiliIngredients = [
  ingredient(beef, 500),
  ingredient(beans, 255),
  ingredient(tomatoes, 400),
  ingredient(onion, 160),
  ingredient(oil, 20),
  ingredient(rice, 250),
];

/// 14 portions.
final prepIngredients = [
  ingredient(chicken, 2000),
  ingredient(rice, 1200),
  ingredient(broccoli, 1500),
  ingredient(oil, 60),
];
