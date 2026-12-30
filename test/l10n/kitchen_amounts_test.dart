// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';

void main() {
  List<String> all(String language, KitchenUnit unit) {
    final texts = lookupAppTexts(Locale(language));
    return [
      for (final it in [0.25, 0.5, 1, 1.5, 2, 5, 12, 22, 0.3])
        texts.counted(KitchenCount.of(it)!, unit),
    ];
  }

  test('English, with half of one as people say it', () {
    expect(all('en', KitchenUnit.piece), [
      '¼ piece', '½ piece', '1 piece', '1½ pieces', '2 pieces', //
      '5 pieces', '12 pieces', '22 pieces', '0.3 piece',
    ]);
  });

  test('German', () {
    expect(all('de', KitchenUnit.piece).toSet().map((it) => it.split(' ')[1]), {
      'Stück',
    });
    expect(all('de', KitchenUnit.slice), [
      '¼ Scheibe', '½ Scheibe', '1 Scheibe', '1½ Scheiben', '2 Scheiben', //
      '5 Scheiben', '12 Scheiben', '22 Scheiben', '0,3 Scheibe',
    ]);
    expect(all('de', KitchenUnit.tablespoon)[4], '2 Esslöffel');
  });

  test('Polish has three forms, and one more for parts', () {
    expect(all('pl', KitchenUnit.tablespoon), [
      '¼ łyżki', '½ łyżki', '1 łyżka', '1½ łyżki', '2 łyżki', //
      '5 łyżek', '12 łyżek', '22 łyżki', '0,3 łyżki',
    ]);
    expect(all('pl', KitchenUnit.clove), [
      '¼ ząbka', '½ ząbka', '1 ząbek', '1½ ząbka', '2 ząbki', //
      '5 ząbków', '12 ząbków', '22 ząbki', '0,3 ząbka',
    ]);
  });

  test('every unit has its own words in every language', () {
    for (final language in ['de', 'en', 'pl']) {
      final texts = lookupAppTexts(Locale(language));
      for (final words in [
        [
          for (final it in KitchenUnit.counted)
            texts.counted(KitchenCount.one, it),
        ],
        [for (final it in KitchenUnit.counted) texts.headOf(it)],
      ]) {
        expect(words.toSet(), hasLength(9), reason: '$language: $words');
      }
    }
  });

  test('an amount reads as it was entered', () {
    final texts = lookupAppTexts(const Locale('en'));
    final two = Entered(KitchenUnit.tablespoon, KitchenCount.of(2)!);
    expect(texts.enteredAmount(27, two), '2 tablespoons');
    expect(texts.enteredAmount(20, const Entered.some()), 'some');
    expect(texts.enteredAmount(250, null), '250 g');
    expect(texts.kitchenCount(KitchenCount.of(1500)!), '1,500');
    // Without the mark, or its field could not read it.
    expect(texts.fieldCount(KitchenCount.of(1500)!), '1500');
    expect(texts.fieldCount(KitchenCount.of(1.5)!), '1½');
  });
}
