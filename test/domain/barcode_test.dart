// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/barcode.dart';

void main() {
  String? right(String text) => switch (TypedBarcode.read(text)) {
    RightBarcode(:final barcode) => barcode,
    _ => null,
  };

  test('a right check digit, in every length on packages', () {
    expect(right('2900000000018'), '2900000000018');
    expect(right('20000004'), '20000004');
    // As it is stored, with a zero before it.
    expect(right('200000000004'), '0200000000004');
    expect(right('0200000000004'), '0200000000004');
  });

  test('every other last digit is wrong', () {
    for (var digit = 0; digit < 10; digit++) {
      if (digit == 8) continue;
      expect(
        TypedBarcode.read('290000000001$digit'),
        isA<WrongCheckDigit>(),
        reason: '$digit',
      );
    }
  });

  test('every single wrong digit is noticed', () {
    const code = '2912345678909';
    final fixed = [
      for (var i = 0; i < 10; i++)
        if (hasRightCheckDigit('${code.substring(0, 12)}$i'))
          '${code.substring(0, 12)}$i',
    ].single;
    for (var place = 0; place < fixed.length; place++) {
      for (var digit = 0; digit < 10; digit++) {
        final changed = fixed.replaceRange(place, place + 1, '$digit');
        if (changed == fixed) continue;
        expect(hasRightCheckDigit(changed), isFalse, reason: changed);
      }
    }
  });

  test('in groups, as it is printed', () {
    expect(right(' 2 900000 000018 '), '2900000000018');
    expect(right('2-900000\u00a0000018'), '2900000000018');
  });

  test('what is no barcode', () {
    expect(TypedBarcode.read(''), isA<NoBarcode>());
    expect(TypedBarcode.read(' - '), isA<NoBarcode>());
    expect(TypedBarcode.read('29000000000l8'), isA<NotOnlyDigits>());
    expect(TypedBarcode.read('2900000000018?x=1'), isA<NotOnlyDigits>());
    for (final length in [1, 7, 9, 11, 14, 30]) {
      expect(
        TypedBarcode.read('0' * length),
        isA<OtherLength>().having((it) => it.length, 'length', length),
      );
    }
  });
}
