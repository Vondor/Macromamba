// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/eaten.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import 'example_foods.dart' as example;

void main() {
  Amount calories(Nutrients of) => of[Nutrient.calories];

  test('grams count before portions', () {
    expect(
      calories(
        eatenOf(
          example.banana,
          grams: 120,
          wholeGrams: 100,
          portions: 3,
          wholePortions: 1,
        ),
      ),
      Amount.known(111.6),
    );
    expect(
      calories(eatenOf(example.skyr, portions: 0.5, wholePortions: 2)),
      Amount.known(15.75),
    );
  });

  test('what lacks a size is unknown, not nothing and not the whole', () {
    for (final eaten in [
      eatenOf(example.skyr),
      eatenOf(example.skyr, grams: 100),
      eatenOf(example.skyr, portions: 1),
      eatenOf(example.skyr, wholeGrams: 100, wholePortions: 4),
    ]) {
      expect(calories(eaten), const Amount.unknown());
    }
  });
}
