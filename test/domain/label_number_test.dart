// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/label_number.dart';
import 'package:macromamba/domain/typed_number.dart';

String _read(String text, {bool isEnergy = false}) =>
    switch (LabelNumber.read(text, isEnergy: isEnergy)) {
      LessThanNumber(:final limit) => '<$limit',
      KilojoulesTyped(:final calories) => 'kJ ${calories.round()}',
      UsualNumber(:final typed, :final saysCalories) =>
        '${switch (typed) {
          NothingTyped() => 'nothing',
          NumberTyped(:final value) => '$value',
          AmbiguousNumber() => 'ambiguous',
          NumberTooLong() => 'too long',
          NotANumber() => 'no number',
        }}${saysCalories ? ' kcal' : ''}',
    };

void main() {
  test('grams, also less than some', () {
    for (final (text, read) in [
      ('', 'nothing'),
      (' 3,5 g ', '3.5'),
      ('0', '0.0'),
      ('<0.5', '<0.5'),
      ('< 0,5 g', '<0.5'),
      ('<', 'no number'),
      ('<x', 'no number'),
      ('<0', 'no number'),
      ('<<1', 'no number'),
      ('1.234', 'ambiguous'),
      ('100 kJ', 'no number'),
    ]) {
      expect(_read(text), read, reason: text);
    }
  });

  test('energy: the number in kcal counts, kJ alone is said to be so', () {
    for (final (text, read) in [
      ('341', '341.0'),
      ('341 kcal', '341.0 kcal'),
      ('1427 kJ', 'kJ 341'),
      ('1427kj', 'kJ 341'),
      ('1 427 kJ', 'kJ 341'),
      ('1427 kJ / 341 kcal', '341.0 kcal'),
      ('1.427 kJ/341 kcal', '341.0 kcal'),
      ('1427 kJ (341 kcal)', '341.0 kcal'),
      ('1427 kJ 341 kcal', '341.0 kcal'),
      ('341 kcal / 1427 kJ', '341.0 kcal'),
      ('341 kcal (1427 kJ)', '341.0 kcal'),
      ('1 427 kJ / 0,5 kcal', '0.5 kcal'),
      ('<1 kcal', '<1.0'),
      // Neither number says what it is.
      ('1427 / 341', 'no number'),
      ('kJ', 'no number'),
      ('kJ / kcal', 'no number kcal'),
      ('1.427 kJ', 'ambiguous'),
    ]) {
      expect(_read(text, isEnergy: true), read, reason: text);
    }
  });
}
