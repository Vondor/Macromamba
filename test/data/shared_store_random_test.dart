// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'shared_store_histories.dart';

/// Devices that read each other directly.
void main() {
  test('one phone: the store says what the rules say', () async {
    for (var seed = 0; seed < 30 * times; seed++) {
      await runHistory(seed, phones: 1, steps: 50);
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));

  test('two or three phones that read each other', () async {
    for (var seed = 1000; seed < 1000 + 50 * times; seed++) {
      await runHistory(seed, phones: 2 + seed % 2, steps: 50);
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));

  test('two or three phones with one pot', () async {
    for (var seed = 2000; seed < 2000 + 50 * times; seed++) {
      await runHistory(
        seed,
        phones: 2 + seed % 2,
        steps: 25,
        about: [18, 18, 19, 20, 21, 21, 22, 22, 23, 23],
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));

  test('two or three phones with one recipe', () async {
    for (var seed = 3000; seed < 3000 + 50 * times; seed++) {
      await runHistory(
        seed,
        phones: 2 + seed % 2,
        steps: 25,
        about: [2, 3, 3, 4, 4, 5, 6, 6, 7, 9, 10, 12, 13, 14, 15, 16],
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));
}
