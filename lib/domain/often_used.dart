// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// How often a food was used, and when last.
typedef FoodUse = ({String code, int times, int lastUsed});

/// How many foods stand under "Often used".
const oftenUsedCount = 8;

/// What nearly everybody cooks with, for as long as the app does not know
/// better: onion, butter, rice, minced beef, egg, potato, pasta, oil. Our own
/// choice.
const starterFoods = [
  'G480100',
  'Q611000',
  'C352000',
  'U010100',
  'E111100',
  'K110100',
  'E401000',
  'Q180000',
];

/// The foods to offer before anything is typed: the user's own ones, the most
/// used first and among equals the one used last; behind them as many of the
/// [starters] as there is room for. [exists] says whether there still is such
/// a food; one that is gone takes up no place.
List<String> oftenUsed(
  Iterable<FoodUse> uses, {
  bool Function(String code)? exists,
  List<String> starters = starterFoods,
}) {
  final own = [...uses]
    ..sort((a, b) {
      final byTimes = b.times.compareTo(a.times);
      if (byTimes != 0) return byTimes;
      final byTime = b.lastUsed.compareTo(a.lastUsed);
      return byTime != 0 ? byTime : a.code.compareTo(b.code);
    });
  return {
    for (final use in own) use.code,
    ...starters,
  }.where(exists ?? (_) => true).take(oftenUsedCount).toList();
}
