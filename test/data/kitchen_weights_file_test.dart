// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

const _head = 'macromamba-kitchen-weights\t1\t1\tExample source';
const _columns = 'code\tunit\tgrams\torigin';

void main() {
  test('the app reads all of its list, with the origin of each weight', () {
    final text = File('assets/foods/kitchen-weights.tsv').readAsStringSync();
    final rows = [
      for (final line in text.split('\n'))
        if (line.isNotEmpty && !line.startsWith('#')) line.split('\t'),
    ];
    final weights = KitchenWeights.parse(text);
    expect(weights.codes, hasLength(int.parse(rows[0][2])));
    for (final [code, unit, grams, origin, ...] in rows.skip(2)) {
      final it = weights.of(code)[KitchenUnit.named(unit)]!;
      expect(
        (it.grams, it.isFromSource),
        (double.parse(grams), origin.startsWith('fdc:')),
        reason: '$code $unit',
      );
    }
    // The app names the source with the words of the file.
    expect(kitchenWeightsCredit, rows[0][3]);
    expect(weights.of('no such food'), isEmpty);
  });

  test('a damaged list is refused', () {
    KitchenWeights read(List<String> lines) =>
        KitchenWeights.parse(lines.join('\n'));
    const good = 'X000001\tpiece\t80\town';
    expect(read([_head, _columns, good]).codes, ['X000001']);
    const noted = '$good\t-\t-\t-\t-\t';
    final read1 = read([
      _head,
      _columns,
      '${noted}first; shows: whole, noPeel; confirmed: it is large',
    ]);
    expect(read1.firstOf('X000001'), KitchenUnit.piece);
    expect(read1.of('X000001')[KitchenUnit.piece]!.size, [
      SizeNote.whole,
      SizeNote.noPeel,
    ]);
    expect(read([_head, _columns, '$noted-']).firstOf('X000001'), isNull);
    for (final lines in [
      <String>[],
      [_head],
      [_head, _columns],
      ['macromamba-kitchen-weights\t2\t1\tExample source', _columns, good],
      [_head, _columns, good, good],
      [_head, _columns, good, 'X000002\tpiece\t80\town'],
      for (final row in [
        'X000001\tbarrel\t80\town',
        'X000001\tsome\t80\town',
        'X000001\thandful\t80\town',
        'X000001\tpiece\t0\town',
        'X000001\tpiece\t-1\town',
        'X000001\tpiece\tNaN\town',
        'X000001\tpiece\t\town',
        'X000001\tpiece\t80\tsomebody',
        'X000001\tpiece\t80',
        '${noted}shows: enormous',
        '${noted}something',
        '${noted}first; first',
      ])
        [_head, _columns, row],
    ]) {
      expect(() => read(lines), throwsFormatException, reason: '$lines');
    }
  });
}
