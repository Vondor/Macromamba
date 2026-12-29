// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'nutrients.dart';
import 'tables.dart';

/// [values] as they are handed to SQLite. All writes of rows that can be
/// synced go through here. Refuses, with an [ArgumentError], what the tables
/// cannot check themselves or would check differently on an old phone. The
/// error does not hold the value: it is what the user typed.
Map<String, Object?> storedValues(Map<String, Object?> values) =>
    values.map((column, value) => MapEntry(column, _stored(column, value)));

Object? _stored(String column, Object? value) {
  // SQLite also takes Deleted_At or "deleted_at" for deleted_at.
  if (!_name.hasMatch(column)) {
    throw ArgumentError.value(column, 'values', 'not the name of a column');
  }
  if (syncColumns.contains(column) || editColumns.contains(column)) {
    throw ArgumentError.value(column, 'values', 'written by the store itself');
  }
  if (decimalColumns.contains(column)) return _decimal(column, value);
  // Whether it may be empty is for the table to say.
  if (value == null) return null;
  if (wholeNumberColumns.contains(column)) {
    if (value is! int) throw ArgumentError('not a whole number', column);
    return value;
  }
  // SQLite would keep bytes as they are and turn a number into text.
  if (value is! String) throw ArgumentError('not a text', column);
  switch (column) {
    case 'barcode':
      return storedBarcode(value);
    case 'nutrients' when !_isNutrients(value):
    case 'ingredients' when !_isIngredients(value):
      throw ArgumentError('not in the format of docs/DATA_FORMAT.md', column);
  }
  return value;
}

/// The one form in which a barcode is stored. Whoever looks for a barcode must
/// look for this form. The same product can be read with 12 digits or with 13,
/// of which the first is a 0.
String storedBarcode(String barcode) {
  if (!RegExp(r'^[0-9]+$').hasMatch(barcode)) {
    throw ArgumentError('not only digits', 'barcode');
  }
  return barcode.length == 12 ? '0$barcode' : barcode;
}

final _name = RegExp(r'^[a-z][a-z_]*$');

double? _decimal(String column, Object? value) => switch (value) {
  null => null,
  // SQLite would turn "not a number" into "no value" without a word.
  num() when value.isFinite => value.toDouble(),
  _ => throw ArgumentError('not a finite number', column),
};

bool _isNutrients(String value) {
  try {
    decodeNutrients(value);
    return true;
  } on FormatException {
    return false;
  }
}

/// A list of ingredients, each with nutrients as text.
bool _isIngredients(String value) {
  try {
    final list = jsonDecode(value);
    return list is List &&
        list.every(
          (e) => switch (e) {
            {'nutrients': final String text} => _isNutrients(text),
            _ => false,
          },
        );
  } on FormatException {
    return false;
  }
}
