// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'energy_need.dart';
import 'target_numbers.dart';

/// What a rule of thumb says about somebody who from now on eats what a person
/// of the wanted weight uses: the weight falls more and more slowly. There is
/// no day on which it is reached, only a half and a nearly.
///
/// The rule is for the average adult who is overweight and does not change how
/// much they move, so it says nothing about building muscle, gaining weight or
/// people who train.
final class WeightOutlook {
  const WeightOutlook._({required this.wantedKg, required this.likelyKg});

  /// Nothing where the rule does not hold. [today] and [wanted] are the needs
  /// at both weights.
  static WeightOutlook? of({
    required double? todayKg,
    required double wantedKg,
    required double heightCm,
    required Training training,
    required EnergyNeed today,
    required EnergyNeed wanted,
  }) {
    if (todayKg == null || wantedKg >= todayKg) return null;
    if (training != Training.none) return null;
    if (isBelowBmi(todayKg, heightCm, TargetNumbers.slimBmi)) return null;
    final fewer = today.perDay - wanted.perDay;
    return WeightOutlook._(
      wantedKg: todayKg - wantedKg,
      likelyKg:
          fewer *
          TargetNumbers.kilojoulesPerCalorie /
          TargetNumbers.kilojoulesPerKilogram,
    );
  }

  /// How many kg somebody wants to lose.
  final double wantedKg;

  /// How many the rule expects in the end. Less than [wantedKg]: a body that
  /// has become lighter uses less than the formula for the energy at rest says.
  final double likelyKg;

  /// Half of [likelyKg] is gone after about so many years, 95 % after
  /// [yearsToMost].
  int get yearsToHalf => TargetNumbers.yearsToHalf;
  int get yearsToMost => TargetNumbers.yearsToMost;
}

/// The weight in kg at a body mass index.
double weightAtBmi(double bmi, double heightCm) =>
    bmi * heightCm * heightCm / 10000;

/// Exactly at the index is not below it, whatever binary numbers make of it.
bool isBelowBmi(double weightKg, double heightCm, double bmi) =>
    weightKg < weightAtBmi(bmi, heightCm) - 1e-9;
