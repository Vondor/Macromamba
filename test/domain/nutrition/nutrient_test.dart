// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';

const _kcal = NutrientUnit.kilocalorie;
const _g = NutrientUnit.gram;
const _mg = NutrientUnit.milligram;
const _ug = NutrientUnit.microgram;

const _whole = NutrientRounding.whole;
const _grams = NutrientRounding.grams;
const _salt = NutrientRounding.salt;
const _small = NutrientRounding.small;

/// Typed by hand from the list of components of the BLS 4.0, whose names for
/// the codes are the comments. Never fill it from the code: two codes swapped
/// in nutrient.dart would show one nutrient's numbers under another's name.
const _table = [
  (Nutrient.calories, 'ENERCC', _kcal, _whole), // energy, kilocalories
  (Nutrient.protein, 'PROT625', _g, _grams), // protein, nitrogen x 6.25
  (Nutrient.fat, 'FAT', _g, _grams), // fat
  (Nutrient.carbohydrates, 'CHO', _g, _grams), // carbohydrates, available
  (Nutrient.sugar, 'SUGAR', _g, _grams), // sugar, total
  (Nutrient.saturatedFat, 'FASAT', _g, _grams), // fatty acids, saturated
  (Nutrient.fibre, 'FIBT', _g, _grams), // dietary fibre, total
  (Nutrient.salt, 'NACL', _g, _salt), // salt (sodium chloride)
  (Nutrient.alcohol, 'ALC', _g, _grams), // alcohol (ethanol)
  (Nutrient.vitaminA, 'VITA', _ug, _small), // retinol equivalents
  (Nutrient.vitaminD, 'VITD', _ug, _small), // vitamin D
  (Nutrient.vitaminE, 'VITE', _mg, _small), // alpha-tocopherol
  (Nutrient.vitaminK, 'VITK', _ug, _small), // vitamin K
  (Nutrient.vitaminB1, 'THIA', _mg, _small), // thiamin
  (Nutrient.vitaminB2, 'RIBF', _mg, _small), // riboflavin
  (Nutrient.niacin, 'NIAEQ', _mg, _small), // niacin equivalents
  (Nutrient.pantothenicAcid, 'PANTAC', _mg, _small), // pantothenic acid
  (Nutrient.vitaminB6, 'VITB6', _mg, _small), // vitamin B6, there in µg
  (Nutrient.biotin, 'BIOT', _ug, _small), // biotin
  (Nutrient.folate, 'FOL', _ug, _small), // folate equivalents
  (Nutrient.vitaminB12, 'VITB12', _ug, _small), // cobalamins
  (Nutrient.vitaminC, 'VITC', _mg, _small), // vitamin C
  (Nutrient.potassium, 'K', _mg, _small), // potassium
  (Nutrient.calcium, 'CA', _mg, _small), // calcium
  (Nutrient.magnesium, 'MG', _mg, _small), // magnesium
  (Nutrient.phosphorus, 'P', _mg, _small), // phosphorus
  (Nutrient.iron, 'FE', _mg, _small), // iron
  (Nutrient.zinc, 'ZN', _mg, _small), // zinc
  (Nutrient.iodine, 'ID', _ug, _small), // iodide
];

void main() {
  test('every nutrient has its own source code, unit and rounding', () {
    expect(_table, hasLength(29));
    expect(Nutrient.all, [for (final (nutrient, _, _, _) in _table) nutrient]);
    for (final (nutrient, code, unit, rounding) in _table) {
      expect(
        (nutrient.code, nutrient.unit, nutrient.rounding),
        (code, unit, rounding),
      );
      expect(Nutrient.withCode(code), same(nutrient));
    }
  });
}
