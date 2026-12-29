// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The unit of a nutrient's amounts.
enum NutrientUnit { kilocalorie, gram, milligram, microgram }

/// How amounts of a nutrient are rounded for display (rounding.dart does it).
enum NutrientRounding {
  /// Always whole numbers.
  whole,

  /// One decimal per 100 g, otherwise whole numbers.
  grams,

  /// One decimal per 100 g and everywhere below 10.
  salt,

  /// Two decimals below 1, one below 10, then whole numbers, so that 0.9 and
  /// 1.4 never look the same.
  small,
}

/// Something a food contains and the app adds up, energy included.
///
/// This is a class and not an enum, so that the calculation works for any list
/// of nutrients. [all] is the one list of those that the app knows, with their
/// units and rounding.
final class Nutrient {
  const Nutrient(this.code, this.unit, this.rounding);

  const Nutrient._gram(this.code)
    : unit = NutrientUnit.gram,
      rounding = NutrientRounding.grams;

  const Nutrient._milligram(this.code)
    : unit = NutrientUnit.milligram,
      rounding = NutrientRounding.small;

  const Nutrient._microgram(this.code)
    : unit = NutrientUnit.microgram,
      rounding = NutrientRounding.small;

  static const calories = Nutrient(
    'ENERCC',
    NutrientUnit.kilocalorie,
    NutrientRounding.whole,
  );
  static const protein = Nutrient._gram('PROT625');
  static const fat = Nutrient._gram('FAT');
  static const carbohydrates = Nutrient._gram('CHO');
  static const sugar = Nutrient._gram('SUGAR');
  static const saturatedFat = Nutrient._gram('FASAT');
  static const fibre = Nutrient._gram('FIBT');
  static const salt = Nutrient(
    'NACL',
    NutrientUnit.gram,
    NutrientRounding.salt,
  );
  static const alcohol = Nutrient._gram('ALC');

  /// Retinol equivalents.
  static const vitaminA = Nutrient._microgram('VITA');
  static const vitaminD = Nutrient._microgram('VITD');
  static const vitaminE = Nutrient._milligram('VITE');
  static const vitaminK = Nutrient._microgram('VITK');
  static const vitaminB1 = Nutrient._milligram('THIA');
  static const vitaminB2 = Nutrient._milligram('RIBF');

  /// Niacin equivalents: also what the body makes from protein.
  static const niacin = Nutrient._milligram('NIAEQ');
  static const pantothenicAcid = Nutrient._milligram('PANTAC');

  /// In milligrams, as on labels in the EU; the source has micrograms.
  static const vitaminB6 = Nutrient._milligram('VITB6');
  static const biotin = Nutrient._microgram('BIOT');

  /// Folate equivalents: added folic acid counts 1.7 times.
  static const folate = Nutrient._microgram('FOL');
  static const vitaminB12 = Nutrient._microgram('VITB12');
  static const vitaminC = Nutrient._milligram('VITC');
  static const potassium = Nutrient._milligram('K');
  static const calcium = Nutrient._milligram('CA');
  static const magnesium = Nutrient._milligram('MG');
  static const phosphorus = Nutrient._milligram('P');
  static const iron = Nutrient._milligram('FE');
  static const zinc = Nutrient._milligram('ZN');
  static const iodine = Nutrient._microgram('ID');

  /// Every nutrient of the app, in the order in which pages show them. Which
  /// of them the shipped foods have is up to the food file (docs/FOOD_DATA.md).
  static const all = [
    calories, protein, fat, carbohydrates, //
    sugar, saturatedFat, fibre, salt, alcohol,
    vitaminA, vitaminD, vitaminE, vitaminK, vitaminB1, vitaminB2, niacin,
    pantothenicAcid, vitaminB6, biotin, folate, vitaminB12, vitaminC,
    potassium, calcium, magnesium, phosphorus, iron, zinc, iodine,
  ];

  static final _byCode = {for (final nutrient in all) nutrient.code: nutrient};

  /// The nutrient of [all] with this code, or null.
  static Nutrient? withCode(String code) => _byCode[code];

  /// The code of docs/FOOD_DATA.md. It is stored in the user's data
  /// (docs/DATA_FORMAT.md) and never shown.
  final String code;

  final NutrientUnit unit;

  final NutrientRounding rounding;

  // The unit counts too: the same code in two units must never be added up.
  @override
  bool operator ==(Object other) =>
      other is Nutrient && other.code == code && other.unit == unit;

  @override
  int get hashCode => Object.hash(code, unit);

  @override
  String toString() => '$code (${unit.name})';
}
