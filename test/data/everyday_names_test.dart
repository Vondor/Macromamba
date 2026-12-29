// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/everyday_names.dart';
import 'package:macromamba/domain/often_used.dart';

void main() {
  final text = File('assets/foods/everyday-names.tsv').readAsStringSync();
  final names = EverydayNames.parse(text);
  final foods = BasicFoods.parse(
    File('assets/foods/basic-foods.tsv').readAsStringSync(),
  );

  test('at least 250 foods have names in all three languages', () {
    // The form, the order of the codes and double names are checked by parse().
    expect(names.languages, ['de', 'en', 'pl']);
    expect(names.codes.length, greaterThanOrEqualTo(250));
    for (final code in names.codes) {
      expect(foods[code], isNotNull, reason: code);
      for (final language in names.languages) {
        expect(names.of(code, language), isNotEmpty, reason: '$code $language');
      }
    }
    for (final code in starterFoods) {
      expect(names.of(code, 'pl'), isNotEmpty, reason: code);
    }
  });

  test('two foods are never shown under the same name', () {
    for (final language in names.languages) {
      final shown = <String, String>{};
      for (final code in names.codes) {
        final name = names.of(code, language).first.toLowerCase();
        expect(shown[name], isNull, reason: '$name: $code in $language');
        shown[name] = code;
      }
    }
  });

  test('the file has nothing but names, bars and tabs', () {
    final rows = text.split('\n').where((line) => !line.startsWith('#'));
    for (final row in rows.skip(2)) {
      expect(row, isNot(matches(RegExp(r'  |\r|"|;'))));
    }
    expect(text.endsWith('\n'), isTrue);
  });

  test('a name of a food without one is an empty list', () {
    expect(names.of('no such code', 'pl'), isEmpty);
    expect(names.of(names.codes.first, 'fr'), isEmpty);
  });

  group('refused:', () {
    const head = 'macromamba-everyday-names\t1\t';
    const columns = 'code\tde\ten\n';
    for (final (what, wrong) in [
      ('another file', 'something\t1\t0\n$columns'),
      ('another version', 'macromamba-everyday-names\t2\t0\n$columns'),
      ('a wrong count', '${head}2\n${columns}A1\tEi\tegg\n'),
      ('a missing place', '${head}1\n${columns}A1\tEi\n'),
      ('an empty place', '${head}1\n${columns}A1\tEi\t\n'),
      ('an empty name', '${head}1\n${columns}A1\tEi|\tegg\n'),
      ('a blank at the edge', '${head}1\n${columns}A1\tEi\t egg\n'),
      ('a name twice', '${head}1\n${columns}A1\tEi|ei\tegg\n'),
      ('a food twice', '${head}2\n${columns}A1\tEi\tegg\nA1\tEi\tegg\n'),
      ('a wrong order', '${head}2\n${columns}A2\tEi\tegg\nA1\tÖl\toil\n'),
    ]) {
      test(what, () {
        expect(() => EverydayNames.parse(wrong), throwsFormatException);
      });
    }
  });
}
