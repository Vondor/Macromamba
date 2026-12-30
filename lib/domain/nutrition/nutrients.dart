// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'amount.dart';
import 'nutrient.dart';

/// The amounts of any number of nutrients, for example of one food per 100 g,
/// of a pot or of a day. A nutrient that is not in it is unknown, never 0.
final class Nutrients {
  Nutrients(Map<Nutrient, Amount> amounts) : _amounts = Map.of(amounts);

  /// Adds up [parts], such as the ingredients of a pot or the meals of a day.
  factory Nutrients.sum(Iterable<Nutrients> parts) {
    final list = parts.toList();
    final all = {for (final part in list) ...part.nutrients};
    return Nutrients({
      for (final nutrient in all)
        nutrient: Amount.sum(list.map((part) => part[nutrient])),
    });
  }

  final Map<Nutrient, Amount> _amounts;

  /// The nutrients that have an entry, which may also be unknown.
  Iterable<Nutrient> get nutrients => _amounts.keys;

  Amount operator [](Nutrient nutrient) =>
      _amounts[nutrient] ?? const Amount.unknown();

  /// Whether both say the same about every nutrient. One that is missing is
  /// unknown.
  bool isSameAs(Nutrients other) =>
      {...nutrients, ...other.nutrients}.every((it) => this[it] == other[it]);

  /// All amounts times [numerator] / [denominator]; for example half a portion
  /// is `portion.scaled(0.5)`. See [Amount.scaled].
  Nutrients scaled(num numerator, [num denominator = 1]) => Nutrients({
    for (final MapEntry(:key, :value) in _amounts.entries)
      key: value.scaled(numerator, denominator),
  });
}
