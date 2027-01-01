// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:intl/intl.dart';

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/typed_number.dart';
import '../domain/units.dart';
import 'generated/app_texts.dart';
import 'weights.dart';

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

  /// [value] as somebody has to type it.
  String numberToType(double value) =>
      typedForm(value, decimalMark: _decimalMark, toType: true);

  String get _decimalMark =>
      NumberFormat.decimalPattern(localeName).symbols.DECIMAL_SEP;

  /// What is wrong with a typed number, or null. An empty field and a 0 are
  /// for the page to judge.
  String? numberProblem(TypedNumber typed) => switch (typed) {
    NothingTyped() || NumberTyped() => null,
    NotANumber() => numberInvalid,
    NumberTooLong() => numberTooLong,
    AmbiguousNumber(:final ifThousands, :final ifDecimal) => numberAmbiguous(
      numberToType(ifThousands),
      numberToType(ifDecimal),
    ),
  };

  /// Such as "1,500 g" or "0.125 g": all decimals that were typed. In US units
  /// rounded, as [Weights.usWeight].
  String enteredGrams(double value) =>
      units == Units.us ? usWeight(value) : grams(shortNumber(value));

  /// Such as "1,500" or "0.125": all decimals that there are.
  String shortNumber(double value) {
    final digits = typedForm(value, decimalMark: '.').split('.');
    final whole = number(value.truncateToDouble());
    return digits.length == 1 ? whole : '$whole$_decimalMark${digits[1]}';
  }

  /// An amount as it was entered: "2 tablespoons" or "250 g". One that was
  /// entered in the app's own cups or spoons is said as in [listedAmount] in US
  /// units, for it is hardly ever a round number of them.
  String enteredAmount(double grams, Entered? entered) => switch (entered) {
    null => enteredGrams(grams),
    Entered(:final unit) when !units.hasSameSize(unit) => listedAmount(
      grams,
      entered,
    ),
    Entered(:final count, :final unit) => counted(count, unit),
  };

  /// How many of its unit [entered] is in the chosen units.
  KitchenCount countOf(Entered entered) =>
      units.shownCount(entered.unit, entered.count);

  /// Such as "2 pieces = 160 g". Of a single one only the grams: what it weighs
  /// stands beside it already.
  String amountInGrams(double grams, Entered? entered) =>
      entered == null || countOf(entered) == KitchenCount.one
      ? enteredGrams(grams)
      : oneWeighs(listedAmount(grams, entered), enteredGrams(grams));

  /// In a list that is only looked at. An amount with three decimals, which
  /// comes from scaling a recipe, reads like thousands where the comma is the
  /// decimal mark; it is said as in [simpleAmount]. Any other as it was entered.
  String listedAmount(double grams, Entered? entered) {
    if (entered == null) {
      final isOdd = grams >= 1 && (grams * 1000).round() % 10 != 0;
      return isOdd ? simpleAmount(grams, null) : enteredGrams(grams);
    }
    final count = countOf(entered);
    return count.thousandths % 10 != 0
        ? simpleAmount(grams, entered)
        : counted(count, entered.unit);
  }

  /// As a cook would say it: "about 133 g" or "about 1 1/3 tablespoons". Without
  /// "about" if that is exactly it. Nothing is calculated with it.
  String simpleAmount(double grams, Entered? entered) {
    if (entered == null) {
      if (units == Units.us) return usWeight(grams);
      final tenths = (grams * 10).round();
      if (tenths == 0) {
        return lessThan(_onOneLine(this.grams(number(0.1, decimals: 1))));
      }
      final shown = tenths < 100 ? tenths / 10 : grams.roundToDouble();
      final amount = enteredGrams(shown);
      return shown == grams ? amount : about(_onOneLine(amount));
    }
    final count = countOf(entered);
    if (count.thousandths % 100 == 0 ||
        _fractions.containsKey(count.thousandths % 1000)) {
      return counted(count, entered.unit);
    }
    final (shown, near) = _nearest(count);
    final amount = _counted(shown, near, entered.unit);
    // 0.333 is not quite a third.
    return near == count && !shown.contains('/') ? amount : about(amount);
  }

  /// The next whole number, quarter or third if one is close, otherwise with
  /// a decimal, or two below 1.
  (String, KitchenCount) _nearest(KitchenCount count) {
    final all = count.thousandths;
    final whole = all ~/ 1000;
    final (sign, part) =
        const [
          ('', 0),
          ('¼', 250),
          ('1/3', 333),
          ('½', 500),
          ('2/3', 667),
          ('¾', 750),
          ('', 1000),
        ].reduce(
          (a, b) =>
              (all % 1000 - b.$2).abs() < (all % 1000 - a.$2).abs() ? b : a,
        );
    final near = KitchenCount.of((whole * 1000 + part) / 1000);
    if (near != null && (all % 1000 - part).abs() <= 50) {
      if (sign.isEmpty) return (kitchenCount(near), near);
      if (whole == 0) return (sign, near);
      // "1½", but "1 1/3": Figtree has no sign for a third.
      final space = sign.length > 1 ? '\u00a0' : '';
      return ('${number(whole)}$space$sign', near);
    }
    final step = all < 1000 ? 10 : 100;
    final rounded =
        KitchenCount.of((all / step).round() * step / 1000) ?? count;
    return (kitchenCount(rounded), rounded);
  }

  /// Such as "½ piece" or "2 tablespoons", in the chosen units already. For an
  /// amount as it is stored use [enteredAmount].
  String counted(KitchenCount count, KitchenUnit unit) =>
      _counted(kitchenCount(count), count, unit);

  String _counted(String shown, KitchenCount count, KitchenUnit unit) {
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
      null => shortNumber(count.number.toDouble()),
    };
  }

  /// The same as it stands in its field, without marks for thousands, and a
  /// third as somebody types it.
  String fieldCount(KitchenCount count) {
    final whole = count.thousandths ~/ 1000;
    final third = const {333: '1/3', 667: '2/3'}[count.thousandths % 1000];
    if (third != null) return whole == 0 ? third : '$whole $third';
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
  String recentDay(DateTime day, {required DateTime today}) =>
      switch (_daysAgo(day, today)) {
        >= 0 && < 7 => dayName(day, today: today),
        _ => this.day(day),
      };

  /// Such as "Today", "Yesterday" or "Sunday", however long ago it was.
  String dayName(DateTime day, {required DateTime today}) =>
      switch (_daysAgo(day, today)) {
        0 => this.today,
        1 => yesterday,
        _ => _weekday(day),
      };

  String _weekday(DateTime day) =>
      toBeginningOfSentenceCase(DateFormat.EEEE(localeName).format(day));

  /// Such as "27 December", with the year only if it is another one than now.
  String dayAndMonth(DateTime day, {required DateTime today}) =>
      day.year == today.year
      ? DateFormat(
          localeName == 'de' ? 'd. MMMM' : 'd MMMM',
          localeName,
        ).format(day)
      : this.day(day);

  /// Such as "Yesterday, 30 December".
  String dayNameAndDate(DateTime day, {required DateTime today}) =>
      '${dayName(day, today: today)}, ${dayAndMonth(day, today: today)}';

  /// What stands below [dayName]: the weekday too if that does not say it.
  String belowDayName(DateTime day, {required DateTime today}) => [
    if (_daysAgo(day, today) case 0 || 1) _weekday(day),
    dayAndMonth(day, today: today),
  ].join(', ');

  /// Such as "Yesterday" or "27 Dec", short enough for one line. With the year
  /// only if it is another one than now.
  String shortDay(DateTime day, {required DateTime today}) =>
      switch (_daysAgo(day, today)) {
        >= 0 && < 7 => dayName(day, today: today),
        _ => shortDate(day, withYear: day.year != today.year),
      };

  /// Such as "27 Dec" or "27 Dec 2026".
  String shortDate(DateTime day, {bool withYear = false}) => DateFormat(
    '${localeName == 'de' ? 'd. MMM' : 'd MMM'}${withYear ? ' y' : ''}',
    localeName,
  ).format(day);

  /// Such as "Take yesterday, 18:40", or only the time if it is today.
  String takeDayTime(DateTime day, String time, {required DateTime today}) {
    final daysAgo = _daysAgo(day, today);
    if (daysAgo == 0) return takeTime(time);
    final name = recentDay(day, today: today);
    // Inside of the English and the Polish sentence.
    final isSmall = localeName == 'en' && daysAgo == 1 || localeName == 'pl';
    return takeTime('${isSmall ? name.toLowerCase() : name}, $time');
  }

  /// The week that begins with [monday], such as "28 Dec – 3 Jan". With the year
  /// if it ended in an earlier one.
  String weekRange(DateTime monday, {required DateTime today}) {
    final sunday = DateTime.utc(monday.year, monday.month, monday.day + 6);
    final first = monday.month == sunday.month
        ? dayOfMonth(monday)
        : shortDate(monday);
    final last = shortDate(sunday, withYear: sunday.year < today.year);
    return '$first – $last'.replaceAll(' ', '\u00a0');
  }

  /// Such as "Tue, Thu".
  String shortWeekdays(Iterable<DateTime> days) =>
      days.map(shortWeekday).join(', ');

  /// Such as "December 2026".
  String month(DateTime day) =>
      toBeginningOfSentenceCase(DateFormat('LLLL y', localeName).format(day));

  /// Such as "Thursday, 31 December", without the year.
  String weekdayAndDate(DateTime day) =>
      '${_weekday(day)}, ${dayAndMonth(day, today: day)}';

  /// The day alone: "31", in German "31.".
  String dayOfMonth(DateTime day) =>
      localeName == 'de' ? '${day.day}.' : '${day.day}';

  /// Such as "Mon".
  String shortWeekday(DateTime day) => toBeginningOfSentenceCase(
    // German and Polish have a full stop, which only takes room in a table.
    DateFormat.E(localeName).format(day).replaceAll('.', ''),
  );

  /// In calendar days, without the hours, of which some days have 23.
  static int _daysAgo(DateTime day, DateTime today) => DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;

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

  /// The calories, or in the gym view "29 g protein, 350 kcal". Whatever is
  /// missing is named, never left out. [isInside] a line, behind other words, it
  /// does not begin with a capital where the language has none there.
  String values(
    Nutrients nutrients, {
    required bool isGym,
    bool isInside = false,
    ShownFor shownFor = ShownFor.serving,
  }) {
    final shown = roundForDisplay(
      nutrients[Nutrient.calories],
      Nutrient.calories,
      shownFor,
    );
    final isUnknown = shown is ShownUnknown;
    final calories = shownAmount(shown, NutrientUnit.kilocalorie);
    return !isGym
        ? (isUnknown
              ? (isInside ? caloriesUnknownInside : caloriesUnknown)
              : calories)
        : [
            proteinIn(nutrients, isInside: isInside, shownFor: shownFor),
            isUnknown ? caloriesUnknownInside : _onOneLine(calories),
          ].join(', ');
  }

  /// Such as "29 g protein" or "protein unknown", with [isInside] as in
  /// [values].
  String proteinIn(
    Nutrients nutrients, {
    bool isInside = false,
    ShownFor shownFor = ShownFor.serving,
  }) => switch (roundForDisplay(
    nutrients[Nutrient.protein],
    Nutrient.protein,
    shownFor,
  )) {
    ShownUnknown() => isInside ? proteinUnknownInside : proteinUnknown,
    ShownTraces() => proteinTraces,
    final shown => proteinOf(
      _onOneLine(shownAmount(shown, Nutrient.protein.unit)),
    ),
  };

  /// [values] of one portion.
  String valuesPerPortion(
    Nutrients portion, {
    required bool isGym,
    bool isInside = false,
  }) {
    final shown = values(portion, isGym: isGym, isInside: isInside);
    return hasValues(portion, isGym: isGym) ? caloriesPerPortion(shown) : shown;
  }

  /// Whether [values] has any number or traces.
  bool hasValues(
    Nutrients nutrients, {
    required bool isGym,
    ShownFor shownFor = ShownFor.serving,
  }) => [
    Nutrient.calories,
    if (isGym) Nutrient.protein,
  ].any((it) => roundForDisplay(nutrients[it], it, shownFor) is! ShownUnknown);

  /// [values] of 100 g. For a package it can be "per 100 ml"; null says that
  /// nobody knows which.
  String valuesPer100Grams(
    Nutrients per100Grams, {
    required bool isGym,
    bool isInside = false,
    bool? isPer100Millilitres = false,
  }) {
    if (!isGym) {
      return caloriesPer100Grams(
        per100Grams,
        isInside: isInside,
        isPer100Millilitres: isPer100Millilitres,
      );
    }
    const shownFor = ShownFor.per100Grams;
    final shown = values(
      per100Grams,
      isGym: true,
      isInside: isInside,
      shownFor: shownFor,
    );
    return hasValues(per100Grams, isGym: true, shownFor: shownFor)
        ? _perHundred(shown, isPer100Millilitres)
        : shown;
  }

  /// An amount as a list says it: as it was entered, or in the gym view always
  /// in grams.
  String shownAmountOf(double grams, Entered? entered, {required bool isGym}) =>
      listedAmount(grams, isGym ? null : entered);

  /// Such as "741 kcal per 100 g". [isInside] as in [values], and
  /// [isPer100Millilitres] as in [valuesPer100Grams].
  String caloriesPer100Grams(
    Nutrients per100Grams, {
    bool isInside = false,
    bool? isPer100Millilitres = false,
  }) {
    const calories = Nutrient.calories;
    final amount = roundForDisplay(
      per100Grams[calories],
      calories,
      ShownFor.per100Grams,
    );
    if (amount is ShownUnknown) {
      return isInside ? caloriesUnknownInside : caloriesUnknown;
    }
    return _perHundred(shownAmount(amount, calories.unit), isPer100Millilitres);
  }

  String _perHundred(String shown, bool? isPer100Millilitres) =>
      switch (isPer100Millilitres) {
        true => perHundredMillilitres(shown),
        false => withOunces(perHundredGrams(shown)),
        null => withOunces(perHundredGramsOrMillilitres(shown)),
      };

  /// With other words before it the line may break, but not inside of "1 g".
  static String _onOneLine(String amount) => amount.replaceAll(' ', '\u00a0');

  String _withUnit(String number, NutrientUnit unit) => switch (unit) {
    NutrientUnit.kilocalorie => kilocalories(number),
    NutrientUnit.gram => grams(number),
    NutrientUnit.milligram => milligrams(number),
    NutrientUnit.microgram => micrograms(number),
  };
}
