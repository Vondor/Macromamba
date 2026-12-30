// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'amount.dart';
import 'nutrient.dart';
import 'nutrients.dart';
import 'rounding.dart';

/// Who says how much a day needs. The app names each with what it is used for
/// (docs/THIRD_PARTY.md); never one of them for all numbers.
enum DailySource {
  /// The EU's food safety authority.
  efsa(
    'Dietary Reference Values for nutrients, Summary report (2017)',
    'www.efsa.europa.eu',
    upperLevels: 'Overview on Tolerable Upper Intake Levels, version 11 (2025)',
  ),

  /// The World Health Organization.
  who('Sodium reduction', 'www.who.int'),

  /// The EU's rules for food labels.
  euLabel('Regulation (EU) 1169/2011, Annex XIII', 'eur-lex.europa.eu');

  const DailySource(this.document, this.address, {this.upperLevels});

  /// The title, which is a name and not translated.
  final String document;

  /// The document with the upper levels.
  final String? upperLevels;

  /// Only shown as text: the app opens no address.
  final String address;
}

enum DailyKind {
  /// Something to reach.
  goal,

  /// Something to stay below. All of it used up is no success.
  limit,

  /// Only a size to compare with: neither good nor bad.
  reference,
}

/// What a healthy adult needs of a nutrient in a day, or should stay below.
///
/// Every number stands with its table in docs/RESEARCH.md. Where women and men
/// need different amounts, it is the higher one, so that "a day's worth" is
/// true for both (D-027).
final class DailyAmount {
  const DailyAmount._(
    this.nutrient,
    this.value,
    this.source, {
    this.kind = DailyKind.goal,
    this.women,
    this.upperLevel,
    this.animalUpperLevel,
    this.isOwnLimit = false,
  });

  /// B1 and niacin are given per megajoule of food; this is our own choice of
  /// a day (docs/RESEARCH.md).
  static const megajoules = 10;
  static const _vitaminB1PerMegajoule = 0.1;
  static const _niacinPerMegajoule = 1.6;

  /// EFSA has four steps for zinc; this is our choice among them.
  static const phytateMilligrams = 600;

  /// What the notes about single nutrients name besides [value], all EFSA.
  static const calciumFrom25 = 950.0;
  static const ironOfOthers = 11.0;
  static const proteinPerKilogram = 0.83;

  static const all = [
    DailyAmount._(
      Nutrient.calories,
      2000,
      DailySource.euLabel,
      kind: DailyKind.reference,
    ),
    DailyAmount._(
      Nutrient.saturatedFat,
      20,
      DailySource.euLabel,
      kind: DailyKind.limit,
      isOwnLimit: true,
    ),
    // No goal: how much protein somebody needs depends on their weight.
    DailyAmount._(
      Nutrient.protein,
      50,
      DailySource.euLabel,
      kind: DailyKind.reference,
    ),
    DailyAmount._(Nutrient.fibre, 25, DailySource.efsa),
    DailyAmount._(Nutrient.salt, 5, DailySource.who, kind: DailyKind.limit),
    DailyAmount._(
      Nutrient.vitaminA,
      750,
      DailySource.efsa,
      women: 650,
      animalUpperLevel: 3000,
    ),
    DailyAmount._(
      Nutrient.vitaminB1,
      _vitaminB1PerMegajoule * megajoules,
      DailySource.efsa,
    ),
    DailyAmount._(Nutrient.vitaminB2, 1.6, DailySource.efsa),
    DailyAmount._(
      Nutrient.niacin,
      _niacinPerMegajoule * megajoules,
      DailySource.efsa,
    ),
    DailyAmount._(Nutrient.pantothenicAcid, 5, DailySource.efsa),
    DailyAmount._(
      Nutrient.vitaminB6,
      1.7,
      DailySource.efsa,
      women: 1.6,
      upperLevel: 12,
    ),
    DailyAmount._(Nutrient.biotin, 40, DailySource.efsa),
    DailyAmount._(Nutrient.folate, 330, DailySource.efsa),
    DailyAmount._(Nutrient.vitaminB12, 4, DailySource.efsa),
    DailyAmount._(Nutrient.vitaminC, 110, DailySource.efsa, women: 95),
    DailyAmount._(Nutrient.vitaminD, 15, DailySource.efsa, upperLevel: 100),
    DailyAmount._(
      Nutrient.vitaminE,
      13,
      DailySource.efsa,
      women: 11,
      upperLevel: 300,
    ),
    DailyAmount._(Nutrient.vitaminK, 70, DailySource.efsa),
    // From 18 to 24 years; then calciumFrom25.
    DailyAmount._(Nutrient.calcium, 1000, DailySource.efsa, upperLevel: 2500),
    DailyAmount._(Nutrient.iodine, 150, DailySource.efsa, upperLevel: 600),
    // Women before menopause; everybody else ironOfOthers.
    DailyAmount._(Nutrient.iron, 16, DailySource.efsa),
    DailyAmount._(Nutrient.magnesium, 350, DailySource.efsa, women: 300),
    DailyAmount._(Nutrient.phosphorus, 550, DailySource.efsa),
    DailyAmount._(Nutrient.potassium, 3500, DailySource.efsa),
    // With phytateMilligrams a day.
    DailyAmount._(
      Nutrient.zinc,
      11.7,
      DailySource.efsa,
      women: 9.3,
      upperLevel: 25,
    ),
  ];

