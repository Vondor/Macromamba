// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'target_numbers.dart';

/// How the calories of a target can split into protein, fat and
/// carbohydrates, in whole grams. Protein is given, fat gets a fixed share and
/// carbohydrates the rest. An example, not something to reach.
final class MacroSplit {
  const MacroSplit._(this.protein, this.fat, this.carbs);

  /// Nothing if the protein or the calories are not known, or if the protein
  /// and the fat alone have more calories than there are.
  static MacroSplit? of({
    required double? calories,
    required double? proteinGrams,
  }) {
    if (calories == null || proteinGrams == null) return null;
    if (!calories.isFinite || !proteinGrams.isFinite) return null;
    if (calories <= 0 || proteinGrams < 0) return null;
    final protein = proteinGrams.round();
    final fat =
        (calories * TargetNumbers.fatShare / TargetNumbers.caloriesPerGramFat)
            .round();
    // From the rounded grams, so that the three fit the calories to 2 kcal.
    final left =
        calories -
        protein * TargetNumbers.caloriesPerGramProtein -
        fat * TargetNumbers.caloriesPerGramFat;
    if (left < 0) return null;
    return MacroSplit._(
      protein,
      fat,
      (left / TargetNumbers.caloriesPerGramCarbs).round(),
    );
  }

  final int protein;
  final int fat;
  final int carbs;

  int get calories =>
      protein * TargetNumbers.caloriesPerGramProtein +
      fat * TargetNumbers.caloriesPerGramFat +
      carbs * TargetNumbers.caloriesPerGramCarbs;
}
