// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/nutrient.dart';
import 'generated/app_texts.dart';

/// What people call the nutrients.
extension NutrientNames on AppTexts {
  /// Fails for a nutrient without a name here, so that none is shown without
  /// one.
  String nutrientName(Nutrient nutrient) => switch (nutrient.code) {
    'ENERCC' => calories,
    'PROT625' => protein,
    'FAT' => fat,
    'CHO' => carbs,
    'SUGAR' => ofWhichSugar,
    'FASAT' => ofWhichSaturated,
    'FIBT' => fibre,
    'NACL' => salt,
    'ALC' => alcohol,
    'VITA' => vitamin('A'),
    'VITD' => vitamin('D'),
    'VITE' => vitamin('E'),
    'VITK' => vitamin('K'),
    'THIA' => vitamin('B1'),
    'RIBF' => vitamin('B2'),
    'NIAEQ' => niacin,
    'PANTAC' => pantothenicAcid,
    'VITB6' => vitamin('B6'),
    'BIOT' => biotin,
    'FOL' => folate,
    'VITB12' => vitamin('B12'),
    'VITC' => vitamin('C'),
    'K' => potassium,
    'CA' => calcium,
    'MG' => magnesium,
    'P' => phosphorus,
    'FE' => iron,
    'ZN' => zinc,
    'ID' => iodine,
    final code => throw ArgumentError.value(code, 'nutrient', 'has no name'),
  };
}