  static final _of = {for (final it in all) it.nutrient: it};

  /// Null for what has no number to compare with: carbohydrates, sugar, fat
  /// and alcohol.
  static DailyAmount? of(Nutrient nutrient) => _of[nutrient];

  final Nutrient nutrient;

  /// In the unit of [nutrient].
  final double value;
  final DailySource source;
  final DailyKind kind;

  /// What women need, where [value] is the higher amount of men.
  final double? women;

  /// The most that is safe every day for a long time, EFSA. Only where it
  /// counts all food and the same forms as the app's values. For folate, niacin
  /// and magnesium it counts only what is added to food, so passing the number
  /// would say nothing. For vitamin A see [animalUpperLevel].
  final double? upperLevel;

  /// EFSA's upper level for vitamin A. It counts only the form in foods from
  /// animals, while the app's value counts the one from plants too. An amount
  /// above it may therefore be too much or not.
  final double? animalUpperLevel;

  /// The source calls [value] a reference amount for labels. Treating it as a
  /// limit is our own choice (docs/RESEARCH.md).
  final bool isOwnLimit;
}

/// How much of a day an amount is. The steps are our own choice (D-027).
enum DayWord {
  little(0),
  some(0.15),
  goodPart(0.3),
  wholeDay(1);

  const DayWord(this.from);

  /// The smallest share of a day with this word.
  final double from;
}

/// An amount beside the [DailyAmount] of its nutrient.
final class DayComparison {
  const DayComparison._(this.day, this.value, {required this.isAtLeast});

  /// Null if there is nothing to compare: no daily amount, no value, traces,
  /// or an "at least" so small that it is shown as unknown.
  static DayComparison? of(Nutrient nutrient, Amount amount) {
    final day = DailyAmount.of(nutrient);
    if (day == null) return null;
    if (roundForDisplay(amount, nutrient, ShownFor.serving) is ShownUnknown) {
      return null;
    }
    return switch (amount) {
      KnownAmount(:final value) => DayComparison._(
        day,
        value,
        isAtLeast: false,
      ),
      AtLeastAmount(:final value) => DayComparison._(
        day,
        value,
        isAtLeast: true,
      ),
      TracesAmount() || UnknownAmount() => null,
    };
  }

  final DailyAmount day;

  /// Not rounded.
  final double value;

  /// A value is missing, so it may be more.
  final bool isAtLeast;

  /// 1 is a whole day.
  double get share => value / day.value;

  /// From the exact share: 99.6 % is no whole day.
  DayWord get word =>
      DayWord.values.lastWhere((it) => _reaches(value, it.from * day.value));

  bool get isWholeDay => _reaches(value, day.value);

  /// Known to be little. "At least a little" would say nothing.
  bool get isLittle => word == DayWord.little && !isAtLeast;

  /// More than the day's [DailyAmount.value], which matters for a limit.
  bool get isOverDay => _isOver(value, day.value);

  bool get isOverLimit => day.kind == DailyKind.limit && isOverDay;

  bool get isAboveUpperLevel => switch (day.upperLevel) {
    final level? => _isOver(value, level),
    null => false,
  };

  /// The amount beside it is rounded to the upper level itself, so that a mere
  /// "above" would contradict it.
  bool get isJustAboveUpperLevel =>
      isAboveUpperLevel &&
      switch (roundForDisplay(
        isAtLeast ? Amount.atLeast(value) : Amount.known(value),
        day.nutrient,
        ShownFor.serving,
      )) {
        ShownNumber(:final value) => value <= day.upperLevel!,
        _ => false,
      };

  /// See [DailyAmount.animalUpperLevel].
  bool get isMaybeAboveUpperLevel => switch (day.animalUpperLevel) {
    final level? => _isOver(value, level),
    null => false,
  };

