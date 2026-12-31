// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/average.dart';

void main() {
  Amount known(double value) => Amount.known(value);

  test('a day that is not completely known is left out', () {
    expect(
      averageOf([
        for (final it in [1905.0, 2020.0, 1980.0, 2960.0, 2140.0]) known(it),
        Amount.atLeast(2310),
        const Amount.unknown(),
      ]),
      (amount: known(2201), days: 5),
    );
  });

  test('a true 0 and traces count: they are known', () {
    expect(averageOf([known(0), known(1000)]), (amount: known(500), days: 2));
    expect(averageOf([const Amount.traces(), known(1000)]), (
      amount: known(500),
      days: 2,
    ));
  });

  test('without a complete day it is "at least", over all of them', () {
    expect(averageOf([Amount.atLeast(2000), const Amount.unknown()]), (
      amount: Amount.atLeast(1000),
      days: 2,
    ));
    expect(averageOf([const Amount.unknown()]), (
      amount: const Amount.unknown(),
      days: 1,
    ));
  });

  test('of no days there is none, and not 0', () {
    expect(averageOf(const []), isNull);
  });
}
