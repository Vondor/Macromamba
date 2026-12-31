// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// Answers of Open Food Facts to version 3.6 of its interface, made up after
/// its public source code. No such product exists: numbers that begin with 2
/// are for use inside a shop.
const oatBarcode = '2900000000018';

/// The numbers as on a package, by the names the list has for them.
const oatValues = {
  'energy-kj': 1891,
  'fat': 18,
  'saturated-fat': 2.4,
  'carbohydrates': 62,
  'sugars': 21,
  'fiber': 6.5,
  'proteins': 8,
};

Map<String, Object?> nutrients(Map<String, num> values) => {
  for (final MapEntry(key: name, :value) in values.entries)
    name: {
      'value': value,
      'value_string': '$value',
      'unit': switch (name) {
        'energy-kj' || 'energy' => 'kJ',
        'energy-kcal' => 'kcal',
        _ => 'g',
      },
    },
};

Map<String, Object?> inputSet(
  Map<String, Object?> nutrients, {
  String per = '100g',
  String preparation = 'as_sold',
  String source = 'packaging',
}) => {
  'preparation': preparation,
  'per': per,
  'per_quantity': 100,
  'per_unit': 'g',
  'source': source,
  'nutrients': nutrients,
};

String found({
  String code = oatBarcode,
  Object? name = 'Oat biscuits',
  Object? quantity = '300 g',
  List<Object?>? sets,
  Object? nutrition,
}) => jsonEncode({
  'code': code,
  'errors': <Object?>[],
  'warnings': <Object?>[],
  'status': 'success',
  'result': {
    'id': 'product_found',
    'name': 'Product found',
    'lc_name': 'Product found',
  },
  'product': {
    'code': code,
    'product_name': ?name,
    'quantity': ?quantity,
    'nutrition':
        nutrition ??
        {
          'input_sets': sets ?? [inputSet(nutrients(oatValues))],
        },
  },
});

String notFound({String code = oatBarcode, String id = 'product_not_found'}) =>
    jsonEncode({
      'code': code,
      'errors': [
        {
          'field': {'id': 'code', 'value': code},
          'impact': {'id': 'failure'},
          'message': {'id': id},
        },
      ],
      'warnings': <Object?>[],
      'status': 'failure',
      'result': {'id': id, 'name': 'made up', 'lc_name': 'made up'},
    });
