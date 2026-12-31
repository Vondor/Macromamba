// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/eaten_before.dart';

void main() {
  test('often and lately comes first', () {
    expect(
      likeliestAgain([
        (what: 'once today', daysAgo: [0], last: 9),
        (what: 'each morning', daysAgo: [3, 2, 1], last: 8),
        (what: 'often, long ago', daysAgo: [100, 99, 98, 97, 96], last: 3),
      ]),
      ['each morning', 'once today', 'often, long ago'],
    );
  });

  test('two weeks count half', () {
    expect(
      likeliestAgain([
        (what: 'twice two weeks ago', daysAgo: [14, 14], last: 1),
        (what: 'yesterday', daysAgo: [1], last: 2),
        (what: 'today', daysAgo: [0], last: 0),
      ]),
      ['twice two weeks ago', 'today', 'yesterday'],
    );
  });

  test('among equals the one eaten last; the future is like today', () {
    expect(
      likeliestAgain([
        (what: 'first', daysAgo: [0], last: 1),
        (what: 'last', daysAgo: [-5], last: 2),
      ]),
      ['last', 'first'],
    );
    expect(likeliestAgain<String>([]), isEmpty);
  });
}
