// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';

/// A hundred words per language that people type when they cook, written by a
/// tester who did not know the search. Each line of the lists: what is typed,
/// "normal" or "typo", the codes that are right, a note. If a word is missed,
/// change the app and never the lists.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final language in ['de', 'en', 'pl']) {
    test('at least 95 of 100 words find their food, $language', () async {
      final foods = await openFoodCatalogue(language);
      final lines = File('test/words/$language.tsv').readAsLinesSync();
      expect(lines, hasLength(100));
      final missed = <String>[];
      for (final line in lines) {
        final [word, kind, codes, ...] = line.split('\t');
        expect(kind, anyOf('normal', 'typo'));
        final right = codes.split(',').toSet();
        for (final code in right) {
          expect(foods.foods[code], isNotNull, reason: '$word: $code');
        }
        final found = [
          for (final food in foods.find(word, limit: 3).foods) food.code,
        ];
        if (!found.any(right.contains)) missed.add('$word found $found');
      }
      expect(missed.length, lessThanOrEqualTo(5), reason: missed.join('\n'));
    });
  }
}
