// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'label_number.dart';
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

/// The number can only be the one before "kJ", and [calories] what it is in
/// kcal.
final class LooksLikeKilojoules extends LabelDoubt {
  const LooksLikeKilojoules(this.calories);

  final double calories;
}

/// The rest makes as much if the number is in kJ. In kcal it can be right too:
/// a sweet drink with alcohol looks just the same.
final class MaybeKilojoules extends LabelDoubt {
  const MaybeKilojoules();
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

/// Each number of a package is rounded, so together they can be more than is in
/// it. In grams.
const _roomInSum = 1.0;
const _roomInPart = 0.1;

/// Checks values per 100 g. What is unknown is never held against the food.
/// [isSurelyCalories]: "kcal" was typed too, or it was converted already.
///
/// The limits are our own choice (D-025). 20 % or 25 kcal leave room for
/// rounding and organic acids; docs/FOOD_DATA.md, "Do the calories add up?",
/// lists what else makes a difference.
List<LabelDoubt> checkLabel(
  Nutrients per100Grams, {
  bool isSurelyCalories = false,
}) {
  /// The least there is of it; 0 if nothing is known.
  double least(Nutrient nutrient) => switch (per100Grams[nutrient]) {
    KnownAmount(:final value) || AtLeastAmount(:final value) => value,
    _ => 0,
  };
  bool isKnown(Nutrient nutrient) =>
      per100Grams[nutrient] is KnownAmount ||
      per100Grams[nutrient] is TracesAmount;
  bool isMore(Nutrient part, Nutrient whole) =>
      isKnown(whole) && least(part) > least(whole) + _roomInPart + 1e-9;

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
    final asCalories = typed / kilojoulesPerCalorie;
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
        !isSurelyCalories &&
        expected >= 20 &&
        (asCalories - expected).abs() <= math.max(3, 0.1 * expected);
    return fitsAsKilojoules
        ? const MaybeKilojoules()
        : TooManyCalories(expected);
  }

  return [
    if (per100Grams[Nutrient.calories] case KnownAmount(:final value))
      ?ofCalories(value),
    if (sum > 100 + _roomInSum + 1e-9) TooMuchInIt(sum),
    if (isMore(Nutrient.saturatedFat, Nutrient.fat))
      const MoreSaturatedThanFat(),
    if (isMore(Nutrient.sugar, Nutrient.carbohydrates))
      const MoreSugarThanCarbs(),
  ];
}
