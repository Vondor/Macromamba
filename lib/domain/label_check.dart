// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'nutrition/amount.dart';
import 'nutrition/nutrient.dart';
import 'nutrition/nutrients.dart';

/// What looks wrong in the values somebody typed in from a package. Each is a
/// question, never a refusal: packages round, and some foods are unusual.
sealed class LabelDoubt {
  const LabelDoubt();
}

/// Carbohydrates, fat, protein, fibre and salt weigh more than the 100 g they
/// are in.
final class TooMuchInIt extends LabelDoubt {
  const TooMuchInIt(this.grams);

  final double grams;
}

final class MoreSugarThanCarbs extends LabelDoubt {
  const MoreSugarThanCarbs();
}

final class MoreSaturatedThanFat extends LabelDoubt {
  const MoreSaturatedThanFat();
}

/// The number is probably the one before "kJ", and [calories] what it is in
/// kcal.
final class LooksLikeKilojoules extends LabelDoubt {
  const LooksLikeKilojoules(this.calories);

  final double calories;
}

/// More than pure fat has.
final class ImpossibleCalories extends LabelDoubt {
  const ImpossibleCalories();
}

/// The parts make about [expected] kcal, clearly less than what was typed.
final class TooManyCalories extends LabelDoubt {
  const TooManyCalories(this.expected);

  final double expected;
}

/// The known parts alone make about [expected] kcal, clearly more than that.
final class TooFewCalories extends LabelDoubt {
  const TooFewCalories(this.expected);

  final double expected;
}

/// Pure fat, by the factors for labels in the EU.
const _mostCalories = 900.0;

const _kilojoulesPerCalorie = 4.184;

/// Checks values per 100 g. What is unknown is never held against the food.
///
/// The limits are our own choice (D-025). 20 % or 25 kcal leave room for
/// rounding and organic acids; docs/FOOD_DATA.md, "Do the calories add up?",
/// lists what else makes a difference.
List<LabelDoubt> checkLabel(Nutrients per100Grams) {
  /// The least there is of it; 0 if nothing is known.
  double least(Nutrient nutrient) => switch (per100Grams[nutrient]) {
    KnownAmount(:final value) || AtLeastAmount(:final value) => value,
    _ => 0,
  };
  bool isKnown(Nutrient nutrient) =>
      per100Grams[nutrient] is KnownAmount ||
      per100Grams[nutrient] is TracesAmount;
  bool isMore(Nutrient part, Nutrient whole) =>
      isKnown(whole) && least(part) > least(whole) + 1e-9;

  final carbs = least(Nutrient.carbohydrates);
  final fat = least(Nutrient.fat);
  final protein = least(Nutrient.protein);
  final fibre = least(Nutrient.fibre);
  final sum = carbs + fat + protein + fibre + least(Nutrient.salt);
  final expected =
      4 * carbs +
      9 * fat +
      4 * protein +
      2 * fibre +
      7 * least(Nutrient.alcohol);
  final hasAllParts =
      isKnown(Nutrient.carbohydrates) &&
      isKnown(Nutrient.fat) &&
      isKnown(Nutrient.protein);

  LabelDoubt? ofCalories(double typed) {
    final asCalories = typed / _kilojoulesPerCalorie;
    if (typed > _mostCalories) {
      return asCalories <= _mostCalories
          ? LooksLikeKilojoules(asCalories)
          : const ImpossibleCalories();
    }
    final room = math.max(25, 0.2 * math.max(typed, expected));
    if (typed < expected - room) return TooFewCalories(expected);
    if (!hasAllParts || typed <= expected + room) return null;
    // Below 20 kcal beer and wine would look like it too.
    final fitsAsKilojoules =
        expected >= 20 &&
        (asCalories - expected).abs() <= math.max(3, 0.1 * expected);
    return fitsAsKilojoules
        ? LooksLikeKilojoules(asCalories)
        : TooManyCalories(expected);
  }

  return [
    if (per100Grams[Nutrient.calories] case KnownAmount(:final value))
      ?ofCalories(value),
    if (sum > 100 + 1e-9) TooMuchInIt(sum),
    if (isMore(Nutrient.sugar, Nutrient.carbohydrates))
      const MoreSugarThanCarbs(),
    if (isMore(Nutrient.saturatedFat, Nutrient.fat))
      const MoreSaturatedThanFat(),
  ];
}
