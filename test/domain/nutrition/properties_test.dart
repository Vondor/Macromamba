// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/nutrition/rounding.dart';

/// A made-up pot. Values are whole tenths per 100 g and weights whole grams,
/// so the true sum can be kept in whole numbers beside the calculation:
/// [exact] is the known part in thousandths.
class _Pot {
  _Pot(Random random, {double gapChance = 0.3}) {
    for (var i = 1 + random.nextInt(10); i > 0; i--) {
      final grams = random.nextInt(3000);
      if (random.nextDouble() < gapChance) {
        gaps++;
        ingredients.add(_ingredient(const Amount.unknown(), grams));
      } else {
        final tenths = random.nextInt(4) == 0 ? 0 : random.nextInt(1000);
        values++;
        exact += tenths * grams;
        ingredients.add(_ingredient(Amount.known(tenths / 10), grams));
      }
    }
  }

  static Ingredient _ingredient(Amount amount, int grams) => Ingredient(
    per100Grams: Nutrients({Nutrient.fat: amount}),
    grams: grams.toDouble(),
  );

  final ingredients = <Ingredient>[];
  int exact = 0;
  int gaps = 0;
  int values = 0;
}

void main() {
  const runs = 3000;

  double? number(Amount amount) => switch (amount) {
    KnownAmount(:final value) || AtLeastAmount(:final value) => value,
    TracesAmount() || UnknownAmount() => null,
  };

  void expectSame(Amount actual, Amount expected) {
    expect(actual.runtimeType, expected.runtimeType);
    final value = number(expected);
    if (value == null) return;
    expect(number(actual), closeTo(value, 1e-9 * max(1, value)));
  }

  test('a gap is never hidden and never becomes 0', () {
    final random = Random(1);
    for (var run = 0; run < runs; run++) {
      final pot = _Pot(random);
      final meal = Meal(pot.ingredients);
      final portions = 1 + random.nextInt(20);
      final weight = 1.0 + random.nextInt(5000);
      for (final (result, shownFor) in [
        (meal.total, ShownFor.serving),
        (meal.portion(portions), ShownFor.serving),
        (meal.per100GramsFinished(weight), ShownFor.per100Grams),
        (meal.plate(grams: 0, finishedGrams: weight), ShownFor.serving),
      ]) {
        final amount = result[Nutrient.fat];
        final shown = roundForDisplay(amount, Nutrient.fat, shownFor);
        if (pot.values == 0) {
          expect(amount, isA<UnknownAmount>());
          expect(shown, isA<ShownUnknown>());
        } else if (pot.gaps > 0) {
          expect(amount, isA<AtLeastAmount>());
          if (shown is ShownNumber) {
            expect(shown.atLeast, isTrue);
            expect(shown.value, greaterThan(0));
          }
        } else {
          expect(amount, isA<KnownAmount>());
          expect((shown as ShownNumber).atLeast, isFalse);
        }
      }
    }
  });

  test('shown numbers equal the rounding of the exact sum', () {
    final random = Random(2);
    for (var run = 0; run < runs; run++) {
      final pot = _Pot(random, gapChance: run.isEven ? 0.3 : 0);
      if (pot.values == 0) continue;
      final meal = Meal(pot.ingredients);
      final portions = 1 + random.nextInt(20);
      final weight = 1 + random.nextInt(5000);

      // The true value in steps of the display is exact / divisor.
      void check(Amount amount, ShownFor shownFor, int divisor) {
        final shown = roundForDisplay(amount, Nutrient.fat, shownFor);
        final perStep = shownFor == ShownFor.per100Grams ? 10 : 1;
        final steps = shown is ShownNumber
            ? (shown.value * perStep).round()
            : 0;
        if (pot.gaps > 0) {
          expect(steps * divisor, lessThanOrEqualTo(pot.exact));
          expect(steps, pot.exact ~/ divisor);
        } else {
          expect(steps, (2 * pot.exact + divisor) ~/ (2 * divisor));
        }
      }

      check(meal.total[Nutrient.fat], ShownFor.serving, 1000);
      check(
        meal.portion(portions)[Nutrient.fat],
        ShownFor.serving,
        1000 * portions,
      );
      // exact / 1000 x 100 / weight, in tenths.
      check(
        meal.per100GramsFinished(weight.toDouble())[Nutrient.fat],
        ShownFor.per100Grams,
        weight,
      );
    }
  });

  test('the order of the ingredients does not matter', () {
    final random = Random(3);
    for (var run = 0; run < runs; run++) {
      final pot = _Pot(random);
      final meal = Meal(pot.ingredients);
      final other = Meal(pot.ingredients.toList()..shuffle(random));
      expectSame(other.total[Nutrient.fat], meal.total[Nutrient.fat]);
    }
  });

  test('scaling the amounts scales the pot; the portions make up the pot', () {
    final random = Random(4);
    for (var run = 0; run < runs; run++) {
      final pot = _Pot(random);
      final meal = Meal(pot.ingredients);
      final factor = 1 + random.nextInt(50);
      final larger = Meal([
        for (final i in pot.ingredients)
          Ingredient(per100Grams: i.per100Grams, grams: i.grams * factor),
      ]);
      final total = meal.total[Nutrient.fat];
      expectSame(larger.total[Nutrient.fat], total.scaled(factor));
      expectSame(larger.portion(factor)[Nutrient.fat], total);
      final all = Nutrients.sum(List.filled(factor, meal.portion(factor)));
      expectSame(all[Nutrient.fat], total);
      final weight = 1.0 + random.nextInt(5000);
      expectSame(
        meal.plate(grams: weight, finishedGrams: weight)[Nutrient.fat],
        total,
      );
    }
  });
}