  /// Nothing to praise, however much of a day it is.
  bool get hasWarning =>
      isAboveUpperLevel || isMaybeAboveUpperLevel || isOverLimit;

  /// For display. It never says more than [word] does: 14.5 % is "a little", so
  /// it is shown as 14 and not as 15. Never 100 for less than all or for a
  /// passed limit, never 0 for more than nothing (then it is null), and rounded
  /// down for an "at least".
  int? get percent {
    final exact = share * 100;
    if (!exact.isFinite || exact > 1e9) return 1000000000;
    var rounded = isAtLeast ? (exact + _noise).floor() : exact.round();
    // Only a goal has the words; for the others just the whole day counts.
    final next = day.kind == DailyKind.goal
        ? DayWord.values.where((it) => it.index > word.index).firstOrNull
        : isWholeDay
        ? null
        : DayWord.wholeDay;
    if (next != null) {
      rounded = math.min(rounded, (next.from * 100).round() - 1);
    }
    if (rounded == 100 && isOverLimit && !isAtLeast) rounded = 101;
    return rounded == 0 && value > 0 ? null : rounded;
  }

  // A sum that is exactly a step can arrive a hair beside it, because binary
  // numbers cannot hold most decimals. No food value is that exact.
  static const _noise = 1e-9;
  static bool _reaches(double value, double step) =>
      value >= step * (1 - _noise);
  static bool _isOver(double value, double limit) =>
      value > limit * (1 + _noise);
}

/// What a portion has much and little of, for people who read nothing else.
final class DaySummary {
  const DaySummary._({
    required this.above,
    required this.overLimit,
    required this.maybeAbove,
    required this.wholeDay,
    required this.little,
  });

  /// If there is little of more nutrients than this, [little] is empty: every
  /// glass of water and every apple would have the same long list.
  static const mostLittle = 10;

  factory DaySummary.of(Nutrients portion) {
    final above = <(Nutrient, double)>[];
    final overLimit = <(Nutrient, double)>[];
    final maybeAbove = <(Nutrient, double)>[];
    final wholeDay = <(Nutrient, double)>[];
    final little = <(Nutrient, double)>[];
    for (final day in DailyAmount.all) {
      final nutrient = day.nutrient;
      final amount = portion[nutrient];
      final it = DayComparison.of(nutrient, amount);
      if (day.kind != DailyKind.goal) {
        if (it != null && it.isOverLimit) overLimit.add((nutrient, -it.share));
      } else if (it == null) {
        // Too little to measure is little.
        if (amount is TracesAmount) little.add((nutrient, 0));
      } else if (it.isAboveUpperLevel) {
        // Not among those with a day's worth: that would sound like praise.
        above.add((nutrient, -it.share));
      } else if (it.isMaybeAboveUpperLevel) {
        maybeAbove.add((nutrient, -it.share));
      } else if (it.word == DayWord.wholeDay) {
        wholeDay.add((nutrient, -it.share));
      } else if (it.isLittle) {
        little.add((nutrient, it.share));
      }
    }
    return DaySummary._(
      above: _sorted(above),
      overLimit: _sorted(overLimit),
      maybeAbove: _sorted(maybeAbove),
      wholeDay: _sorted(wholeDay),
      little: little.length > mostLittle ? const [] : _sorted(little),
    );
  }

  /// Above the upper level.
  final List<Nutrient> above;

  /// Limits that are passed.
  final List<Nutrient> overLimit;

  /// See [DayComparison.isMaybeAboveUpperLevel].
  final List<Nutrient> maybeAbove;

  /// The most first.
  final List<Nutrient> wholeDay;

  /// The least first. Nothing that is unknown or "at least", and empty if there
  /// are more than [mostLittle].
  final List<Nutrient> little;

  bool get hasWarning =>
      above.isNotEmpty || overLimit.isNotEmpty || maybeAbove.isNotEmpty;

  bool get isEmpty => !hasWarning && wholeDay.isEmpty && little.isEmpty;

  /// The smallest second value first, otherwise in the order they came.
  static List<Nutrient> _sorted(List<(Nutrient, double)> found) {
    final indexed = found.indexed.toList()
      ..sort((a, b) {
        final byShare = a.$2.$2.compareTo(b.$2.$2);
        return byShare != 0 ? byShare : a.$1.compareTo(b.$1);
      });
    return [for (final (_, (nutrient, _)) in indexed) nutrient];
  }

  /// How many of [count] names to write out if there is room for [most]: "and
  /// 1 more" is not shorter than the name.
  static int named(int count, {int most = 3}) =>
      count <= most + 1 ? count : math.min(count, most);
}
