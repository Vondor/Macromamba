// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/nutrition/rounding.dart';

import 'example_foods.dart';

void main() {
  const unknown = Amount.unknown();
  const traces = Amount.traces();
  final zero = Amount.known(0);
  final five = Amount.known(5);

  test('a broken number is unknown, not 0', () {
    for (final bad in [double.nan, double.infinity, -0.1]) {
      expect(Amount.known(bad), unknown);
      expect(Amount.atLeast(bad), unknown);
    }
  });

  test('sums, by the rules of FOOD_DATA.md', () {
    final cases = <(List<Amount>, Amount)>[
      ([], unknown),
      ([unknown, unknown], unknown),
      ([zero, zero], zero),
      ([five, unknown], Amount.atLeast(5)),
      ([zero, unknown], Amount.atLeast(0)),
      ([five, Amount.atLeast(1)], Amount.atLeast(6)),
      ([unknown, Amount.atLeast(1)], Amount.atLeast(1)),
      // Traces add nothing, but are neither 0 nor a gap.
      ([traces, traces], traces),
      ([traces, zero], traces),
      ([traces, five], five),
      ([traces, unknown], Amount.atLeast(0)),
    ];
    for (final (parts, expected) in cases) {
      expect(Amount.sum(parts), expected, reason: '$parts');
      expect(Amount.sum(parts.reversed), expected, reason: '$parts reversed');
    }
  });

  test('values do not change with the map they were made from', () {
    final source = {Nutrient.fat: Amount.known(1)};
    final nutrients = Nutrients(source);
    source[Nutrient.fat] = Amount.known(2);
    expect(nutrients[Nutrient.fat], Amount.known(1));
  });

  test('scaling keeps the case', () {
    expect(traces.scaled(3), traces);
    expect(unknown.scaled(0), unknown);
    expect(Amount.atLeast(3).scaled(1, 2), Amount.atLeast(1.5));
    expect(five.scaled(1, 0), unknown);
    expect(five.scaled(-1), unknown);
  });

  group('display', () {
    ShownAmount show(
      Amount amount, [
      Nutrient nutrient = Nutrient.fat,
      ShownFor shownFor = ShownFor.serving,
    ]) => roundForDisplay(amount, nutrient, shownFor);

    (double, int) number(
      double value,
      Nutrient nutrient, [
      ShownFor shownFor = ShownFor.serving,
    ]) {
      final shown = show(Amount.known(value), nutrient, shownFor);
      shown as ShownNumber;
      return (shown.value, shown.decimals);
    }

    test('whole kcal and grams; a half goes up', () {
      expect(number(87.5, Nutrient.calories), (88, 0));
      expect(number(87.49, Nutrient.calories), (87, 0));
      expect(number(4.9, Nutrient.fat), (5, 0));
      expect(number(4.94, Nutrient.calories, ShownFor.per100Grams), (5, 0));
    });

    test('salt has one decimal below 10 g', () {
      expect(number(0.7325, Nutrient.salt), (0.7, 1));
      expect(number(9.94, Nutrient.salt), (9.9, 1));
      expect(number(9.96, Nutrient.salt), (10, 0));
      expect(number(12.4, Nutrient.salt), (12, 0));
    });

    test('0.9 mg and 1.4 mg stay apart, and so do small amounts', () {
      for (final shownFor in ShownFor.values) {
        expect(number(0.9, iron, shownFor), (0.9, 2));
        expect(number(1.4, iron, shownFor), (1.4, 1));
        expect(number(0.0349, iron, shownFor), (0.03, 2));
        expect(number(0.994, iron, shownFor), (0.99, 2));
        expect(number(0.996, iron, shownFor), (1, 1));
        expect(number(9.94, iron, shownFor), (9.9, 1));
        expect(number(9.96, iron, shownFor), (10, 0));
        expect(number(278.6, iron, shownFor), (279, 0));
        // 0.29 * 100 is a little less than 29.
        final least = show(Amount.atLeast(0.29), iron, shownFor);
        expect((least as ShownNumber).value, 0.29);
        final down = show(Amount.atLeast(1.99), iron, shownFor) as ShownNumber;
        expect((down.value, down.decimals, down.atLeast), (1.9, 1, true));
      }
      expect(show(Amount.atLeast(0.009), iron), isA<ShownUnknown>());
    });

    test('binary noise does not move a step', () {
      expect(number(1.4999999999999998, Nutrient.fat), (2, 0));
      final noisy = show(Amount.atLeast(2.9999999999999996));
      expect((noisy as ShownNumber).value, 3);
      // Really below the step.
      final below = show(Amount.atLeast(2.999999)) as ShownNumber;
      expect(below.value, 2);
    });

    test('traces, and little that rounds to 0, differ from a true 0', () {
      expect(show(traces), isA<ShownTraces>());
      expect((show(Amount.known(0.3)) as ShownNumber).roundedToZero, isTrue);
      expect((show(zero) as ShownNumber).roundedToZero, isFalse);
    });

    test('never "at least 0"', () {
      expect(show(Amount.atLeast(0)), isA<ShownUnknown>());
      expect(show(Amount.atLeast(0.9)), isA<ShownUnknown>());
    });

    test('the largest numbers do not crash', () {
      for (final shownFor in ShownFor.values) {
        expect(number(double.maxFinite, Nutrient.fat, shownFor), (
          double.maxFinite,
          0,
        ));
      }
    });
  });
}
