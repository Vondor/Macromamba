// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/typed_number.dart';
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
          for (final it in KitchenUnit.values)
            texts.counted(KitchenCount.one, it),
        ],
        [for (final it in KitchenUnit.values) texts.headOf(it)],
      ]) {
        expect(words.toSet(), hasLength(8), reason: '$language: $words');
      }
    }
  });

  test('an amount reads as it was entered', () {
    final texts = lookupAppTexts(const Locale('en'));
    final two = Entered(KitchenUnit.tablespoon, KitchenCount.of(2)!);
    expect(texts.enteredAmount(27, two), '2 tablespoons');
    expect(texts.enteredAmount(250, null), '250 g');
    expect(texts.kitchenCount(KitchenCount.of(1500)!), '1,500');
    // Without the mark, or its field could not read it.
    expect(texts.fieldCount(KitchenCount.of(1500)!), '1500');
    expect(texts.fieldCount(KitchenCount.of(1.5)!), '1½');
  });

  test(
    'an amount of a scaled recipe is said simply, with "about" only if it is '
    'not exactly that',
    () {
      final texts = lookupAppTexts(const Locale('en'));
      String plain(String text) => text.replaceAll('\u00a0', ' ');
      for (final (grams, shown) in [
        (133.333, 'about 133 g'),
        (2520.0, '2,520 g'),
        (3.333, 'about 3.3 g'),
        (3.5, '3.5 g'),
        (9.96, 'about 10 g'),
        (0.667, 'about 0.7 g'),
        // Never none of it.
        (0.02, 'less than 0.1 g'),
      ]) {
        expect(plain(texts.simpleAmount(grams, null)), shown);
      }
      for (final (count, shown) in [
        (1.333, 'about 1 1/3 pieces'),
        (0.667, 'about 2/3 piece'),
        (10.5, '10½ pieces'),
        (2.1, '2.1 pieces'),
        (1.98, 'about 2 pieces'),
        (1.143, 'about 1.1 pieces'),
        (0.143, 'about 0.14 piece'),
        (0.002, '0.002 piece'),
      ]) {
        expect(
          plain(
            texts.simpleAmount(
              1,
              Entered(KitchenUnit.piece, KitchenCount.of(count)!),
            ),
          ),
          shown,
        );
      }
      // In other lists only what reads like thousands.
      expect(plain(texts.listedAmount(133.333, null)), 'about 133 g');
      expect(texts.listedAmount(12.35, null), '12.35 g');
      expect(texts.listedAmount(0.125, null), '0.125 g');
    },
  );

  test(
    'a field reads what it wrote as the same number, without a question',
    () {
      for (final language in ['de', 'en', 'pl']) {
        final texts = lookupAppTexts(Locale(language));
        for (final count in [0.333, 1.333, 2.667, 1.143, 12.857, 1500, 10.5]) {
          final it = KitchenCount.of(count)!;
          final text = texts.fieldCount(it);
          expect(
            KitchenCount.read(text, written: text),
            isA<NumberTyped>().having(
              (it) => KitchenCount.of(it.value),
              'count',
              it,
            ),
            reason: '$language $count',
          );
        }
        final text = texts.fieldNumber(133.333);
        expect(
          TypedNumber.read(text, written: text),
          isA<NumberTyped>().having((it) => it.value, 'grams', 133.333),
        );
      }
    },
  );
}
