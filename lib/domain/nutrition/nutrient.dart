// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The unit of a nutrient's amounts.
enum NutrientUnit { kilocalorie, gram, milligram, microgram }

/// Something a food contains and the app adds up, energy included.
///
/// This is a class and not an enum, so that the calculation works for any list
/// of nutrients. Which ones the app ships is still open (Q-009); only those
/// that the rules in docs/BUILD_PLAN.md name themselves are constants here.
final class Nutrient {
  const Nutrient(this.id, this.unit, {this.decimalBelowTen = false});

  static const calories = Nutrient('calories', NutrientUnit.kilocalorie);
  static const protein = Nutrient('protein', NutrientUnit.gram);
  static const fat = Nutrient('fat', NutrientUnit.gram);
  static const carbohydrates = Nutrient('carbohydrates', NutrientUnit.gram);
  static const salt = Nutrient(
    'salt',
    NutrientUnit.gram,
    decimalBelowTen: true,
  );

  /// Internal name, never shown to the user.
  final String id;

  final NutrientUnit unit;

  /// Whether amounts below 10 are shown with one decimal everywhere, not only
  /// per 100 g.
  final bool decimalBelowTen;

  // The unit counts too: the same id in two units must never be added up.
  @override
  bool operator ==(Object other) =>
      other is Nutrient && other.id == id && other.unit == unit;

  @override
  int get hashCode => Object.hash(id, unit);

  @override
  String toString() => '$id (${unit.name})';
}
