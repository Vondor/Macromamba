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

  /// The values per 100 g of the edible part, or per 100 ml of a drink. The app
  /// counts 100 ml as 100 g and never converts one into the other.
  Nutrients get per100Grams;

  /// Whether [per100Grams] are for 100 ml. Null if nobody has said which of them
  /// the package means; then the pages name both.
  bool? get isPer100Millilitres;
}

/// The words in the columns `values_per` (docs/DATA_FORMAT.md).
const perGrams = 'g';
const perMillilitres = 'ml';

/// What the column says. An empty one says nothing about a package. A food
/// without one was typed in under the words "per 100 g".
bool? readsPerMillilitres(Object? stored, {required bool isFromPackage}) =>
    switch (stored) {
      perMillilitres => true,
      perGrams => false,
      _ => isFromPackage ? null : false,
    };

/// The other way round.
String? storedPer(bool? isMillilitres, {required bool isFromPackage}) =>
    switch (isMillilitres) {
      true => perMillilitres,
      false when isFromPackage => perGrams,
      _ => null,
    };

/// A basic food goes by its plain code, any other has its source before it.
String foodCode(String source, String key) =>
    source == 'basic' ? key : '$source:$key';
