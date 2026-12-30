// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import '../domain/kitchen_unit.dart';

/// How the source of the kitchen weights asks to be named. The first line of
/// the file says the same; a test compares them.
const kitchenWeightsCredit =
    'U.S. Department of Agriculture, Agricultural Research Service, '
    'Beltsville Human Nutrition Research Center. FoodData Central. '
    '[Internet]. [cited 2026-12-30]. '
    'Available from https://fdc.nal.usda.gov/.';

/// What one of a unit weighs. [isFromSource] says that it was worked out from
/// the USDA's data; otherwise it is an estimate of our own, and must never look
/// like the other. [size] says what one is, where that is not plain.
typedef KitchenWeight = ({
  double grams,
  bool isFromSource,
  List<SizeNote> size,
});

/// What a piece, a spoon or a cup of a basic food weighs. docs/FOOD_DATA.md
/// describes the file.
final class KitchenWeights {
  const KitchenWeights._(this._byCode, this._first);

  static const none = KitchenWeights._({}, {});

  /// Throws a [FormatException] if [text] is not such a file, has a unit that
  /// the app does not know, a weight that is none, the same unit twice, a note
  /// that it can't read, or more or fewer foods than it says at its start.
  factory KitchenWeights.parse(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((line) => !line.startsWith('#'))
        .iterator;
    List<String> next() => lines.moveNext()
        ? lines.current.split('\t')
        : throw const FormatException('the kitchen weights are cut off');

    if ((next(), next()) case (
      ['macromamba-kitchen-weights', '1', final count, _],
      ['code', 'unit', 'grams', 'origin', ...],
    )) {
      final byCode = <String, Map<KitchenUnit, KitchenWeight>>{};
      final first = <String, KitchenUnit>{};
      while (lines.moveNext()) {
        final row = lines.current.split('\t');
        final [code, word, number, origin, ...] = row.length < 4
            ? throw FormatException('a wrong row in the kitchen weights', row)
            : row;
        final unit = KitchenUnit.named(word);
        final grams = double.tryParse(number);
        final its = byCode[code] ??= {};
        if (unit == null ||
            grams == null ||
            !(grams > 0 && grams <= mostUnitGrams) ||
            its.containsKey(unit)) {
          throw FormatException('a wrong row in the kitchen weights', row);
        }
        final size = <SizeNote>[];
        final note = row.length > 8 ? row[8] : '-';
        for (final part in note == '-' ? const <String>[] : note.split('; ')) {
          if (part == 'first' && !first.containsKey(code)) {
            first[code] = unit;
          } else if (part.startsWith('shows: ')) {
            for (final word in part.substring(7).split(', ')) {
              size.add(
                SizeNote.values.asNameMap()[word] ??
                    (throw FormatException('an unknown size', row)),
              );
            }
          } else if (!part.startsWith('confirmed: ')) {
            throw FormatException('an unknown note', row);
          }
        }
        its[unit] = (
          grams: grams,
          isFromSource: switch (origin) {
            'own' => false,
            _ when origin.startsWith('fdc:') => true,
            _ => throw FormatException('an unknown origin', row),
          },
          size: size,
        );
      }
      if ('${byCode.length}' != count) {
        throw FormatException(
          '${byCode.length} foods with kitchen weights, not',
          count,
        );
      }
      return KitchenWeights._(byCode, first);
    }
    throw const FormatException('not a file of kitchen weights');
  }

  final Map<String, Map<KitchenUnit, KitchenWeight>> _byCode;
  final Map<String, KitchenUnit> _first;

  /// The codes of the foods that have any.
  Iterable<String> get codes => _byCode.keys;

  /// Those of one food. Empty if it has none.
  Map<KitchenUnit, KitchenWeight> of(String code) => _byCode[code] ?? const {};

  /// With which unit the food opens, if that is another one than
  /// [KitchenUnit.likeliest] says.
  KitchenUnit? firstOf(String code) => _first[code];
}
