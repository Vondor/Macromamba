// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/units.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';
import 'package:macromamba/l10n/weights.dart';

void main() {
  AppTexts us(String language) => textsIn(Locale(language), Units.us);
  String plain(String text) => text.replaceAll('\u00a0', ' ');
  Entered cups(num it) => Entered(KitchenUnit.cup, KitchenCount.of(it)!);
  const languages = ['en', 'de', 'pl'];

  test('weights in every language, with its decimal mark', () {
    for (final (language, texts) in [
      ('en', ['0.42 oz', '14.1 oz', '1 lb 4 oz', '1 lb', 'less than 0.01 oz']),
      (
        'de',
        ['0,42 oz', '14,1 oz', '1 lb 4 oz', '1 lb', 'weniger als 0,01 oz'],
      ),
      ('pl', ['0,42 oz', '14,1 oz', '1 lb 4 oz', '1 lb', 'mniej niż 0,01 oz']),
    ]) {
      expect([
        for (final grams in [12.0, 400.0, 566.990, 453.592, 0.1])
          plain(us(language).enteredGrams(grams)),
      ], texts);
    }
    expect(us('en').enteredGrams(1000), '2 lb 3.3 oz');
    expect(us('pl').enteredGrams(1000), '2 lb 3,3 oz');
  });

  test('nothing is changed without the setting', () {
    for (final language in languages) {
      final texts = lookupAppTexts(Locale(language));
      expect(texts.units, Units.metric);
      expect(texts.enteredGrams(566.990), startsWith('566'));
      expect(texts.spoken('1 lb 4 oz'), isNull);
      expect(texts.withOunces('100 g'), '100 g');
      expect(texts.listedAmount(195, cups(1)), texts.countedCups(1, '1'));
    }
  });

  test('US cups as they were entered, others as about so many', () {
    final texts = us('en');
    expect(texts.listedAmount(184.539, cups(0.946)), '1 cup');
    expect(texts.enteredAmount(369.078, cups(1.893)), '2 cups');
    expect(texts.enteredAmount(92.27, cups(0.473)), '½ cup');
    expect(texts.listedAmount(510, cups(2)), 'about 2.1 cups');
    expect(
      texts.listedAmount(
        13.5,
        const Entered(KitchenUnit.tablespoon, KitchenCount.one),
      ),
      'about 1 tablespoon',
    );
    // The size of a can is the same everywhere.
    expect(
      texts.listedAmount(400, const Entered(KitchenUnit.can, KitchenCount.one)),
      '1 can',
    );
    expect(texts.amountInGrams(184.539, cups(0.946)), '6.5 oz');
    expect(texts.amountInGrams(369.078, cups(1.893)), '2 cups = 13 oz');
    expect(texts.weightOfOne(KitchenUnit.cup, 195), '6.5 oz');
  });

  test('the size of a cup is named, and never a British one', () {
    for (final language in languages) {
      final texts = us(language);
      expect(texts.kitchenSize(KitchenUnit.cup), contains('237'));
      expect(
        texts.kitchenSize(KitchenUnit.tablespoon),
        contains(language == 'en' ? '14.8 ml' : '14,8 ml'),
      );
      expect(texts.kitchenSize(KitchenUnit.piece), isNull);
      expect(
        texts.unitsUs,
        matches(language == 'pl' ? RegExp('USA') : RegExp('US')),
      );
    }
  });

  test('values stay for 100 g, with the ounces beside it', () {
    final food = Nutrients({
      Nutrient.calories: Amount.known(351),
      Nutrient.protein: Amount.known(100),
    });
    String shown(String language, {bool isGym = false}) =>
        plain(us(language).valuesPer100Grams(food, isGym: isGym));
    expect(shown('en'), '351 kcal per 100 g (3.5 oz)');
    expect(shown('de'), '351 kcal pro 100 g (3,5 oz)');
    expect(shown('pl'), '351 kcal na 100 g (3,5 oz)');
    expect(
      shown('en', isGym: true),
      '100.0 g protein, 351 kcal per 100 g (3.5 oz)',
    );
    expect(
      plain(us('en').caloriesPer100Grams(food, isPer100Millilitres: null)),
      '351 kcal per 100 g (3.5 oz) or 100 ml',
    );
    // No fluid ounces.
    expect(
      plain(us('en').caloriesPer100Grams(food, isPer100Millilitres: true)),
      isNot(contains('oz')),
    );
    for (final language in languages) {
      final texts = us(language);
      for (final it in [
        texts.hundredGramsHave,
        texts.hundredGramsOfIt,
        texts.hundredOfEitherHave,
      ]) {
        expect(plain(texts.withOunces(it)), matches(r'^100 g \(3[.,]5 oz\) '));
      }
    }
  });

  test('a screen reader says the words', () {
    for (final (language, text, spoken) in [
      ('en', '1 lb 4 oz', '1 pound 4 ounces'),
      ('en', '14.1\u00a0oz', '14.1 ounces'),
      ('en', '1,234 lb', '1,234 pounds'),
      ('en', 'about 1 oz, 5 kcal', 'about 1 ounce, 5 kcal'),
      ('de', '1 lb 4,5 oz', '1 US-Pfund 4,5 Unzen'),
      ('de', '1 oz', '1 Unze'),
      ('pl', '1 lb 4 oz', '1 funt 4 uncje'),
      ('pl', '5 lb 0,5 oz', '5 funtów 0,5 uncji'),
      ('en', '5 ft 6 in', '5 feet 6 inches'),
      ('de', '5 ft 1 in', '5 Fuß 1 Zoll'),
      ('pl', '5 ft 6 in', '5 stóp 6 cali'),
      ('en', '1 tablespoon, oz', '1 tablespoon, Ounces'),
    ]) {
      expect(us(language).spoken(text), spoken);
    }
    expect(us('en').spoken('30 g in the pot'), isNull);
    expect(us('en').spoken('Ozark stew'), isNull);
  });

  test('a body in pounds, feet and inches', () {
    for (final (language, weight) in [('en', '143.3 lb'), ('de', '143,3 lb')]) {
      expect(us(language).usBodyWeight(65), weight);
      expect(us(language).usBodyWeight(kilogramsOfPounds(143)), '143 lb');
      expect(us(language).usHeight(167.64), '5 ft 6 in');
    }
  });
}
