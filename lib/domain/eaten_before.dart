// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

/// How often something was eaten, on which days ago each time (0 is today), and
/// where it stands in time: [last] is higher for what was eaten later.
typedef EatenUse<T> = ({T what, List<int> daysAgo, int last});

/// After so many days something eaten counts half. Our own choice: what
/// somebody has every morning stands above what they had once yesterday, and
/// what they no longer eat sinks within a few weeks.
const daysUntilHalf = 14;

/// What somebody most likely eats again in front: what was eaten recently and
/// often. Among equals the one eaten last.
List<T> likeliestAgain<T>(Iterable<EatenUse<T>> uses) {
  final all = [
    for (final it in uses)
      (
        what: it.what,
        last: it.last,
        // A day in the future, after the clock was put back, is like today.
        weight: it.daysAgo.fold(
          0.0,
          (sum, days) => sum + math.pow(0.5, math.max(days, 0) / daysUntilHalf),
        ),
      ),
  ];
  all.sort((a, b) {
    final byWeight = b.weight.compareTo(a.weight);
    return byWeight != 0 ? byWeight : b.last.compareTo(a.last);
  });
  return [for (final it in all) it.what];
}
