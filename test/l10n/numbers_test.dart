// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/nutrition/rounding.dart';
import 'package:macromamba/domain/typed_number.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';

void main() {
  final de = lookupAppTexts(const Locale('de'));
  final en = lookupAppTexts(const Locale('en'));
  final pl = lookupAppTexts(const Locale('pl'));

  test('0.7 g in the three languages', () {
    const amount = ShownNumber(0.7, decimals: 1);
    expect(de.shownAmount(amount, NutrientUnit.gram), '0,7 g');
    expect(pl.shownAmount(amount, NutrientUnit.gram), '0,7 g');
    expect(en.shownAmount(amount, NutrientUnit.gram), '0.7 g');
    expect(de.fieldNumber(0.7), '0,7');
    expect(pl.fieldNumber(0.7), '0,7');
    expect(en.fieldNumber(0.7), '0.7');
  });

  test('thousands are marked when shown, never in a field', () {
    expect(de.number(2511.55), '2.512');
    expect(en.number(2511.55), '2,512');
    expect(pl.number(2511.55), '2\u00a0512');
    expect(de.fieldNumber(2500), '2500');
  });

  test('an amount as it was typed, with all its decimals', () {
    for (final (language, small, large) in [
      ('en', '0.125 g', '1,160.5 g'),
      ('de', '0,125 g', '1.160,5 g'),
    ]) {
      final texts = lookupAppTexts(Locale(language));
      expect(texts.enteredGrams(0.125), small);
      expect(texts.enteredGrams(1160.5), large);
      expect(texts.enteredGrams(20), '20 g');
    }
  });

  test('missing calories, alone and behind a weight', () {
    final none = Nutrients(const {});
    for (final (texts, alone, inside) in [
      (de, 'Kalorien unbekannt', 'Kalorien unbekannt'),
      (en, 'Calories unknown', 'calories unknown'),
      (pl, 'Kalorie: brak danych', 'kalorie: brak danych'),
    ]) {
      expect(texts.caloriesPer100Grams(none), alone);
      expect(texts.caloriesPer100Grams(none, isInside: true), inside);
    }
  });

  test('a weight as the app writes it can be typed in again', () {
    for (final grams in [250.0, 1900.0, 1234567.0]) {
      final typed = TypedNumber.read(pl.enteredGrams(grams), unit: 'g');
      expect((typed as NumberTyped).value, grams);
    }
  });

  test('Polish plurals', () {
    expect(pl.portions(1), '1 porcja');
    expect(pl.portions(2), '2 porcje');
    expect(pl.portions(5), '5 porcji');
    expect(pl.portions(12), '12 porcji');
    expect(pl.portions(22), '22 porcje');
    expect(pl.portions(1.5), '1,5 porcji');
    // Portions are stored as decimals.
    expect(pl.portions(1.0), '1 porcja');
    expect(pl.portions(2.0), '2 porcje');
    expect(pl.portions(5.0), '5 porcji');
  });

  test('German and English plurals', () {
    expect([1, 2, 1.5].map(de.portions), [
      '1 Portion',
      '2 Portionen',
      '1,5 Portionen',
    ]);
    expect([1, 2, 1.5].map(en.portions), [
      '1 portion',
      '2 portions',
      '1.5 portions',
    ]);
  });

  test('a missing value is a word and never 0', () {
    expect(en.shownAmount(const ShownUnknown(), NutrientUnit.gram), 'unknown');
    expect(en.shownAmount(const ShownTraces(), NutrientUnit.gram), 'traces');
    expect(
      de.shownAmount(
        const ShownNumber(5, decimals: 0, atLeast: true),
        NutrientUnit.milligram,
      ),
      'mindestens 5\u00a0mg',
    );
  });

  test('no line breaks between a number and its unit behind other words', () {
    for (final language in ['de', 'en', 'pl']) {
      final texts = lookupAppTexts(Locale(language));
      for (final amount in const [
        ShownNumber(0, decimals: 0, roundedToZero: true),
        ShownNumber(5, decimals: 0, atLeast: true),
      ]) {
        for (final unit in NutrientUnit.values) {
          final sign = switch (unit) {
            NutrientUnit.kilocalorie => 'kcal',
            NutrientUnit.gram => 'g',
            NutrientUnit.milligram => 'mg',
            NutrientUnit.microgram => 'µg',
          };
          expect(
            texts.shownAmount(amount, unit),
            matches('^\\D+ [15]\u00a0$sign\$'),
          );
        }
      }
    }
  });

  test('a rounded 0 is told apart from a true 0', () {
    String shown(double value, ShownFor what, [Nutrient of = Nutrient.fat]) =>
        en.shownAmount(roundForDisplay(Amount.known(value), of, what), of.unit);
    expect(shown(0, ShownFor.serving), '0 g');
    expect(shown(0.3, ShownFor.serving), 'less than 1\u00a0g');
    expect(shown(0.03, ShownFor.per100Grams), 'less than 0.1\u00a0g');
    expect(
      shown(0.003, ShownFor.serving, Nutrient.iron),
      'less than 0.01\u00a0mg',
    );
  });
}
