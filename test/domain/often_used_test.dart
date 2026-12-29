// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/often_used.dart';

void main() {
  const starters = ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h'];

  test('without own foods it is the fixed list', () {
    expect(oftenUsed([], starters: starters), starters);
    expect(oftenUsed([]), starterFoods);
    expect(starterFoods.toSet(), hasLength(oftenUsedCount));
  });

  test('own foods come first: the most used, then the one used last', () {
    expect(
      oftenUsed([
        (code: 'x', times: 1, lastUsed: 30),
        (code: 'y', times: 3, lastUsed: 10),
        (code: 'z', times: 1, lastUsed: 40),
      ], starters: starters),
      ['y', 'z', 'x', 'a', 'b', 'c', 'd', 'e'],
    );
  });

  test('a starter that is also an own food stands there once', () {
    expect(
      oftenUsed([(code: 'c', times: 2, lastUsed: 1)], starters: starters),
      ['c', 'a', 'b', 'd', 'e', 'f', 'g', 'h'],
    );
  });

  test('with enough own foods the fixed list is gone', () {
    final uses = [
      for (var i = 0; i < 12; i++) (code: 'own$i', times: i, lastUsed: 0),
    ];
    expect(oftenUsed(uses, starters: starters), [
      for (var i = 11; i > 3; i--) 'own$i',
    ]);
  });

  test('foods that are gone take up no place', () {
    final uses = [
      for (var i = 0; i < 12; i++) (code: 'gone$i', times: 9, lastUsed: i),
      (code: 'own', times: 1, lastUsed: 0),
    ];
    expect(
      oftenUsed(
        uses,
        starters: starters,
        exists: (code) => !code.startsWith('gone') && code != 'a',
      ),
      ['own', 'b', 'c', 'd', 'e', 'f', 'g', 'h'],
    );
  });
}
