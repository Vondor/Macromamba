// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/daily_amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import 'generated/app_texts.dart';
import 'numbers.dart';
import 'nutrient_names.dart';

/// What the app says about an amount beside the one for a day.
extension DailyWords on AppTexts {
  /// The few words beside the bar.
  String dayWord(DayComparison it) {
    if (it.isAboveUpperLevel) {
      final level = dayNumber(it.day.nutrient, it.day.upperLevel!);
      return it.isJustAboveUpperLevel
          ? dayJustAboveUpper(level)
          : dayAboveUpper(level);
    }
    if (it.isMaybeAboveUpperLevel) return dayMaybeAboveUpper;
    switch (it.day.kind) {
      case DailyKind.reference:
        return dayPercentOf(dayPercent(it), dailyNumber(it.day));
      case DailyKind.limit:
        return it.isOverDay ? dayOverLimit : dayPercentOfLimit(dayPercent(it));
      case DailyKind.goal:
        if (it.value == 0) return dayNone;
        if (it.isAtLeast && it.word == DayWord.little) return dayMaybeMore;
        final word = switch (it.word) {
          DayWord.little => dayLittle,
          DayWord.some => daySome,
          DayWord.goodPart => dayGoodPart,
          DayWord.wholeDay => dayWhole,
        };
        return it.isAtLeast ? atLeast(word) : word;
    }
  }

  /// The words of [dayWord] as sentences, with what they are about. Null if
  /// there is nothing to warn of.
  String? dayWarning(DayComparison it) {
    if (!it.hasWarning) return null;
    final word = dayWord(it);
    return [
      '${word[0].toUpperCase()}${word.substring(1)}.',
      if (it.isMaybeAboveUpperLevel) dayMaybeAboveText,
      dayLongTime,
    ].join(' ');
  }

  /// The share of [day] and what the number is.
  String dayShare(DailyAmount day, DayComparison? it) {
    final daily = dailyNumber(day);
    if (it == null) {
      return day.source == DailySource.euLabel
          ? dayReferenceIs(daily)
          : day.kind == DailyKind.limit
          ? dayLimitIs(daily)
          : dayGoalIs(daily);
    }
    final share = dayPercent(it);
    return switch (day.kind) {
      DailyKind.goal => dayOfGoal(share, daily),
      DailyKind.limit when day.isOwnLimit => dayOfReference(share, daily),
      DailyKind.limit => dayOfLimit(share, daily),
      DailyKind.reference => dayPercentOf(share, daily),
    };
  }

  /// Such as "46%", "at least 46%" or "less than 1%".
  String dayPercent(DayComparison it) => switch (it.percent) {
    null => lessThan(percent(number(1))),
    final value when it.isAtLeast => atLeast(percent(number(value))),
    final value => percent(number(value)),
  };

  String dailyNumber(DailyAmount day) => dayNumber(day.nutrient, day.value);

  /// [value] of a table, with all its decimals: 11.7 mg, not 12 mg.
  String dayNumber(Nutrient nutrient, double value) => shownAmount(
    ShownNumber(value, decimals: value == value.roundToDouble() ? 0 : 1),
    nutrient.unit,
  ).onOneLine;

  /// The name where no row of the whole stands above it: "Saturated fat", not
  /// "of which saturated".
  String nameAlone(Nutrient nutrient) =>
      nutrient == Nutrient.saturatedFat ? saturatedFat : nutrientName(nutrient);

  /// "Niacin, vitamin B12, protein and 2 more".
  String someNames(List<Nutrient> nutrients) {
    final named = DaySummary.named(nutrients.length);
    // A name stays on one line where it can.
    final names = nutrients
        .take(named)
        .map((it) => nameAlone(it).onOneLine)
        .join(', ');
    return named == nutrients.length
        ? names
        : dayAndMore(names, number(nutrients.length - named));
  }

  /// What one has to know about this daily amount, or null.
  String? dayNote(DailyAmount day) {
    final nutrient = day.nutrient;
    final amount = dailyNumber(day);
    String other(double value) => dayNumber(nutrient, value);
    String perMegajoule() => dayNotePerEnergy(
      other(day.value / DailyAmount.megajoules),
      number(DailyAmount.megajoules),
      kilocalories(number(2400)).onOneLine,
    );
    String forWomen() => dayNoteWomen(amount, other(day.women!));
    return switch (nutrient) {
      Nutrient.calories => dayNoteCalories,
      Nutrient.protein => dayNoteProtein(
        grams(number(DailyAmount.proteinPerKilogram, decimals: 2)).onOneLine,
        amount,
      ),
      Nutrient.salt => dayNoteSalt(amount),
      Nutrient.saturatedFat => dayNoteSaturatedFat(amount),
      Nutrient.vitaminA =>
        '${forWomen()} ${dayNoteVitaminA(other(day.animalUpperLevel!))}',
      Nutrient.vitaminB1 || Nutrient.niacin => perMegajoule(),
      Nutrient.vitaminD => dayNoteVitaminD,
      Nutrient.vitaminK => dayNoteVitaminK,
      Nutrient.calcium => dayNoteCalcium(
        amount,
        other(DailyAmount.calciumFrom25),
      ),
      Nutrient.iron => dayNoteIron(amount, other(DailyAmount.ironOfOthers)),
      Nutrient.zinc =>
        '${forWomen()} '
            '${dayNoteZinc(milligrams(number(DailyAmount.phytateMilligrams)).onOneLine)}',
      _ => day.women == null ? null : forWomen(),
    };
  }

  String sourceName(DailySource source) => switch (source) {
    DailySource.efsa => sourceEfsa,
    DailySource.who => sourceWho,
    DailySource.euLabel => sourceEuLabel,
  };

  String sourceUse(DailySource source) => switch (source) {
    DailySource.efsa => sourceEfsaFor,
    DailySource.who => sourceWhoFor(
      dailyNumber(DailyAmount.of(Nutrient.salt)!),
    ),
    DailySource.euLabel => sourceEuLabelFor,
  };
}

extension on String {
  /// With no-break spaces.
  String get onOneLine => replaceAll(' ', '\u00a0');
}
