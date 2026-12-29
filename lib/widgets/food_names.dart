// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../data/basic_foods.dart';
import '../data/food_catalogue.dart';
import '../l10n/generated/app_texts.dart';

/// What stands below the name of [food] wherever it is chosen: exactly which
/// one it is, and the original name if software translated that. Null if
/// there is nothing to add.
String? exactNames(AppTexts texts, FoodCatalogue foods, BasicFood food) {
  final lines = [
    ?foods.exactNameOf(food),
    if (foods.translationOf(food) != null)
      texts.translatedFrom(food.originalName),
  ];
  return lines.isEmpty ? null : lines.join('\n');
}
