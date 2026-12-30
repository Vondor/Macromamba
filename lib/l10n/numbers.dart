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
  String fieldNumber(double value) =>
      typedForm(value, decimalMark: _decimalMark);

  String get _decimalMark =>
      NumberFormat.decimalPattern(localeName).symbols.DECIMAL_SEP;

  /// What is wrong with a typed number, or null. An empty field and a 0 are
  /// for the page to judge.
  String? numberProblem(TypedNumber typed) => switch (typed) {
    NothingTyped() || NumberTyped() => null,
    NotANumber() => numberInvalid,
    NumberTooLong() => numberTooLong,
    AmbiguousNumber(:final ifThousands, :final ifDecimal) => numberAmbiguous(
      fieldNumber(ifThousands),
      fieldNumber(ifDecimal),
    ),
  };

  /// Such as "1,500 g" or "0.125 g": all decimals that were typed.
  String enteredGrams(double value) {
    final digits = typedForm(value, decimalMark: '.').split('.');
    final decimals = digits.length == 1
        ? ''
        : digits[1].replaceFirst(RegExp(r'0+$'), '');
    final whole = number(value.truncateToDouble());
    return grams(decimals.isEmpty ? whole : '$whole$_decimalMark$decimals');
  }

  /// Such as "27 December 2026", with the name of the month as it stands in a
  /// date.
  String day(DateTime day) => DateFormat(
    localeName == 'de' ? 'd. MMMM y' : 'd MMMM y',
    localeName,
  ).format(day);

  /// Such as "Today", "Sunday" or "27 December 2026", beginning with a capital.
  /// [day] and [today] are calendar days.
  String recentDay(DateTime day, {required DateTime today}) {
    // Without the hours, of which some days have 23.
    int number(DateTime it) =>
        DateTime.utc(it.year, it.month, it.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return switch (number(today) - number(day)) {
      0 => this.today,
      1 => yesterday,
      > 1 && < 7 => toBeginningOfSentenceCase(
        DateFormat.EEEE(localeName).format(day),
      ),
      _ => this.day(day),
    };
  }

  /// How much of [nutrient] an amount of food, a pot or a portion has.
  String shownServing(Nutrients nutrients, Nutrient nutrient) => shownAmount(
    roundForDisplay(nutrients[nutrient], nutrient, ShownFor.serving),
    nutrient.unit,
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
        return lessThan(
          _onOneLine(_withUnit(number(smallest, decimals: decimals), unit)),
        );
      case ShownNumber(:final value, :final decimals, atLeast: false):
        return _withUnit(number(value, decimals: decimals), unit);
      case ShownNumber(:final value, :final decimals):
        return atLeast(
          _onOneLine(_withUnit(number(value, decimals: decimals), unit)),
        );
    }
  }

  /// Such as "741 kcal per 100 g". [isInside] a line, behind other words, it
  /// does not begin with a capital where the language has none there.
  String caloriesPer100Grams(Nutrients per100Grams, {bool isInside = false}) {
    const calories = Nutrient.calories;
    final amount = roundForDisplay(
      per100Grams[calories],
      calories,
      ShownFor.per100Grams,
    );
    return amount is ShownUnknown
        ? (isInside ? caloriesUnknownInside : caloriesUnknown)
        : perHundredGrams(shownAmount(amount, calories.unit));
  }

  /// With other words before it the line may break, but not inside of "1 g".
  static String _onOneLine(String amount) => amount.replaceAll(' ', '\u00a0');

  String _withUnit(String number, NutrientUnit unit) => switch (unit) {
    NutrientUnit.kilocalorie => kilocalories(number),
    NutrientUnit.gram => grams(number),
    NutrientUnit.milligram => milligrams(number),
    NutrientUnit.microgram => micrograms(number),
  };
}
