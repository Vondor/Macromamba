// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'amount.dart';

/// How the calories of a meal split between carbohydrates, fat, protein and
/// the rest, such as alcohol, fibre and the acids of fruit.
sealed class EnergyShares {
  const EnergyShares();

  /// Counted with 4 kcal per gram of carbohydrates and protein, 9 of fat, 7 of
  /// alcohol and 2 of fibre (docs/FOOD_DATA.md, "Do the calories add up?").
  ///
  /// The rest is what [calories] have more than the three, and at least what
  /// alcohol and fibre make: the stated calories are lower than their parts in
  /// some foods, for example in mushrooms, whose sugar alcohols have less than
  /// 4 kcal per gram. An unknown amount of [alcohol] or [fibre] is no gap,
  /// because the calories have it already.
  ///
  /// A rest below [leastRest] or [leastRestCalories] is left out. The shares
  /// are then those of the calories from the three.
  factory EnergyShares.of({
    required Amount calories,
    required Amount carbs,
    required Amount fat,
    required Amount protein,
    Amount alcohol = const Amount.unknown(),
    Amount fibre = const Amount.unknown(),
  }) {
    final all = _exact(calories);
    final c = _exact(carbs), f = _exact(fat), p = _exact(protein);
    if (all == null || c == null || f == null || p == null) {
      return const SharesUnknown();
    }
    final three = c * 4 + f * 9 + p * 4;
    final fromAlcohol = _atLeast(alcohol) * 7;
    var rest = math.max(all - three, fromAlcohol + _atLeast(fibre) * 2);
    if (rest < leastRestCalories || rest < (three + rest) * leastRest) rest = 0;
    final total = three + rest;
    if (total == 0) {
      return [carbs, fat, protein].any((amount) => amount is TracesAmount)
          ? const OnlyTracesToShare()
          : const NothingToShare();
    }
    // Amounts near the largest number there is.
    if (!total.isFinite) return const SharesUnknown();
    return KnownShares._(
      c * 4 / total,
      f * 9 / total,
      p * 4 / total,
      rest / total,
      isRestAlcohol: rest > 0 && fromAlcohol >= rest * _nearlyAll,
      traces: (
        carbs: carbs is TracesAmount,
        fat: fat is TracesAmount,
        protein: protein is TracesAmount,
      ),
    );
  }

  /// A rest smaller than this share gets no part of its own. Nearly every meal
  /// has some fibre: 5 % would give a small part to every fourth dish of the
  /// food file, 10 % to every 13th, those with much cabbage, lentils or wine.
  static const leastRest = 0.1;

  /// In kcal. The food file has whole calories per 100 g, so in a cup of tea
  /// all of the rest can come from rounding.
  static const leastRestCalories = 5.0;

  /// From here on the rest is called after the alcohol in it.
  static const _nearlyAll = 0.8;

  /// A share is only right if the whole is known, so "at least" is not enough.
  static double? _exact(Amount amount) => switch (amount) {
    KnownAmount(:final value) => value,
    TracesAmount() => 0,
    AtLeastAmount() || UnknownAmount() => null,
  };

  /// What is there for certain.
  static double _atLeast(Amount amount) => switch (amount) {
    KnownAmount(:final value) || AtLeastAmount(:final value) => value,
    TracesAmount() || UnknownAmount() => 0,
  };
}

/// Each from 0 to 1; together 1.
final class KnownShares extends EnergyShares {
  const KnownShares._(
    this.carbs,
    this.fat,
    this.protein,
    this.rest, {
    required this.isRestAlcohol,
    required this.traces,
  });

  final double carbs;
  final double fat;
  final double protein;

  /// Neither of the three; 0 if it is too little to count.
  final double rest;

  /// Nearly all of [rest] is alcohol.
  final bool isRestAlcohol;

  /// Of which there are only traces: its share is 0, but it is in there.
  final ({bool carbs, bool fat, bool protein}) traces;
}

/// There is no carbohydrate, fat or protein in it and no rest that counts, for
/// example in water.
final class NothingToShare extends EnergyShares {
  const NothingToShare();
}

/// There are traces of at least one of the three, no more of any and no rest
/// that counts.
final class OnlyTracesToShare extends EnergyShares {
  const OnlyTracesToShare();
}

/// The calories or at least one of the three are not fully known.
final class SharesUnknown extends EnergyShares {
  const SharesUnknown();
}
