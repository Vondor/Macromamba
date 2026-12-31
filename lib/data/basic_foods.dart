// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import 'asset_text.dart';
import 'food.dart';

/// How the Max Rubner-Institut wants to be credited for the basic foods, word
/// for word and therefore in German. The food file has the same text; it is
/// here too, so that it can be shown without the foods (docs/THIRD_PARTY.md).
const basicFoodsCredit =
    'Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), '
    'Version 4.0 — Deutsche Nährstoffdatenbank. Karlsruhe. '
    'DOI: 10.25826/Data20251217-134202-0';

/// Its licence.
const basicFoodsLicence = 'CC BY 4.0';
const basicFoodsLicenceLink = 'https://creativecommons.org/licenses/by/4.0/';

/// A food that comes with the app. Nothing can change it.
final class BasicFood implements Food {
  BasicFood._(this.code, this._names, this._values, this._columns);

  /// What a recipe refers to: `food_key` where `food_source` is `basic`
  /// (docs/DATA_FORMAT.md).
  @override
  final String code;

  @override
  String get source => 'basic';

  @override
  String get key => code;

  final Map<String, String> _names;
  final List<String> _values;
  final List<Nutrient> _columns;

  /// The name in the source, which is German.
  String get originalName => _names['de']!;

  /// The name in a language such as `en`; the original one if there is none.
  String nameIn(String language) => _names[language] ?? originalName;

  /// The same, but null if there is none in that language.
  String? ownNameIn(String language) => _names[language];

  /// The values per 100 g of the edible part. A nutrient that the food file
  /// does not have is unknown.
  ///
  /// Read when asked for, because all values of all foods at once would make
  /// the start slower. A copy of these goes into a recipe (`encodeAmounts` in
  /// nutrients.dart), so a new food file never changes one.
  @override
  late final Nutrients per100Grams = Nutrients({
    for (final (i, nutrient) in _columns.indexed) nutrient: _amount(_values[i]),
  });

  @override
  bool get isPer100Millilitres => false;

  static Amount _amount(String text) {
    if (text == '-') return const Amount.unknown();
    if (text == 'tr') return const Amount.traces();
    final isAtLeast = text.startsWith('>=');
    final number = isAtLeast ? text.substring(2) : text;
    if (!_number.hasMatch(number)) {
      throw FormatException('not a value in the food file', text);
    }
    final value = double.parse(number);
    return isAtLeast ? Amount.atLeast(value) : Amount.known(value);
  }

  static final _number = RegExp(r'^[0-9]+(\.[0-9]+)?$');
}

/// The foods that come with the app, from one read-only file in it. They have
/// nothing to do with the user's data. tools/make_foods.py makes the file and
/// docs/FOOD_DATA.md describes it.
final class BasicFoods {
  BasicFoods._(this.source, this.nutrients, this._byCode);

  /// Reads the text of a food file. Throws a [FormatException] if it is not
  /// one, has a nutrient or a unit that is not in [Nutrient.all], or has more
  /// or fewer foods than it says at its start.
  factory BasicFoods.parse(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((line) => !line.startsWith('#'))
        .iterator;
    List<String> next() => lines.moveNext()
        ? lines.current.split('\t')
        : throw const FormatException('the food file is cut off');

    final first = next();
    if (first case ['macromamba-foods', '1', final count, final source]) {
      final head = next();
      final names = <String>[];
      final nutrients = <Nutrient>[];
      for (final (i, title) in head.indexed) {
        if (i == 0 && title == 'code') continue;
        if (title.startsWith('name:') && nutrients.isEmpty) {
          names.add(title.substring(5));
        } else {
          nutrients.add(_nutrient(title));
        }
      }
      if (head.first != 'code' ||
          !names.contains('de') ||
          head.toSet().length != head.length) {
        throw FormatException('unexpected columns in the food file', head);
      }

      final foods = <String, BasicFood>{};
      while (lines.moveNext()) {
        final row = lines.current.split('\t');
        final code = row.first;
        if (row.length != head.length ||
            row.contains('') ||
            foods.containsKey(code)) {
          throw FormatException('a wrong row in the food file', row);
        }
        foods[code] = BasicFood._(
          code,
          {for (final (i, language) in names.indexed) language: row[i + 1]},
          row.sublist(names.length + 1),
          nutrients,
        );
      }
      if ('${foods.length}' != count) {
        throw FormatException('${foods.length} foods in the food file', count);
      }
      return BasicFoods._(source, List.unmodifiable(nutrients), foods);
    }
    throw FormatException('not a food file of this app', first);
  }

  /// Such as `FE[mg]`. The unit is there so that a wrong one is noticed.
  static Nutrient _nutrient(String title) {
    for (final nutrient in Nutrient.all) {
      final unit = switch (nutrient.unit) {
        NutrientUnit.kilocalorie => 'kcal',
        NutrientUnit.gram => 'g',
        NutrientUnit.milligram => 'mg',
        NutrientUnit.microgram => 'ug',
      };
      if (title == '${nutrient.code}[$unit]') return nutrient;
    }
    throw FormatException('unknown column in the food file', title);
  }

  /// Whom to credit, as the source asks.
  final String source;

  /// The nutrients that the file has values for.
  final List<Nutrient> nutrients;

  final Map<String, BasicFood> _byCode;

  /// All foods, in the order of their codes.
  Iterable<BasicFood> get all => _byCode.values;

  /// The food with this code, or null.
  BasicFood? operator [](String code) => _byCode[code];
}

Future<BasicFoods>? _opening;

/// The foods of the app. All callers get the same ones; after a failure the
/// next call tries again.
Future<BasicFoods> openBasicFoods() {
  final running = _opening;
  if (running != null) return running;
  final opening = _open();
  _opening = opening;
  opening.then<void>((_) {}, onError: (_) => _opening = null);
  return opening;
}

Future<BasicFoods> _open() async =>
    BasicFoods.parse(await assetText('assets/foods/basic-foods.tsv'));
