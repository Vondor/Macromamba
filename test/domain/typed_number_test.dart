// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/typed_number.dart';

void main() {
  void reads(String text, double value) => test('"$text" is $value', () {
    final typed = TypedNumber.read(text);
    expect(typed, isA<NumberTyped>());
    expect((typed as NumberTyped).value, value);
  });

  reads('250', 250);
  reads('0,7', 0.7);
  reads('0.7', 0.7);
  reads(' 1,5 ', 1.5);
  reads('1.50', 1.5);
  reads(',5', 0.5);
  reads('5,', 5);
  reads('0', 0);
  reads('007', 7);
  reads('50000', 50000);
  // Cannot be thousands: a leading 0, more digits, or another count.
  reads('0.125', 0.125);
  reads('0,500', 0.5);
  reads('00.500', 0.5);
  reads('1234.567', 1234.567);
  reads('1.2345', 1.2345);

  for (final (text, thousands, decimal) in [
    ('1.000', 1000.0, 1.0),
    ('1,000', 1000.0, 1.0),
    ('1.500', 1500.0, 1.5),
    ('12,345', 12345.0, 12.345),
    ('250.000', 250000.0, 250.0),
    ('01.000', 1000.0, 1.0),
    ('0012,345', 12345.0, 12.345),
  ]) {
    test('"$text" is asked about, never taken', () {
      final typed = TypedNumber.read(text);
      expect(typed, isA<AmbiguousNumber>());
      typed as AmbiguousNumber;
      expect(typed.ifThousands, thousands);
      expect(typed.ifDecimal, decimal);
    });
  }

  for (final text in [
    '-1', '+1', ',', '.', 'a', '1a', '1/2', '1e3', '1.000,5', '1.000.000', //
    '1 000', '1\u00a0000', '1..5', 'NaN', 'Infinity', '٣', '1000000000000000a',
  ]) {
    test('"$text" is no number', () {
      expect(TypedNumber.read(text), isA<NotANumber>());
    });
  }

  for (final text in ['1${'0' * 15}', '${'9' * 15}9,5', '9' * 400]) {
    test('${text.length} characters are too long', () {
      expect(TypedNumber.read(text), isA<NumberTooLong>());
    });
  }
  test('the longest number that is taken', () {
    expect(TypedNumber.read('9' * 15), isA<NumberTyped>());
  });

  test('the unit may stand behind the number, if the field has one', () {
    for (final text in ['250 g', '250g', ' 250\u00a0g ']) {
      expect(
        TypedNumber.read(text, unit: 'g'),
        isA<NumberTyped>().having((it) => it.value, 'value', 250),
      );
      expect(TypedNumber.read(text), isA<NotANumber>());
    }
    expect(TypedNumber.read('1.500 g', unit: 'g'), isA<AmbiguousNumber>());
    for (final text in [
      'g',
      ' g ',
      'g 5',
      '5 g g',
      '5 kg',
      '5 g 3',
      '1 000 g',
    ]) {
      expect(TypedNumber.read(text, unit: 'g'), isA<NotANumber>());
    }
  });

  test('empty is empty, not 0', () {
    expect(TypedNumber.read(''), isA<NothingTyped>());
    expect(TypedNumber.read('  '), isA<NothingTyped>());
  });

  test('what the app writes into a field is read as the same number', () {
    for (final value in [
      0.0, 0.7, 1.0, 1.234, 12.345, 999.125, 1000.0, 1234.567, 50000.0, //
      0.001, 1e-7, 1 / 3, 200 / 3, 123456789012345.0,
    ]) {
      for (final mark in [',', '.']) {
        final text = typedForm(value, decimalMark: mark);
        final typed = TypedNumber.read(text);
        expect(typed, isA<NumberTyped>(), reason: text);
        expect((typed as NumberTyped).value, value, reason: text);
      }
    }
    expect(typedForm(250, decimalMark: ','), '250');
    expect(typedForm(0.7, decimalMark: ','), '0,7');
    expect(typedForm(1.234, decimalMark: '.'), '1.2340');
  });
}
