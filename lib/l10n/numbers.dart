// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/typed_number.dart';
import 'generated/app_texts.dart';

/// Numbers in the format of the app's language, not of the phone's.
extension Numbers on AppTexts {
  /// [value] with exactly [decimals] decimals and marks for thousands. For
  /// amounts of nutrients use [shownAmount].
  String number(num value, {int decimals = 0}) =>
      NumberFormat.decimalPatternDigits(
        locale: localeName,
        decimalDigits: decimals,
      ).format(value);

  /// [value] as it stands in a number field.
  String fieldNumber(double value) => typedForm(
    value,
    decimalMark: NumberFormat.decimalPattern(localeName).symbols.DECIMAL_SEP,
  );

  /// The one way to write an amount of a nutrient: a missing value is a word,
  /// never a 0 (AGENTS.md §3.1, 12).
  String shownAmount(ShownAmount amount, NutrientUnit unit) {
    switch (amount) {
      case ShownUnknown():
        return unknown;
      case ShownTraces():
        return traces;
      case ShownNumber(roundedToZero: true, :final decimals):
        // 0.3 g without decimals is "less than 1 g", with one "0.1 g".
        final smallest = 1 / math.pow(10, decimals);
        return lessThan(_withUnit(number(smallest, decimals: decimals), unit));
      case ShownNumber(:final value, :final decimals, atLeast: false):
        return _withUnit(number(value, decimals: decimals), unit);
      case ShownNumber(:final value, :final decimals):
        return atLeast(_withUnit(number(value, decimals: decimals), unit));
    }
  }

  /// Such as "741 kcal per 100 g", for a food in a list.
  String caloriesPer100Grams(Nutrients per100Grams) {
    const calories = Nutrient.calories;
    final amount = roundForDisplay(
      per100Grams[calories],
      calories,
      ShownFor.per100Grams,
    );
    return amount is ShownUnknown
        ? caloriesUnknown
        : perHundredGrams(shownAmount(amount, calories.unit));
  }

  String _withUnit(String number, NutrientUnit unit) => switch (unit) {
    NutrientUnit.kilocalorie => kilocalories(number),
    NutrientUnit.gram => grams(number),
    NutrientUnit.milligram => milligrams(number),
    NutrientUnit.microgram => micrograms(number),
  };
}
