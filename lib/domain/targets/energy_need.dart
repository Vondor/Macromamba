// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'target_numbers.dart';

/// Which form of the formula counts. The names are what the store holds in
/// `body_data.sex` (docs/DATA_FORMAT.md).
enum EnergyFormula { women, men }

/// The day without sport. The names are stored in `body_data.activity`.
enum DailyActivity {
  sitting(TargetNumbers.sittingTenths),
  standing(TargetNumbers.standingTenths),
  physical(TargetNumbers.physicalTenths);

  const DailyActivity(this.tenths);

  /// Ten times the factor for the energy at rest.
  final int tenths;
}

/// How often somebody trains in a week: 1 to 2, 3 to 4, 5 or more times. The
/// names are stored in `body_data.training`.
enum Training {
  low(TargetNumbers.trainingLowTenths),
  medium(TargetNumbers.trainingMediumTenths),
  high(TargetNumbers.trainingHighTenths);

  const Training(this.tenths);

  /// Added to those of the [DailyActivity].
  final int tenths;
}

/// What a body probably uses in a day, in kcal. An estimate, and never rounded
/// here.
final class EnergyNeed {
  const EnergyNeed._(this.atRest, this._tenths);

  /// For checked numbers only: `suggestFor...` refuses what makes no sense.
  /// Without [training], sport is not counted.
  factory EnergyNeed.of({
    required EnergyFormula formula,
    required int age,
    required double heightCm,
    required double weightKg,
    required DailyActivity activity,
    Training? training,
  }) => EnergyNeed._(
    TargetNumbers.restPerKilogram * weightKg +
        TargetNumbers.restPerCentimetre * heightCm -
        TargetNumbers.restPerYear * age +
        switch (formula) {
          EnergyFormula.women => TargetNumbers.restForWomen,
          EnergyFormula.men => TargetNumbers.restForMen,
        },
    activity.tenths + (training?.tenths ?? 0),
  );

  final double atRest;
  final int _tenths;

  /// All day long, what is used at rest included.
  double get perDay => atRest * _tenths / 10;

  /// What the day adds to [atRest].
  double get fromTheDay => perDay - atRest;

  /// Most people lie between these two as far as the energy at rest goes. That
  /// somebody judges their own day wrongly comes on top, and no source gives a
  /// number for it.
  double get probablyFrom => perDay * (1 - TargetNumbers.spreadOfRest);
  double get probablyTo => perDay * (1 + TargetNumbers.spreadOfRest);
}
