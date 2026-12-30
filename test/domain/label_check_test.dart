// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/domain/label_check.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

/// Values of a package; what is left out is unknown.
Nutrients _label(
  double? calories, {
  double? carbs,
  double? fat,
  double? protein,
  double? sugar,
  double? saturated,
  double? fibre,
  double? salt,
}) => Nutrients({
  for (final (nutrient, value) in [
    (Nutrient.calories, calories),
    (Nutrient.carbohydrates, carbs),
    (Nutrient.fat, fat),
    (Nutrient.protein, protein),
    (Nutrient.sugar, sugar),
    (Nutrient.saturatedFat, saturated),
    (Nutrient.fibre, fibre),
    (Nutrient.salt, salt),
  ])
    if (value != null) nutrient: Amount.known(value),
});

String _said(Nutrients values, {bool isSurelyCalories = false}) => [
  for (final it in checkLabel(values, isSurelyCalories: isSurelyCalories))
    switch (it) {
      TooMuchInIt(:final grams) => '${grams.toStringAsFixed(1)} g',
      MoreSugarThanCarbs() => 'sugar',
      MoreSaturatedThanFat() => 'saturated',
      LooksLikeKilojoules(:final calories) => 'kJ ${calories.round()}',
      MaybeKilojoules() => 'kcal or kJ?',
      ImpossibleCalories() => 'impossible',
      TooManyCalories(:final expected) => 'too many, ${expected.round()}',
      TooFewCalories(:final expected) => 'too few, ${expected.round()}',
    },
].join('; ');

void main() {
  test('usual packages are taken without a question', () {
    for (final (name, values) in [
      ('protein pasta', _label(341, carbs: 40, fat: 3.5, protein: 32)),
      (
        'its fibre too',
        _label(341, carbs: 40, fat: 3.5, protein: 32, fibre: 8),
      ),
      ('protein powder', _label(378, carbs: 6, fat: 6, protein: 75, salt: 0.5)),
      ('oil', _label(828, carbs: 0, fat: 92, protein: 0)),
      ('pure oil', _label(900, carbs: 0, fat: 100, protein: 0)),
      ('sugar', _label(400, carbs: 100, fat: 0, protein: 0, sugar: 100)),
      ('water', _label(0, carbs: 0, fat: 0, protein: 0)),
      ('cola without sugar', _label(0.3, carbs: 0, fat: 0, protein: 0)),
      ('pickles', _label(18, carbs: 1.9, fat: 0.2, protein: 0.9, salt: 1.2)),
      ('nothing known', _label(null)),
      ('only calories', _label(250)),
      // Step M4.3: taken as typed.
      ('carbs and calories', _label(250, carbs: 60)),
    ]) {
      expect(_said(values), '', reason: name);
    }
  });

  test('more than 100 g in 100 g', () {
    expect(_said(_label(null, carbs: 60, fat: 20, protein: 20)), '');
    // Each number of a package is rounded.
    expect(_said(_label(null, carbs: 60, fat: 20, protein: 21)), '');
    expect(_said(_label(null, carbs: 60, fat: 20, protein: 21.1)), '101.1 g');
    expect(
      _said(_label(null, carbs: 60, fat: 20, protein: 15, fibre: 4, salt: 3)),
      '102.0 g',
    );
    // Sugar and saturated fat are already in it.
    expect(
      _said(
        _label(null, carbs: 60, sugar: 60, fat: 20, saturated: 20, protein: 20),
      ),
      '',
    );
    // 0.1 + 0.2 is not exactly 0.3.
    expect(_said(_label(null, carbs: 99.7, fat: 0.1, protein: 0.2)), '');
  });

  test('a part is not more than the whole', () {
    expect(_said(_label(null, carbs: 10, sugar: 12)), 'sugar');
    expect(_said(_label(null, fat: 3, saturated: 5)), 'saturated');
    // Rounded to other decimals.
    expect(_said(_label(null, carbs: 0.5, sugar: 0.6)), '');
    expect(_said(_label(null, fat: 3, saturated: 3.1)), '');
    expect(_said(_label(null, fat: 3, saturated: 3.11)), 'saturated');
    // As on the package.
    expect(
      _said(_label(null, fat: 3, saturated: 5, carbs: 1, sugar: 2)),
      'saturated; sugar',
    );
    // Nobody knows how many carbs there are.
    expect(_said(_label(null, sugar: 12, saturated: 5)), '');
  });

  test('kilojoules are found, also with half of the values', () {
    expect(_said(_label(1427, carbs: 40, fat: 3.5, protein: 32)), 'kJ 341');
    expect(_said(_label(1427)), 'kJ 341');
    // Below 900 nobody can tell it from a sweet drink with alcohol.
    final juice = _label(251, carbs: 12, fat: 0.4, protein: 1);
    expect(_said(juice), 'kcal or kJ?');
    expect(_said(juice, isSurelyCalories: true), 'too many, 56');
    expect(_said(_label(95, carbs: 5.15, fat: 0, protein: 0)), 'kcal or kJ?');
    expect(_said(_label(251, carbs: 12)), '');
    expect(_said(_label(3700, carbs: 0, fat: 100, protein: 0)), 'kJ 884');
    expect(_said(_label(4000)), 'impossible');
  });

  test('calories that the rest does not make', () {
    expect(
      _said(_label(500, carbs: 40, fat: 3.5, protein: 32)),
      'too many, 320',
    );
    expect(_said(_label(35, carbs: 40, fat: 3.5, protein: 32)), 'too few, 320');
    // Beer: the question says that it can be the alcohol.
    expect(_said(_label(42, carbs: 3.1, fat: 0, protein: 0.5)), 'too many, 14');
    // More may be in it, but not less.
    expect(_said(_label(500, carbs: 40)), '');
    expect(_said(_label(35, carbs: 40)), 'too few, 160');
    expect(_said(_label(0, carbs: 40, fat: 3.5, protein: 32)), 'too few, 320');
  });

  test('nearly all foods of the database would pass', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final foods = (await openBasicFoods()).all;
    final asked = [
      for (final food in foods)
        if (checkLabel(food.per100Grams).isNotEmpty) food,
    ];
    printOnFailure(
      [
        for (final it in asked.take(40))
          '${it.originalName}: ${_said(it.per100Grams)}',
      ].join('\n'),
    );
    // Whoever copies one is only asked after changing a number.
    expect(asked.length, lessThan(foods.length / 50));
    expect(
      asked.where(
        (it) =>
            checkLabel(it.per100Grams).any((it) => it is LooksLikeKilojoules),
      ),
      isEmpty,
    );
  });
}
