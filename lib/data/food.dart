// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/nutrients.dart';

/// Something that can go into a meal: a food that comes with the app, or one of
/// the user's own.
abstract interface class Food {
  /// The `food_source` and `food_key` of docs/DATA_FORMAT.md.
  String get source;
  String get key;

  /// Both in one word, for lists that hold foods of several sources
  /// ([foodCode]).
  String get code;

  /// The values per 100 g of the edible part.
  Nutrients get per100Grams;
}

/// A basic food goes by its plain code, any other has its source before it.
String foodCode(String source, String key) =>
    source == 'basic' ? key : '$source:$key';
