// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/grams.dart';

void main() {
  test('the steps grow with the amount and end on round numbers', () {
    for (final (grams, more) in [
      (0, 1), (1, 2), (19, 20), (20, 25), (22.5, 25), (95, 100), (100, 110),
      (490, 500), (500, 550), (1950, 2000), (2000, 2100), //
    ]) {
      expect(moreGrams(grams.toDouble()), more, reason: '$grams');
    }
    for (final (grams, less) in [
      (2100, 2000), (2000, 1950), (500, 490), (100, 95), (22.5, 20), (20, 19),
      (2, 1), //
    ]) {
      expect(lessGrams(grams.toDouble()), less, reason: '$grams');
    }
  });

  test('less never ends at 0', () {
    for (final grams in [1.0, 0.5, leastGrams]) {
      expect(lessGrams(grams), grams);
    }
  });

  test('weights are added and compared without noise', () {
    expect(0.1 + 0.2, isNot(0.3));
    expect(sumOfGrams([0.1, 0.2]), 0.3);
    expect(sumOfGrams([500, 255, 400, 160, 20, 250]), 1585);
    expect(sumOfGrams([]), 0);
    expect(gainedGrams(finished: 1900, ingredients: 1585), 315);
    expect(gainedGrams(finished: 1300.1, ingredients: 1585), -284.9);
    expect(gainedGrams(finished: 0.3, ingredients: 0.1 + 0.2), 0);
  });

  test(
    'as much more of a weight, to the thousandth of a gram, and never 0',
    () {
      expect(scaledGrams(120, from: 1, to: 21), 2520);
      expect(scaledGrams(0.1, from: 1, to: 3), 0.3);
      expect(scaledGrams(100, from: 3, to: 1), 33.333);
      expect(scaledGrams(100, from: 3, to: 6), 200);
      expect(scaledGrams(leastGrams, from: 999, to: 1), leastGrams);
      // Rounded thirds and sevenths add up again.
      expect(scaledGrams(33.333, from: 1, to: 3), 100);
      expect(scaledGrams(133.333, from: 1, to: 21), 2800);
      expect(scaledGrams(71.429, from: 1, to: 7), 500);
      // But not what somebody weighed.
      expect(scaledGrams(33.33, from: 1, to: 3), 99.99);
      expect(scaledGrams(99.999, from: 3, to: 3), 99.999);
      // What is stored stays, however exact it is.
      expect(scaledGrams(1 / 3, from: 7, to: 7), 1 / 3);
    },
  );
}
