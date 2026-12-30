// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';

import '../../widgets/harness.dart';

void main() {
  // With exactly the calories of the three.
  EnergyShares of(Amount carbs, Amount fat, Amount protein) =>
      sharesOf(carbs: carbs, fat: fat, protein: protein);

  /// All in one line as in the food file.
  EnergyShares food(
    double calories,
    double protein,
    double fat,
    double carbs, {
    double fibre = 0,
    double alcohol = 0,
  }) => EnergyShares.of(
    calories: Amount.known(calories),
    carbs: Amount.known(carbs),
    fat: Amount.known(fat),
    protein: Amount.known(protein),
    fibre: Amount.known(fibre),
    alcohol: Amount.known(alcohol),
  );

  test('chili, 1 of 4 portions: 4, 9 and 4 kcal per gram', () {
    final shares = of(
      Amount.known(63.8125),
      Amount.known(23.6625),
      Amount.known(36.4675),
    ) as KnownShares;
    // 255.25, 212.9625 and 145.87 of 614.0825 kcal.
    expect(shares.carbs, closeTo(0.41566, 1e-5));
    expect(shares.fat, closeTo(0.34680, 1e-5));
    expect(shares.protein, closeTo(0.23754, 1e-5));
  });

  test('traces count as nothing', () {
    final shares = of(
      const Amount.traces(),
      Amount.known(100),
      Amount.known(0),
    ) as KnownShares;
    expect((shares.carbs, shares.fat, shares.protein), (0, 1, 0));
    // But whoever shows it can tell them from a true 0.
    expect(shares.traces, (carbs: true, fat: false, protein: false));
  });

  test('water has nothing to share', () {
    final none = Amount.known(0);
    expect(of(none, none, none), isA<NothingToShare>());
    // One of them in traces is something.
    const traces = Amount.traces();
    expect(of(traces, none, none), isA<OnlyTracesToShare>());
    expect(of(none, traces, none), isA<OnlyTracesToShare>());
    expect(of(none, none, traces), isA<OnlyTracesToShare>());
  });

  test('a missing or partly missing value makes all shares unknown', () {
    final one = Amount.known(1);
    for (final gap in [const Amount.unknown(), Amount.atLeast(5)]) {
      expect(of(gap, one, one), isA<SharesUnknown>());
      expect(of(one, gap, one), isA<SharesUnknown>());
      expect(of(one, one, gap), isA<SharesUnknown>());
    }
    final huge = Amount.known(1e308);
    expect(of(huge, huge, huge), isA<SharesUnknown>());
  });

  test('dry white wine is nearly all alcohol', () {
    // 100 g, as in the food file.
    final wine = food(64, 0.1, 0, 0.33, alcohol: 8.68) as KnownShares;
    expect(wine.carbs, closeTo(0.02, 0.01));
    expect(wine.protein, closeTo(0.01, 0.01));
    expect(wine.rest, closeTo(0.97, 0.01));
    expect(wine.isRestAlcohol, isTrue);
    expect(wine.carbs + wine.fat + wine.protein + wine.rest, closeTo(1, 1e-9));
  });

  test('much fibre is a rest, but no alcohol', () {
    // 100 g of boiled lentils.
    final lentils = food(119, 9.083, 0.7, 15.5, fibre: 7.23) as KnownShares;
    expect(lentils.rest, closeTo(0.12, 0.01));
    expect(lentils.isRestAlcohol, isFalse);
    // With as much alcohol as fibre it is neither of them.
    final both = food(200, 25, 0, 0, fibre: 25, alcohol: 50 / 7);
    expect((both as KnownShares).rest, closeTo(0.5, 1e-9));
    expect(both.isRestAlcohol, isFalse);
  });

  test('a small rest has no share, and the three make the whole', () {
    final little = food(1090, 25, 50, 112.5, fibre: 45) as KnownShares;
    expect(little.rest, 0);
    expect(little.isRestAlcohol, isFalse);
    expect(little.carbs, closeTo(0.45, 1e-9));
    expect(little.fat, closeTo(0.45, 1e-9));
    expect(little.protein, closeTo(0.1, 1e-9));
    // From a tenth of the calories on it has one.
    expect(food(99, 0, 10, 0), isA<KnownShares>());
    expect((food(99, 0, 10, 0) as KnownShares).rest, 0);
    expect((food(100, 0, 10, 0) as KnownShares).rest, closeTo(0.1, 1e-9));
    // A cup of tea: the food file says 1 kcal per 100 g.
    expect(food(2.5, 0, 0, 0), isA<NothingToShare>());
  });

  test('without any of the three all can be the rest', () {
    final schnapps = food(210, 0, 0, 0, alcohol: 30) as KnownShares;
    expect((schnapps.rest, schnapps.isRestAlcohol), (1, true));
  });

  test('calories lower than their parts make no share negative', () {
    // Sugar alcohols have less than the 4 kcal per gram of carbohydrates.
    final gum = food(240, 0, 0, 100) as KnownShares;
    expect((gum.carbs, gum.rest), (1, 0));
    // The alcohol is there nevertheless.
    final liqueur = food(150, 0, 0, 20, alcohol: 12) as KnownShares;
    expect(liqueur.rest, closeTo(84 / 164, 1e-9));
    expect(liqueur.carbs, closeTo(80 / 164, 1e-9));
  });

  test('without the calories nothing is known about the rest', () {
    final one = Amount.known(1);
    EnergyShares of(Amount calories, Amount alcohol) => EnergyShares.of(
      calories: calories,
      carbs: one,
      fat: one,
      protein: one,
      alcohol: alcohol,
    );
    for (final gap in [const Amount.unknown(), Amount.atLeast(50)]) {
      expect(of(gap, one), isA<SharesUnknown>());
    }
    // Unknown alcohol is in the calories, but has no name.
    final rest = of(Amount.known(100), const Amount.unknown()) as KnownShares;
    expect(rest.rest, closeTo(0.83, 1e-9));
    expect(rest.isRestAlcohol, isFalse);
    expect(
      of(Amount.known(100), Amount.atLeast(11)),
      isA<KnownShares>().having((it) => it.isRestAlcohol, 'alcohol', isTrue),
    );
  });
}
