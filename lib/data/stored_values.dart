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
  switch ((column, value)) {
    case (_, double()):
      throw ArgumentError('takes no decimals', column);
    case ('nutrients', _) when !_isNutrients(value):
    case ('ingredients', _) when !_isIngredients(value):
      throw ArgumentError('not in the format of docs/DATA_FORMAT.md', column);
  }
  return value;
}

final _name = RegExp(r'^[a-z][a-z_]*$');

double? _decimal(String column, Object? value) => switch (value) {
  null => null,
  // SQLite would turn "not a number" into "no value" without a word.
  num() when value.isFinite => value.toDouble(),
  _ => throw ArgumentError('not a finite number', column),
};

bool _isNutrients(Object? value) {
  if (value is! String) return false;
  try {
    decodeNutrients(value);
    return true;
  } on FormatException {
    return false;
  }
}

/// A list of ingredients, each with nutrients as text.
bool _isIngredients(Object? value) {
  if (value is! String) return false;
  try {
    final list = jsonDecode(value);
    return list is List &&
        list.every((e) => e is Map && _isNutrients(e['nutrients']));
  } on FormatException {
    return false;
  }
}
