// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'amount.dart';

/// How the calories of a meal split between carbohydrates, fat and protein.
sealed class EnergyShares {
  const EnergyShares();

  /// Counted with 4 kcal per gram of carbohydrates and protein and 9 kcal per
  /// gram of fat. The rest (fibre, alcohol) is left out, so these are shares
  /// of the calories from the three, not of all calories.
  factory EnergyShares.of({
    required Amount carbs,
    required Amount fat,
    required Amount protein,
  }) {
    final c = _exact(carbs), f = _exact(fat), p = _exact(protein);
    if (c == null || f == null || p == null) return const SharesUnknown();
    final total = c * 4 + f * 9 + p * 4;
    if (total == 0) {
      return [carbs, fat, protein].any((amount) => amount is TracesAmount)
          ? const OnlyTracesToShare()
          : const NothingToShare();
    }
    // Amounts near the largest number there is.
    if (!total.isFinite) return const SharesUnknown();
    return KnownShares._(c * 4 / total, f * 9 / total, p * 4 / total, (
      carbs: carbs is TracesAmount,
      fat: fat is TracesAmount,
      protein: protein is TracesAmount,
    ));
  }

  /// A share is only right if the whole is known, so "at least" is not enough.
  static double? _exact(Amount amount) => switch (amount) {
    KnownAmount(:final value) => value,
    TracesAmount() => 0,
    AtLeastAmount() || UnknownAmount() => null,
  };
}

/// Each from 0 to 1; together 1.
final class KnownShares extends EnergyShares {
  const KnownShares._(this.carbs, this.fat, this.protein, this.traces);

  final double carbs;
  final double fat;
  final double protein;

  /// Of which there are only traces: its share is 0, but it is in there.
  final ({bool carbs, bool fat, bool protein}) traces;
}

/// There is no carbohydrate, fat or protein in it, for example in water.
final class NothingToShare extends EnergyShares {
  const NothingToShare();
}

/// There are traces of at least one of the three, and no more of any.
final class OnlyTracesToShare extends EnergyShares {
  const OnlyTracesToShare();
}

/// At least one of the three is not fully known.
final class SharesUnknown extends EnergyShares {
  const SharesUnknown();
}
