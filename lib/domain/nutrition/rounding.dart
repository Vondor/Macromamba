// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'amount.dart';
import 'nutrient.dart';

/// What a shown amount refers to, because it decides the decimals.
enum ShownFor {
  /// 100 g of a food or of the finished dish.
  per100Grams,

  /// Anything else: an ingredient, a pot, a portion, a plate, a day.
  serving,
}

/// An [Amount] rounded for display. The screens turn it into words and into
/// the number format of the language; nothing is ever calculated with it.
sealed class ShownAmount {
  const ShownAmount();
}

final class ShownUnknown extends ShownAmount {
  const ShownUnknown();
}

final class ShownTraces extends ShownAmount {
  const ShownTraces();
}

final class ShownNumber extends ShownAmount {
  const ShownNumber(
    this.value, {
    required this.decimals,
    this.atLeast = false,
    this.roundedToZero = false,
  });

  final double value;

  /// How many decimals to write, so that 5.0 stays "5.0" where 4.9 has one.
  final int decimals;

  /// The known part of a sum with a gap, rounded down so that it stays true.
  final bool atLeast;

  /// [value] is 0, but the real amount is a little more. A true 0 has false.
  final bool roundedToZero;
}

/// Rounds [amount] of [nutrient] by the rules of docs/BUILD_PLAN.md section 6.
///
/// Open points there, and the reading used here:
///
/// - Section 6 gives one decimal per 100 g only below 10 g, but the acceptance
///   points of M2.7 show 13.4 g per 100 g. The acceptance points win: per
///   100 g there is always one decimal, except for calories. Salt in a serving
///   follows section 6, with one decimal below 10 g.
/// - Milligrams and micrograms are not named, only the example "at least 5 mg"
///   in a portion. They are rounded like grams.
/// - An "at least" that would round down to 0 is shown as unknown. "At least
///   0" says nothing, and looks like a 0 where a value is missing.
ShownAmount roundForDisplay(
  Amount amount,
  Nutrient nutrient,
  ShownFor shownFor,
) {
  switch (amount) {
    case UnknownAmount():
      return const ShownUnknown();
    case TracesAmount():
      return const ShownTraces();
    case KnownAmount(:final value):
      if (value == 0) return const ShownNumber(0, decimals: 0);
      final (rounded, decimals) = _round(value, nutrient, shownFor, _nearest);
      return ShownNumber(
        rounded,
        decimals: decimals,
        roundedToZero: rounded == 0,
      );
    case AtLeastAmount(:final value):
      final (rounded, decimals) = _round(value, nutrient, shownFor, _down);
      if (rounded == 0) return const ShownUnknown();
      return ShownNumber(rounded, decimals: decimals, atLeast: true);
  }
}

(double, int) _round(
  double value,
  Nutrient nutrient,
  ShownFor shownFor,
  double Function(double) toWhole,
) {
  if (nutrient.unit != NutrientUnit.kilocalorie) {
    final tenths = toWhole(value * 10) / 10;
    final oneDecimal = switch (shownFor) {
      ShownFor.per100Grams => true,
      // Compared after rounding, so that 9.96 becomes "10" and not "10.0".
      ShownFor.serving => nutrient.decimalBelowTen && tenths < 10,
    };
    // Not finite only for amounts near the largest number there is.
    if (oneDecimal && tenths.isFinite) return (tenths, 1);
  }
  return (toWhole(value), 0);
}

double _nearest(double value) => _withoutNoise(value).roundToDouble();

double _down(double value) => _withoutNoise(value).floorToDouble();

/// Binary numbers cannot hold most decimals, so a sum that is exactly 3 may
/// arrive as 2.9999999999999996 and one that is exactly 0.5 as a little less.
/// Rounding would turn that into a wrong step, so a value this close to a
/// whole or a half number is taken as that number. The distance is far smaller
/// than any food value or weight a person can enter could make.
double _withoutNoise(double value) {
  final half = (value * 2).roundToDouble() / 2;
  final noise = math.min(1e-6, 1e-12 * math.max(1.0, value));
  return (value - half).abs() <= noise ? half : value;
}
