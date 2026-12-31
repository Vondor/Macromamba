// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'target_numbers.dart';

enum OwnField { calories, protein, mealCalories, mealProtein }

/// Numbers that somebody typed in as their own target, for a day and for a
/// meal. They are open to everybody, also to those who get no suggestion, and
/// nothing about the body is asked. An empty field is nothing, never 0.
final class OwnNumbers {
  const OwnNumbers({
    this.calories,
    this.proteinGrams,
    this.mealCalories,
    this.mealProteinGrams,
  });

  final double? calories;
  final double? proteinGrams;
  final double? mealCalories;
  final double? mealProteinGrams;

  bool get isEmpty =>
      calories == null &&
      proteinGrams == null &&
      mealCalories == null &&
      mealProteinGrams == null;

  /// The fields that cannot be a target: 0, below 0, or so much that it must
  /// be a slip.
  Set<OwnField> get unlikely => {
    if (_isUnlikely(calories, TargetNumbers.mostOwnCalories)) OwnField.calories,
    if (_isUnlikely(proteinGrams, TargetNumbers.mostOwnProtein))
      OwnField.protein,
    if (_isUnlikely(mealCalories, TargetNumbers.mostOwnCalories))
      OwnField.mealCalories,
    if (_isUnlikely(mealProteinGrams, TargetNumbers.mostOwnProtein))
      OwnField.mealProtein,
  };

  /// So few calories for a day that eating like that belongs into medical
  /// care. It forbids nothing.
  bool get isVeryLow =>
      calories != null && calories! < TargetNumbers.veryFewCalories;

  static bool _isUnlikely(double? value, double most) =>
      value != null && !(value > 0 && value <= most);
}
