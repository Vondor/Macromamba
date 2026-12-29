// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';

void main() {
  EnergyShares of(Amount carbs, Amount fat, Amount protein) =>
      EnergyShares.of(carbs: carbs, fat: fat, protein: protein);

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
}
