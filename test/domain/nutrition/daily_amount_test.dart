// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/daily_amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

const _goal = DailyKind.goal;
const _limit = DailyKind.limit;
const _efsa = DailySource.efsa;
const _eu = DailySource.euLabel;

/// Typed anew from the sources, not from the code: DRV = EFSA's summary report
/// of 2017, UL = its overview of 2025, with the number of the table
/// (docs/RESEARCH.md). Women only where they need less.
const _table = <(Nutrient, double, DailyKind, DailySource, double?, double?)>[
  // Regulation (EU) 1169/2011, Annex XIII, part B.
  (Nutrient.calories, 2000, DailyKind.reference, _eu, null, null),
  (Nutrient.protein, 50, _goal, _eu, null, null),
  (Nutrient.saturatedFat, 20, _limit, _eu, null, null),
  // WHO, sodium reduction.
  (Nutrient.salt, 5, _limit, DailySource.who, null, null),
  // DRV 2.
  (Nutrient.fibre, 25, _goal, _efsa, null, null),
  // DRV 9 (men) and 11 (women), UL 3.
  (Nutrient.vitaminA, 750, _goal, _efsa, 650, null),
  // 0.1 and 1.6 mg per MJ, times 10 MJ.
  (Nutrient.vitaminB1, 1, _goal, _efsa, null, null),
  (Nutrient.niacin, 16, _goal, _efsa, null, null),
  (Nutrient.vitaminB2, 1.6, _goal, _efsa, null, null),
  (Nutrient.pantothenicAcid, 5, _goal, _efsa, null, null),
  (Nutrient.vitaminB6, 1.7, _goal, _efsa, 1.6, 12),
  (Nutrient.biotin, 40, _goal, _efsa, null, null),
  (Nutrient.folate, 330, _goal, _efsa, null, null),
  (Nutrient.vitaminB12, 4, _goal, _efsa, null, null),
  (Nutrient.vitaminC, 110, _goal, _efsa, 95, null),
  (Nutrient.vitaminD, 15, _goal, _efsa, null, 100),
  (Nutrient.vitaminE, 13, _goal, _efsa, 11, 300),
  (Nutrient.vitaminK, 70, _goal, _efsa, null, null),
  // DRV 5 (men) and 7 (women), UL 1.
  (Nutrient.calcium, 1000, _goal, _efsa, null, 2500),
  (Nutrient.iodine, 150, _goal, _efsa, null, 600),
  (Nutrient.iron, 16, _goal, _efsa, null, null),
  (Nutrient.magnesium, 350, _goal, _efsa, 300, null),
  (Nutrient.phosphorus, 550, _goal, _efsa, null, null),
  (Nutrient.potassium, 3500, _goal, _efsa, null, null),
  // At 600 mg phytate.
  (Nutrient.zinc, 11.7, _goal, _efsa, 9.3, 25),
];

DayComparison _known(Nutrient nutrient, double value) =>
    DayComparison.of(nutrient, Amount.known(value))!;

DayComparison _atLeast(Nutrient nutrient, double value) =>
    DayComparison.of(nutrient, Amount.atLeast(value))!;

