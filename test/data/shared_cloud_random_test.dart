// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';

import 'shared_store_histories.dart';

/// Devices that read each other through the folder, and packages that are
/// corrected again and again.
void main() {
  test('two or three phones that meet in the cloud', () async {
    for (var seed = 4000; seed < 4000 + 30 * times; seed++) {
      await runHistory(
        seed,
        phones: 2 + seed % 2,
        steps: 40,
        about: switch (seed % 3) {
          0 => null,
          1 => const [18, 18, 19, 20, 21, 21, 22, 22, 23, 23, 24],
          _ => const [
            2, 3, 3, 4, 4, 5, 6, 6, 7, 9, 10, 12, 13, 14, 15, 15, 16, 25, //
          ],
        },
        isThroughCloud: true,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));

  test('two or three phones that correct a package again and again', () async {
    for (var seed = 5000; seed < 5000 + 25 * times; seed++) {
      await runHistory(
        seed,
        phones: 2 + seed % 2,
        steps: 30,
        about: const [0, 2, 3, 4, 4, 13, 13, 15, 15, 15, 25, 25],
        isThroughCloud: seed % 5 == 0,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * times)));
}
