// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../domain/kitchen_unit.dart';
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
  String enteredGrams(double value) => grams(_allDecimals(value));

  String _allDecimals(double value) {
    final digits = typedForm(value, decimalMark: '.').split('.');
    final decimals = digits.length == 1
        ? ''
        : digits[1].replaceFirst(RegExp(r'0+$'), '');
    final whole = number(value.truncateToDouble());
    return decimals.isEmpty ? whole : '$whole$_decimalMark$decimals';
  }

  /// An amount as it was entered: "2 tablespoons" or "250 g".
  String enteredAmount(double grams, Entered? entered) => switch (entered) {
    null => enteredGrams(grams),
    Entered(:final count, :final unit) => counted(count, unit),
  };

  /// Such as "2 pieces = 160 g". Of a single one only the grams: what it weighs
  /// stands beside it already.
  String amountInGrams(double grams, Entered? entered) =>
      entered == null || entered.count == KitchenCount.one
      ? enteredGrams(grams)
      : oneWeighs(enteredAmount(grams, entered), enteredGrams(grams));

  /// Such as "½ piece" or "2 tablespoons".
  String counted(KitchenCount count, KitchenUnit unit) {
    final shown = kitchenCount(count);
    // "½ piece", not "½ pieces", as people say it. Polish has a form for it.
    final form = localeName != 'pl' && count.thousandths < 1000
        ? 1
        : count.number;
    return switch (unit) {
      KitchenUnit.piece => countedPieces(form, shown),
      KitchenUnit.slice => countedSlices(form, shown),
      KitchenUnit.clove => countedCloves(form, shown),
      KitchenUnit.teaspoon => countedTeaspoons(form, shown),
      KitchenUnit.tablespoon => countedTablespoons(form, shown),
      KitchenUnit.cup => countedCups(form, shown),
      KitchenUnit.can => countedCans(form, shown),
      KitchenUnit.pack => countedPacks(form, shown),
    };
  }

  /// Above the field for how many of a [unit] there are.
  String headOf(KitchenUnit unit) => switch (unit) {
    KitchenUnit.piece => headPieces,
    KitchenUnit.slice => headSlices,
    KitchenUnit.clove => headCloves,
    KitchenUnit.teaspoon => headTeaspoons,
    KitchenUnit.tablespoon => headTablespoons,
    KitchenUnit.cup => headCups,
    KitchenUnit.can => headCans,
    KitchenUnit.pack => headPacks,
  };

  /// Such as "1,500", "1½" or "0.3".
  String kitchenCount(KitchenCount count) {
    final whole = count.thousandths ~/ 1000;
    return switch (_fractions[count.thousandths % 1000]) {
      final sign? when whole == 0 => sign,
      final sign? => '${number(whole)}$sign',
      null => _allDecimals(count.number.toDouble()),
    };
  }

  /// The same as it stands in its field, without marks for thousands.
  String fieldCount(KitchenCount count) {
    final whole = count.thousandths ~/ 1000;
    return switch (_fractions[count.thousandths % 1000]) {
      final sign? when whole == 0 => sign,
      final sign? => '$whole$sign',
      null => fieldNumber(count.number.toDouble()),
    };
  }

  static const _fractions = {250: '¼', 500: '½', 750: '¾'};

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
