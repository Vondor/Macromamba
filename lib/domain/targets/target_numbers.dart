// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// Every number the targets are calculated with. Each stands in
/// docs/RESEARCH.md ("The numbers of the targets") with its source or as our
/// own choice; a test compares that table with this file in both directions.
abstract final class TargetNumbers {
  // Energy at rest, in kcal a day (Mifflin and others, 1990).
  static const restPerKilogram = 10.0;
  static const restPerCentimetre = 6.25;
  static const restPerYear = 5.0;
  static const restForMen = 5.0;
  static const restForWomen = -161.0;
  static const formulaFromAge = 19;
  static const formulaToAge = 78;

  /// How far off the energy at rest often is, as a share of it: about 87 of
  /// 100 people of normal weight and 75 of 100 with obesity lie within it.
  static const spreadOfRest = 0.10;

  // Times the energy at rest, in tenths, because 1.4 + 0.2 is not 1.6 in
  // binary numbers.
  static const sittingTenths = 14;
  static const standingTenths = 18;
  static const physicalTenths = 20;
  static const trainingLowTenths = 1;
  static const trainingMediumTenths = 2;
  static const trainingHighTenths = 3;

  // Calories a day on top, to build muscle.
  static const surplusFrom = 360.0;
  static const surplusTo = 480.0;

  // Grams of protein a day per kg of slim weight.
  static const proteinFrom = 1.6;
  static const proteinTo = 2.2;

  // Body mass index: kg divided by the height in metres twice.
  static const lowestBmi = 18.5;
  static const slimBmi = 25.0;

  /// A slim weight somebody sets for themselves goes up to here.
  static const mostSlimBmi = 30.0;

  /// From here on nothing is added to build muscle.
  static const noSurplusBmi = 30.0;

  // Who gets a suggestion.
  static const adultAge = 18;

  // The least a day for losing weight.
  static const leastCaloriesWomen = 1200.0;
  static const leastCaloriesMen = 1500.0;

  /// Below it, eating so little belongs into medical care, also without losing
  /// weight.
  static const veryFewCalories = 800.0;

  /// To eat more than so much less than one uses is a large step.
  static const largeGap = 750.0;

  // Outside of these a number is taken for a slip.
  static const oldestAge = 100;
  static const lowestHeight = 130.0;
  static const highestHeight = 230.0;
  static const lowestWeight = 30.0;
  static const highestWeight = 300.0;
  static const mostOwnCalories = 20000.0;
  static const mostOwnProtein = 1000.0;

  // How the calories split.
  static const fatShare = 0.30;
  static const caloriesPerGramProtein = 4;
  static const caloriesPerGramCarbs = 4;
  static const caloriesPerGramFat = 9;

  // How the weight follows (Hall and others, 2011).
  static const kilojoulesPerKilogram = 100.0;
  static const kilojoulesPerCalorie = 4.184;
  static const yearsToHalf = 1;
  static const yearsToMost = 3;

  // What a result is rounded to.
  static const wishedCaloriesStep = 100;
  static const trainingCaloriesStep = 10;
}
