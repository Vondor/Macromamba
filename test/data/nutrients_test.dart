// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/nutrients.dart';

void main() {
  test('every kind of value comes back as it was', () {
    const values = {
      'NACL': NutrientValue.exact(0),
      'SUGAR': NutrientValue.exact(0.7),
      'PROT625': NutrientValue.exact(13.175),
      'FE': NutrientValue.unknown,
      'VITD': NutrientValue.traces,
      'CHO': NutrientValue.atLeast(0),
      // A nutrient that no version of the app knows yet.
      'NEW:1': NutrientValue.exact(1e-9),
    };
    expect(decodeNutrients(encodeNutrients(values)), values);
  });

  test('0, unknown, traces and "at least 0" are four different values', () {
    expect({
      const NutrientValue.exact(0),
      NutrientValue.unknown,
      NutrientValue.traces,
      const NutrientValue.atLeast(0),
    }, hasLength(4));
    expect(NutrientValue.unknown.amount, isNull);
    expect(NutrientValue.traces.amount, isNull);
  });

  test('the text is the one docs/DATA_FORMAT.md describes', () {
    expect(
      encodeNutrients({
        'NACL': const NutrientValue.exact(0),
        'FE': NutrientValue.unknown,
        'VITD': NutrientValue.traces,
        'CHO': const NutrientValue.atLeast(3.2),
      }),
      '{"NACL":0.0,"FE":null,"VITD":"traces","CHO":{"at_least":3.2}}',
    );
  });

  test('what is no amount is refused, not turned into 0 or unknown', () {
    for (final amount in [double.nan, double.infinity, -1.0]) {
      expect(
        () => encodeNutrients({'FE': NutrientValue.exact(amount)}),
        throwsArgumentError,
      );
    }
    for (final text in [
      '[]',
      '{"FE":-1}',
      '{"FE":1e999}',
      '{"FE":"some"}',
      '{"FE":{"at_most":1}}',
      '{"FE":',
    ]) {
      expect(() => decodeNutrients(text), throwsFormatException, reason: text);
    }
  });
}
