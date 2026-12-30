// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/meal.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/nutrition/rounding.dart';

import 'example_foods.dart';

double known(Amount amount) => (amount as KnownAmount).value;

ShownNumber shown(
  Nutrients of,
  Nutrient nutrient, [
  ShownFor shownFor = ShownFor.serving,
]) => roundForDisplay(of[nutrient], nutrient, shownFor) as ShownNumber;

/// Compares with a row of the table in section 6, printed with 2 decimals.
void expectRow(Nutrients actual, List<double> row) {
  for (final (i, nutrient) in columns.indexed) {
    expect(
      known(actual[nutrient]),
      closeTo(row[i], 0.005 + 1e-9),
      reason: '$nutrient',
    );
  }
}

void main() {
  final chili = Meal(chiliIngredients);
  final prep = Meal(prepIngredients);

  group('example table of section 6', () {
    test('chili', () {
      expectRow(chili.total, [
        2511.55,
        145.87,
        94.65,
        255.25,
        25.37,
        26.96,
        2.93,
      ]);
      expectRow(chili.portion(4), [
        627.89,
        36.47,
        23.66,
        63.81,
        6.34,
        6.74,
        0.73,
      ]);
      expectRow(chili.per100GramsFinished(1900), [
        132.19,
        7.68,
        4.98,
        13.43,
        1.34,
        1.42,
        0.15,
      ]);
    });

    test('prep', () {
      expectRow(prep.total, [7340.4, 617, 96.6, 976.5, 35.4, 61.8, 5.5]);
      expectRow(prep.portion(7), [
        1048.63,
        88.14,
        13.8,
        139.5,
        5.06,
        8.83,
        0.79,
      ]);
      expectRow(prep.portion(10), [
        734.04,
        61.7,
        9.66,
        97.65,
        3.54,
        6.18,
        0.55,
      ]);
      expectRow(prep.portion(14), [
        524.31,
        44.07,
        6.9,
        69.75,
        2.53,
        4.41,
        0.39,
      ]);
    });

    test('a day adds up meals', () {
      final breakfast = Meal([ingredient(skyr, 200), ingredient(banana, 120)]);
      expectRow(breakfast.total, [237.6, 23.32, 0.64, 32, 28.4, 2.4, 0.2]);
      final day = Nutrients.sum([
        breakfast.total,
        prep.portion(14),
        chili.portion(4),
      ]);
      expectRow(day, [1389.8, 103.86, 31.2, 165.56, 37.27, 13.55, 1.33]);
    });
  });

  group('acceptance points of M2.7', () {
    test('chili: whole pot and 1 of 4 portions', () {
      expect(known(chili.total[Nutrient.calories]), closeTo(2511.55, 1e-9));
      expect(known(chili.total[Nutrient.protein]), closeTo(145.87, 1e-9));
      expect(known(chili.total[Nutrient.fat]), closeTo(94.65, 1e-9));
      expect(known(chili.total[Nutrient.carbohydrates]), closeTo(255.25, 1e-9));
      final portion = chili.portion(4);
      expect(shown(portion, Nutrient.calories).value, 628);
      expect(shown(portion, Nutrient.protein).value, 36);
      expect(shown(portion, Nutrient.fat).value, 24);
      expect(shown(portion, Nutrient.carbohydrates).value, 64);
    });

    test('finished weight 1,900 g: 100 g and a plate of 400 g', () {
      final per100 = chili.per100GramsFinished(1900);
      final expected = {
        Nutrient.calories: (132.0, 0),
        Nutrient.protein: (7.7, 1),
        Nutrient.fat: (5.0, 1),
        Nutrient.carbohydrates: (13.4, 1),
      };
      expected.forEach((nutrient, value) {
        final number = shown(per100, nutrient, ShownFor.per100Grams);
        expect((number.value, number.decimals), value, reason: '$nutrient');
      });
      final plate = chili.plate(grams: 400, finishedGrams: 1900);
      expect(shown(plate, Nutrient.calories).value, 529);
    });

    test('unknown: iron without a value for oil is at least 5.1 mg', () {
      expect((chili.total[iron] as AtLeastAmount).value, closeTo(20.4, 1e-9));
      final portion = chili.portion(4);
      expect((portion[iron] as AtLeastAmount).value, closeTo(5.1, 1e-9));
      final number = shown(portion, iron);
      expect((number.value, number.decimals, number.atLeast), (5.1, 1, true));
    });

    test('unknown: at least is rounded down', () {
      final pot = Nutrients({iron: Amount.atLeast(5.99)});
      expect(shown(pot, iron).value, 5.9);
      final salt = Nutrients({Nutrient.salt: Amount.atLeast(0.79)});
      expect(shown(salt, Nutrient.salt).value, 0.7);
    });

    test('unknown: no ingredient has a value', () {
      expect(chili.total[vitaminD], const Amount.unknown());
      expect(
        roundForDisplay(chili.portion(4)[vitaminD], vitaminD, ShownFor.serving),
        isA<ShownUnknown>(),
      );
    });

    test('unknown: all have a value, and a true 0 stays 0', () {
      final withoutOil = Meal([
        for (final i in chiliIngredients)
          if (i.per100Grams != oil) i,
      ]);
      expect(withoutOil.total[iron], isA<KnownAmount>());
      final beefOnly = Meal([ingredient(beef, 500)]).portion(4);
      expect(beefOnly[sugar], Amount.known(0));
      final zero = shown(beefOnly, sugar);
      expect((zero.value, zero.decimals), (0, 0));
      expect((zero.atLeast, zero.roundedToZero), (false, false));
    });

    test('rounding only for display: the chili rows add up to 2,512', () {
      final rows = [
        for (final i in chiliIngredients)
          shown(i.nutrients, Nutrient.calories).value,
      ];
      expect(rows, [1060, 268, 84, 48, 177, 875]);
      expect(rows.reduce((a, b) => a + b), 2512);
      expect(shown(chili.total, Nutrient.calories).value, 2512);
    });

    test('50 kg of butter are 370,500 kcal', () {
      final pot = Meal([ingredient(butter, 50000)]).total;
      expect(shown(pot, Nutrient.calories).value, 370500);
    });
  });

  group('amounts that make no sense', () {
    const bad = [double.nan, double.infinity, double.negativeInfinity, -1.0];

    void expectAllUnknown(Nutrients actual) {
      for (final nutrient in [...columns, iron]) {
        expect(actual[nutrient], const Amount.unknown());
      }
    }

    test('portions', () {
      for (final portions in <num>[0, 0.0, -0.0, 0.5, -4, ...bad]) {
        expectAllUnknown(chili.portion(portions));
      }
      expectRow(chili.portion(1), [
        for (final nutrient in columns) known(chili.total[nutrient]),
      ]);
    });

    test('finished weight', () {
      for (final weight in <double?>[null, 0, ...bad]) {
        expectAllUnknown(chili.per100GramsFinished(weight));
        expectAllUnknown(chili.plate(grams: 400, finishedGrams: weight));
      }
    });

    test('plate', () {
      for (final grams in bad) {
        expectAllUnknown(chili.plate(grams: grams, finishedGrams: 1900));
      }
      final empty = chili.plate(grams: 0, finishedGrams: 1900);
      expect(empty[Nutrient.calories], Amount.known(0));
      expect(empty[vitaminD], const Amount.unknown());
    });

    test('an ingredient with a broken weight is a gap in the pot', () {
      for (final grams in bad) {
        final pot = Meal([ingredient(beef, 500), ingredient(rice, grams)]);
        expect(pot.total[Nutrient.calories], Amount.atLeast(1060));
      }
    });

    test('0 g is no weight; an unknown value stays unknown', () {
      final pot = Meal([ingredient(oil, 0)]).total;
      expect(pot[Nutrient.calories], Amount.known(0));
      expect(pot[iron], const Amount.unknown());
    });

    test('a result too large for a number is unknown', () {
      final pot = Meal([ingredient(butter, double.maxFinite)]).total;
      expect(pot[Nutrient.calories], const Amount.unknown());
    });

    test('an empty meal shows no silent 0', () {
      final empty = Meal([]);
      expectAllUnknown(empty.total);
      expectAllUnknown(empty.portion(4));
      expectAllUnknown(empty.per100GramsFinished(1900));
    });
  });

  test('the same id in another unit is never added up', () {
    const inMicrograms = Nutrient(
      'FE',
      NutrientUnit.microgram,
      NutrientRounding.small,
    );
    final sum = Nutrients.sum([
      Nutrients({iron: Amount.known(2)}),
      Nutrients({inMicrograms: Amount.known(500)}),
    ]);
    expect(sum[iron], Amount.atLeast(2));
    expect(sum[inMicrograms], Amount.atLeast(500));
  });

  test('a meal does not change with the lists it was made from', () {
    final values = {Nutrient.fat: Amount.known(10)};
    final ingredients = [ingredient(Nutrients(values), 100)];
    final pot = Meal(ingredients);
    values[Nutrient.fat] = Amount.known(99);
    ingredients.clear();
    expect(pot.total[Nutrient.fat], Amount.known(10));
  });

  group('what a finished meal can weigh', () {
    Meal of(double grams, Map<Nutrient, Amount> per100Grams) =>
        Meal([Ingredient(per100Grams: Nutrients(per100Grams), grams: grams)]);

    test('the chili not less than its fat, carbohydrates and protein', () {
      final chili = Meal(chiliIngredients);
      // 94.65 + 255.25 + 145.87
      expect(chili.canWeigh(495.77), isTrue);
      expect(chili.canWeigh(495.76), isFalse);
      expect(chili.canWeigh(190), isFalse);
      expect(chili.canWeigh(1.9), isFalse);
      expect(chili.canWeigh(1900), isTrue);
    });

    test('pure oil and sugar their own weight, but not less', () {
      final oil = {
        Nutrient.calories: Amount.known(900),
        Nutrient.fat: Amount.known(100),
      };
      final sugar = {
        Nutrient.calories: Amount.known(400),
        Nutrient.carbohydrates: Amount.known(100),
      };
      for (final food in [oil, sugar]) {
        for (var i = 1; i < 3000; i++) {
          final grams = i * 0.7;
          expect(of(grams, food).canWeigh(grams), isTrue, reason: '$grams');
          expect(of(grams, food).canWeigh(grams * 0.999), isFalse);
        }
      }
    });

    test('is judged by what is known', () {
      final calories = {Nutrient.calories: Amount.known(450)};
      expect(of(100, calories).canWeigh(50), isTrue);
      expect(of(100, calories).canWeigh(49.9), isFalse);
      final fat = {Nutrient.fat: Amount.atLeast(50)};
      expect(of(100, fat).canWeigh(50), isTrue);
      expect(of(100, fat).canWeigh(49.9), isFalse);
      expect(of(100, const {}).canWeigh(0.001), isTrue);
    });
  });

  group('a day of the example prep', () {
    test('has the numbers of step M3.5, rounded once', () {
      final prep = Meal(prepIngredients);
      expect(shown(prep.total, Nutrient.calories).value, 7340);
      for (final (portions, calories, protein) in [
        (7, 1049, 88),
        (10, 734, 62),
        (14, 524, 44),
        (21, 350, 29),
      ]) {
        final portion = prep.portion(portions);
        expect(shown(portion, Nutrient.calories).value, calories);
        expect(shown(portion, Nutrient.protein).value, protein);
      }
      final day = prep.perDay(mealsPerDay: 3, portions: 21);
      expect(shown(day, Nutrient.calories).value, 1049);
      expect(shown(day, Nutrient.protein).value, 88);
    });

    test('says no more than is known', () {
      final day = Meal([
        ingredient(rice, 700),
        ingredient(
          Nutrients({
            Nutrient.fat: const Amount.traces(),
            Nutrient.salt: const Amount.traces(),
          }),
          100,
        ),
      ]).perDay(mealsPerDay: 3, portions: 21);
      expect(day[Nutrient.calories], Amount.atLeast(350));
      expect(day[Nutrient.alcohol], const Amount.unknown());
      final traces = Meal([
        ingredient(Nutrients({Nutrient.fat: const Amount.traces()}), 100),
      ]).perDay(mealsPerDay: 3, portions: 21);
      expect(traces[Nutrient.fat], const Amount.traces());
      expect(
        Meal(prepIngredients)
            .perDay(mealsPerDay: 3, portions: 0)[Nutrient.calories],
        const Amount.unknown(),
      );
    });
  });
}
