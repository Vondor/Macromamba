// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _constant = RegExp(r'static const (\w+) = (-?[0-9.]+);');
final _row = RegExp(
  r'^\| `(\w+)` \| (-?[0-9.]+) \| [^|]+ \| ([^|]+) \|$',
  multiLine: true,
);

void main() {
  test('every number stands in RESEARCH.md with a source or as our choice', () {
    final source = File('lib/domain/targets/target_numbers.dart')
        .readAsStringSync();
    final inCode = {
      for (final it in _constant.allMatches(source))
        it[1]!: double.parse(it[2]!),
    };
    expect(
      inCode,
      hasLength('static const '.allMatches(source).length),
      reason: 'a constant is written in a form this test does not read',
    );
    final rows = _row
        .allMatches(File('docs/RESEARCH.md').readAsStringSync())
        .toList();
    final inDocs = {for (final it in rows) it[1]!: double.parse(it[2]!)};
    expect(
      rows,
      hasLength(inDocs.length),
      reason: 'a number stands there twice',
    );
    expect(inDocs, inCode);
    for (final row in rows) {
      expect(row[3], anyOf(contains('['), contains('own choice')));
    }
  });

  test('the rules hold no number of their own', () {
    final folder = Directory('lib/domain/targets');
    final others = folder.listSync().whereType<File>().where(
      (it) => !it.path.endsWith('target_numbers.dart'),
    );
    expect(others, isNotEmpty);
    for (final file in others) {
      final code = file
          .readAsLinesSync()
          .where((it) => !it.trimLeft().startsWith('//'))
          .join('\n');
      final numbers = {
        for (final it in RegExp(r'(?<![\w.])\d[\d.]*(e-\d+)?').allMatches(code))
          it[0]!,
      };
      // Halves, tenths, metres from centimetres, the noise of binary numbers.
      expect(
        numbers.difference({'0', '1', '2', '10', '10000', '1e-9'}),
        isEmpty,
        reason: file.path,
      );
    }
  });

  test('nothing in the store can hold a pregnancy', () {
    final schema = File('test/data/schema_v2.sql').readAsStringSync();
    expect(schema, contains('CREATE TABLE body_data'));
    expect(schema, isNot(anyOf(contains('pregnan'), contains('breastf'))));
  });
}
