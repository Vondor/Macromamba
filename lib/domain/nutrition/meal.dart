// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'amount.dart';
import 'nutrient.dart';
import 'nutrients.dart';

/// An amount of a food in a pot.
final class Ingredient {
  const Ingredient({required this.per100Grams, required this.grams});

  /// The food's values per 100 g of its edible part.
  final Nutrients per100Grams;

  final double grams;

  /// What this ingredient adds to the pot. A negative or not finite weight
  /// makes it unknown, so the pot says "at least" instead of leaving the
  /// ingredient out without a word.
  Nutrients get nutrients => per100Grams.scaled(grams, 100);
}

/// Everything in the pot. Cooking changes the weight, not the content.
///
/// Nothing here is rounded; see rounding.dart. Every result is unknown, not an
/// error, when it cannot be worked out.
final class Meal {
  Meal(Iterable<Ingredient> ingredients)
    : total = Nutrients.sum(ingredients.map((i) => i.nutrients));

  /// The whole pot.
  final Nutrients total;

  /// One of [portions] equal portions.
  ///
  /// The build plan does not say what fewer than 1 portion means, only that it
  /// must not crash. Dividing by 0.5 would make a "portion" twice the pot, so
  /// the result is unknown. For half a portion, scale one portion instead.
  Nutrients portion(num portions) =>
      total.scaled(1, portions >= 1 ? portions : 0);

  /// What somebody has a day who eats [mealsPerDay] of [portions] equal
  /// portions. From the whole pot, so that 3 x 349.5 is 1,049 and not three
  /// times the rounded 350. Unknown where [portion] is.
  Nutrients perDay({required int mealsPerDay, required int portions}) =>
      total.scaled(mealsPerDay, portions >= 1 ? portions : 0);

  /// 100 g of the finished dish. Unknown without a [finishedGrams]: the weight
  /// of the ingredients is no replacement, as water boils away or is added.
  Nutrients per100GramsFinished(double? finishedGrams) =>
      plate(grams: 100, finishedGrams: finishedGrams);

  /// A plate with [grams] of the finished dish. More than the pot holds is
  /// simply calculated.
  Nutrients plate({required double grams, required double? finishedGrams}) =>
      total.scaled(grams, finishedGrams ?? 0);

  /// Whether the pot can weigh [finishedGrams]. Not if 100 g of it had more
  /// than 900 kcal, which is pure fat, or more than 100 g of fat, carbohydrates
  /// and protein, which stay when all water is gone. What is not known can only
  /// make it more, so the known parts are enough to say no.
  bool canWeigh(double finishedGrams) {
    final of = per100GramsFinished(finishedGrams);
    double known(Nutrient nutrient) => switch (of[nutrient]) {
      KnownAmount(:final value) || AtLeastAmount(:final value) => value,
      TracesAmount() || UnknownAmount() => 0,
    };
    final solids =
        known(Nutrient.fat) +
        known(Nutrient.carbohydrates) +
        known(Nutrient.protein);
    // Pure oil and sugar are exactly at the limits, and binary numbers can
    // put them a hair above.
    const noise = 1 + 1e-9;
    return known(Nutrient.calories) <= 900 * noise && solids <= 100 * noise;
  }
}
