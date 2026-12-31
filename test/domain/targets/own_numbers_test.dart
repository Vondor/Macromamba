// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/targets/macro_split.dart';
import 'package:macromamba/domain/targets/own_numbers.dart';

void main() {
  test('own numbers: an empty field is nothing, never 0', () {
    expect(const OwnNumbers().isEmpty, isTrue);
    expect(const OwnNumbers().unlikely, isEmpty);
    expect(const OwnNumbers().isVeryLow, isFalse);
    // The picture: 2,000 kcal a day, 600 kcal and 50 g a meal.
    const picture = OwnNumbers(
      calories: 2000,
      mealCalories: 600,
      mealProteinGrams: 50,
    );
    expect(picture.isEmpty, isFalse);
    expect(picture.unlikely, isEmpty);
    expect(picture.proteinGrams, isNull);
  });

  test('own numbers: only a slip is refused', () {
    const slips = OwnNumbers(
      calories: 0,
      proteinGrams: -1,
      mealCalories: 20000.1,
      mealProteinGrams: double.nan,
    );
    expect(slips.unlikely, OwnField.values.toSet());
    const borders = OwnNumbers(
      calories: 20000,
      proteinGrams: 1000,
      mealCalories: 0.1,
      mealProteinGrams: 1000,
    );
    expect(borders.unlikely, isEmpty);
    expect(const OwnNumbers(proteinGrams: 1000.1).unlikely, {OwnField.protein});
  });

  test('own numbers: very few calories are noticed and not refused', () {
    const few = OwnNumbers(calories: 799);
    expect(few.isVeryLow, isTrue);
    expect(few.unlikely, isEmpty);
    expect(const OwnNumbers(calories: 800).isVeryLow, isFalse);
    // A single meal may be small.
    expect(const OwnNumbers(mealCalories: 300).isVeryLow, isFalse);
  });

  test('the split has the calories of the target', () {
    // 2,000 kcal, 100 g: 600 kcal = 66.7 g of fat; 2,000 - 400 - 603 = 997.
    final split = MacroSplit.of(calories: 2000, proteinGrams: 100)!;
    expect((split.protein, split.fat, split.carbs), (100, 67, 249));
    expect(split.calories, 1999);
  });

  test('without calories or protein, or without room, there is no split', () {
    expect(MacroSplit.of(calories: null, proteinGrams: 100), isNull);
    expect(MacroSplit.of(calories: 2000, proteinGrams: null), isNull);
    expect(MacroSplit.of(calories: 0, proteinGrams: 0), isNull);
    expect(MacroSplit.of(calories: double.nan, proteinGrams: 1), isNull);
    // 1,000 kcal: 33 g of fat are 297 kcal, 175 g of protein 700, 176 g 704.
    expect(MacroSplit.of(calories: 1000, proteinGrams: 175)!.carbs, 1);
    expect(MacroSplit.of(calories: 1000, proteinGrams: 176), isNull);
  });
}