void main() {
  test('every number is the one of its source', () {
    expect(DailyAmount.all, hasLength(_table.length));
    for (final (nutrient, value, kind, source, women, upper) in _table) {
      final day = DailyAmount.of(nutrient)!;
      expect(day.value, value, reason: '$nutrient');
      expect(day.kind, kind, reason: '$nutrient');
      expect(day.source, source, reason: '$nutrient');
      expect(day.women, women, reason: '$nutrient');
      expect(day.upperLevel, upper, reason: '$nutrient');
    }
    expect(DailyAmount.calciumFrom25, 950); // DRV 5, 7
    expect(DailyAmount.ironOfOthers, 11); // DRV 5, 7
    expect(DailyAmount.proteinPerKilogram, 0.83); // DRV 3
    expect(DailyAmount.phytateMilligrams, 600); // DRV 5, 7
  });

  test('what has no number for a day is not compared', () {
    expect(
      Nutrient.all.where((it) => DailyAmount.of(it) == null),
      unorderedEquals([
        Nutrient.fat,
        Nutrient.carbohydrates,
        Nutrient.sugar,
        Nutrient.alcohol,
      ]),
    );
    expect(DayComparison.of(Nutrient.sugar, Amount.known(50)), isNull);
  });

  group('the word', () {
    for (final (percent, word) in [
      (0.0, DayWord.little),
      (14.999, DayWord.little),
      (15.0, DayWord.some),
      (29.999, DayWord.some),
      (30.0, DayWord.goodPart),
      (78.2, DayWord.goodPart),
      (99.6, DayWord.goodPart),
      (99.999, DayWord.goodPart),
      (100.0, DayWord.wholeDay),
      (100000.0, DayWord.wholeDay),
    ]) {
      test('for $percent % is ${word.name}, for every goal', () {
        for (final day in DailyAmount.all.where((it) => it.kind == _goal)) {
          final value = day.value * percent / 100;
          expect(_known(day.nutrient, value).word, word, reason: '$value');
        }
      });
    }

    test('is not wrong by the noise of binary numbers', () {
      // Ten times 0.1 is 1 on paper, but a little less in the computer.
      final sum = Amount.sum(List.filled(10, Amount.known(0.1)));
      expect((sum as KnownAmount).value, lessThan(1));
      final it = DayComparison.of(Nutrient.vitaminB1, sum)!;
      expect(it.word, DayWord.wholeDay);
      expect(it.percent, 100);
    });

    test('of an “at least” counts what is known, and is never “little”', () {
      expect(_atLeast(Nutrient.iron, 4.9).word, DayWord.goodPart);
      expect(_atLeast(Nutrient.iron, 4.9).isAtLeast, isTrue);
      expect(_atLeast(Nutrient.iron, 1).isLittle, isFalse);
      expect(_known(Nutrient.iron, 1).isLittle, isTrue);
    });
  });

  test('unknown, traces and “at least” nothing are not compared', () {
    for (final amount in [
      const Amount.unknown(),
      const Amount.traces(),
      Amount.atLeast(0),
      // Shown as unknown.
      Amount.atLeast(0.004),
    ]) {
      expect(
        DayComparison.of(Nutrient.iron, amount),
        isNull,
        reason: '$amount',
      );
    }
    // A true 0 is.
    expect(_known(Nutrient.vitaminB12, 0).share, 0);
    expect(_known(Nutrient.vitaminB12, 0).percent, 0);
  });

  test('the percentage never says all, or nothing, where that is wrong', () {
    for (final (value, percent) in [
      (0.0, 0),
      (0.02, null), // 0.4 %
      (0.025, 1), // 0.5 %
      (2.3, 46),
      (4.98, 99), // 99.6 %
      (5.0, 100),
      (6.0, 120),
    ]) {
      expect(_known(Nutrient.salt, value).percent, percent, reason: '$value');
    }
    // Rounded down, so that "at least" is true.
    expect(_atLeast(Nutrient.salt, 2.349).percent, 46);
    expect(_atLeast(Nutrient.salt, 2.35).percent, 47);
    expect(_known(Nutrient.salt, double.maxFinite).percent, isNotNull);
  });

  test('a limit is passed above it, not at it', () {
    for (final nutrient in [Nutrient.salt, Nutrient.saturatedFat]) {
      final limit = DailyAmount.of(nutrient)!.value;
      expect(_known(nutrient, limit).isOverDay, isFalse);
      expect(_known(nutrient, limit * 1.001).isOverDay, isTrue);
      expect(_atLeast(nutrient, limit * 1.1).isOverDay, isTrue);
    }
  });

  group('the upper level', () {
    test('is there for the six that count all food, and for no other', () {
      expect(
        [
          for (final it in DailyAmount.all)
            if (it.upperLevel != null) it.nutrient,
        ],
        unorderedEquals([
          Nutrient.vitaminD, Nutrient.vitaminB6, Nutrient.vitaminE, //
          Nutrient.calcium, Nutrient.zinc, Nutrient.iodine,
        ]),
      );
      for (final day in DailyAmount.all.where((it) => it.upperLevel == null)) {
        final much = _known(day.nutrient, day.value * 1000);
        expect(much.isAboveUpperLevel, isFalse, reason: '${day.nutrient}');
      }
    });

    test('is passed above it, not at it or near it', () {
      for (final day in DailyAmount.all) {
        final level = day.upperLevel;
        if (level == null) continue;
        expect(_known(day.nutrient, level).isAboveUpperLevel, isFalse);
        expect(_known(day.nutrient, level * 0.99).isAboveUpperLevel, isFalse);
        expect(_known(day.nutrient, level * 1.001).isAboveUpperLevel, isTrue);
        expect(_atLeast(day.nutrient, level * 1.1).isAboveUpperLevel, isTrue);
        expect(_atLeast(day.nutrient, level * 0.9).isAboveUpperLevel, isFalse);
      }
    });
  });

  group('the summary', () {
    test('names what a portion has much and little of, and only goals', () {
      final it = DaySummary.of(
        Nutrients({
          Nutrient.calories: Amount.known(5000),
          Nutrient.salt: Amount.known(9),
          Nutrient.saturatedFat: Amount.known(0),
          Nutrient.sugar: Amount.known(0),
          Nutrient.niacin: Amount.known(16),
          Nutrient.vitaminB12: Amount.known(8),
          Nutrient.zinc: Amount.known(26),
          Nutrient.vitaminC: Amount.known(109.9),
          Nutrient.magnesium: Amount.known(60),
          Nutrient.calcium: Amount.known(140),
          Nutrient.vitaminD: Amount.known(0.7),
          Nutrient.vitaminA: const Amount.traces(),
          Nutrient.vitaminK: Amount.known(0),
          // At least, so nobody knows.
          Nutrient.iron: Amount.atLeast(0.5),
          Nutrient.fibre: const Amount.unknown(),
          Nutrient.potassium: Amount.atLeast(3600),
        }),
      );
      expect(it.above, [Nutrient.zinc]);
      expect(it.wholeDay, [
        Nutrient.vitaminB12, Nutrient.potassium, Nutrient.niacin, //
      ]);
      expect(it.little, [
        Nutrient.vitaminA, Nutrient.vitaminK, //
        Nutrient.vitaminD, Nutrient.calcium,
      ]);
    });

    test('of a portion of which nothing is known is empty', () {
      expect(DaySummary.of(Nutrients({})).isEmpty, isTrue);
    });

    test('writes out one name more rather than “and 1 more”', () {
      expect(
        [for (var i = 0; i < 7; i++) DaySummary.named(i)],
        [0, 1, 2, 3, 4, 3, 3],
      );
    });
  });
}
