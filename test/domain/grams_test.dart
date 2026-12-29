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
}
