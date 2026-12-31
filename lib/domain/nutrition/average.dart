// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'amount.dart';

/// So much on average over so many [days].
typedef DailyAverage = ({Amount amount, int days});

/// The average of what was eaten on [days] that are over and on which something
/// was logged. Null if there are none.
///
/// Only days on which all of it is known count: another one would pull the
/// average down as if less had been eaten. If there is no such day, it is "at
/// least" what is known, over all of them.
DailyAverage? averageOf(Iterable<Amount> days) {
  final all = days.toList();
  if (all.isEmpty) return null;
  final known = [
    for (final it in all)
      if (it is KnownAmount || it is TracesAmount) it,
  ];
  final counted = known.isEmpty ? all : known;
  return (
    amount: Amount.sum(counted).scaled(1, counted.length),
    days: counted.length,
  );
}
