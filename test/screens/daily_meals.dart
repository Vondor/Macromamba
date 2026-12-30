// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/daily_amount.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

/// A meal of one portion made of 100 g of each of [foods].
OpenMeal mealOf(Map<String, Nutrients> foods, {int portions = 1}) => OpenMeal(
  id: 'made-up',
  portions: portions,
  ingredients: [
    for (final (i, MapEntry(key: name, value: nutrients))
        in foods.entries.indexed)
      OpenIngredient(
        id: '$i',
        position: i,
        foodSource: 'bls',
        foodKey: '$i',
        foodName: name,
        ingredient: Ingredient(per100Grams: nutrients, grams: 100),
      ),
  ],
);

/// Every nutrient with [share] of its amount for a day, or 10 if it has none,
/// and [other] amounts.
Nutrients dayTimes(double share, [Map<Nutrient, Amount> other = const {}]) =>
    Nutrients({
      for (final it in Nutrient.all)
        it: Amount.known((DailyAmount.of(it)?.value ?? 10) * share),
      ...other,
    });
