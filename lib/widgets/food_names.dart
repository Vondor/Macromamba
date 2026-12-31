// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../l10n/generated/app_texts.dart';

/// What to call [food]: a basic one in the app's language, the user's own as
/// they called it, and a product as Open Food Facts does.
String foodName(FoodCatalogue foods, Food food) => switch (food) {
  BasicFood() => foods.nameOf(food),
  OwnFood(:final name) || Product(:final name) => name,
  _ => throw ArgumentError.value(food.source, 'food', 'has no name'),
};

/// What stands below the name of [food] wherever it is chosen: exactly which
/// one it is, and the original name if software translated that. Null if
/// there is nothing to add.
///
/// [inList] leaves the words "translated by software" out: in every row they
/// are louder than the names, and the page behind the row says them.
String? exactNames(
  AppTexts texts,
  FoodCatalogue foods,
  BasicFood food, {
  bool inList = false,
}) {
  final lines = [
    ?foods.exactNameOf(food),
    if (foods.translationOf(food) != null)
      inList
          ? texts.originalName(food.originalName)
          : texts.translatedFrom(food.originalName),
  ];
  return lines.isEmpty ? null : lines.join('\n');
}
