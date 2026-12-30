// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// Checks the list of kitchen weights itself. The app reads only what it needs
// of it, so the few lines that take all of it apart are here. How the app reads
// it is in kitchen_weights_file_test.dart.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';

/// The units, in the order they have in the file, and what is plausible for
/// one of them, in grams. What lies outside needs a note "confirmed: ...".
const _plausible = <String, (double, double)>{
  'piece': (1, 400),
  'slice': (5, 60),
  'clove': (2, 6),
  'teaspoon': (1, 12),
  'tablespoon': (3, 30),
  'cup': (15, 350),
  'handful': (10, 100),
  'can': (100, 450),
  'pack': (5, 500),
  'some': (1, 500),
};

/// The units that are a volume, in ml.
const _millilitres = {'teaspoon': 5, 'tablespoon': 15, 'cup': 250};

/// How often the smaller unit goes into the larger one. By volume it is 3 and
/// 16.7; rounding and loosely filled cups need some room.
const _ratios = {
  ('tablespoon', 'teaspoon'): (2.5, 3.5),
  ('cup', 'tablespoon'): (14, 19.5),
};

/// Nothing in a kitchen is denser, in g per ml: honey and syrup have 1.4.
const _densest = 1.45;

/// The source of every liquid oil, so that all of them have the same spoons.
const _liquidOil = 'fdc:171413';

/// The weights written into docs/BUILD_PLAN.md and shown in its pictures.
const _agreed = {
  ('Q120000', 'tablespoon'): '13.5', // olive oil
  ('Q180000', 'tablespoon'): '13.5', // rapeseed oil
  ('Q180000', 'teaspoon'): '4.5',
  ('Q611000', 'tablespoon'): '14', // butter
  ('Q611000', 'teaspoon'): '5',
  ('Q611000', 'some'): '20',
  ('G480100', 'piece'): '80', // onion
  ('H742902', 'can'): '255', // kidney beans
  ('G560900', 'can'): '400', // tomatoes
  ('F503100', 'piece'): '120', // banana
};

const _columns =
    'code\tunit\tgrams\torigin\tsource_food\tportion\tportion_g\tholds\tnote';

class _Row {
  _Row(this.line, List<String> cells)
    : code = cells[0],
      unit = cells[1],
      grams = cells[2],
      origin = cells[3],
      source = cells.sublist(4, 8),
      note = cells[8];

  final String line, code, unit, grams, origin, note;

  /// The food, its portion, the grams of it, and how many it holds.
  final List<String> source;
}

/// Below 2 g to 0.1, below 10 g to 0.5, below 100 g to 1, from there on to 5.
/// A tablespoon of [liquidOil] is rounded to 0.5: no food has more calories.
String _rounded(double grams, {required bool liquidOil}) {
  final step = switch (grams) {
    < 2 => 0.1,
    < 10 => 0.5,
    < 20 when liquidOil => 0.5,
    < 100 => 1.0,
    _ => 5.0,
  };
  // The small extra keeps a half from being rounded down by binary noise.
  final value = (grams / step + 1e-9).round() * step;
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

void main() {
  final lines = [
    for (final line in File(
      'assets/foods/kitchen-weights.tsv',
    ).readAsStringSync().trimRight().split('\n'))
      if (!line.startsWith('#')) line,
  ];
  final rows = [for (final line in lines.skip(2)) _Row(line, line.split('\t'))];
  final foods = BasicFoods.parse(
    File('assets/foods/basic-foods.tsv').readAsStringSync(),
  );
  final unitsOf = <String, List<String>>{};
  for (final row in rows) {
    unitsOf.putIfAbsent(row.code, () => []).add(row.unit);
  }

  test('the file has its form and names the source', () {
    final head = lines.first.split('\t');
    expect(head.take(3), ['macromamba-kitchen-weights', '1', '563']);
    expect(head[3], contains('U.S. Department of Agriculture'));
    expect(head[3], contains('FoodData Central'));
    expect(lines[1], _columns);
    for (final line in lines.skip(2)) {
      expect(line.split('\t'), hasLength(9), reason: line);
      expect(line.split('\t'), everyElement(isNotEmpty), reason: line);
    }
  });

  test('at least 300 foods that exist have a unit and a "some"', () {
    expect(unitsOf.length, int.parse(lines.first.split('\t')[2]));
    expect(unitsOf.length, greaterThanOrEqualTo(300));
    unitsOf.forEach((code, units) {
      expect(foods[code], isNotNull, reason: code);
      expect(units.last, 'some', reason: code);
      expect(units.length, greaterThan(1), reason: '$code has only "some"');
    });
  });

  test('only known units, each once per food and in order', () {
    final order = _plausible.keys.toList();
    for (final row in rows) {
      expect(order, contains(row.unit), reason: row.line);
    }
    // Strictly rising, so there are no duplicates either.
    for (var i = 1; i < rows.length; i++) {
      final byCode = rows[i - 1].code.compareTo(rows[i].code);
      final byUnit = order
          .indexOf(rows[i - 1].unit)
          .compareTo(order.indexOf(rows[i].unit));
      expect(byCode != 0 ? byCode : byUnit, -1, reason: rows[i].line);
    }
  });

  test('every weight is a plain number above 0', () {
    for (final row in rows) {
      // No sign, no exponent, no "NaN" or "Infinity", which Dart would read.
      expect(row.grams, matches(r'^\d{1,4}(\.\d)?$'), reason: row.line);
      expect(double.parse(row.grams), greaterThan(0), reason: row.line);
    }
  });

  test('every weight names its origin and follows from it', () {
    for (final row in rows) {
      if (row.origin == 'own') {
        expect(row.source, everyElement('-'), reason: row.line);
        continue;
      }
      expect(row.origin, matches(r'^fdc:[1-9]\d+$'), reason: row.line);
      expect(row.unit, isNot('some'), reason: 'always our own: ${row.line}');
      expect(row.source, everyElement(isNot('-')), reason: row.line);
      final portion = double.parse(row.source[2]);
      final holds = double.parse(row.source[3]);
      final grams = portion / holds * (_millilitres[row.unit] ?? 1);
      expect(
        row.grams,
        _rounded(grams, liquidOil: row.origin == _liquidOil),
        reason: row.line,
      );
    }
  });

  test('a weight that is not plausible is confirmed by a note', () {
    final gramsOf = {
      for (final row in rows) (row.code, row.unit): double.parse(row.grams),
    };

    // The larger unit of a pair that does not fit carries the note.
    bool fitsSmallerUnits(_Row row) => _ratios.entries.every((entry) {
      final (larger, smaller) = entry.key;
      final (least, most) = entry.value;
      final part = gramsOf[(row.code, smaller)];
      if (row.unit != larger || part == null) return true;
      final ratio = double.parse(row.grams) / part;
      return ratio >= least && ratio <= most;
    });

    final confirmed = <String>[];
    for (final row in rows) {
      final (least, most) = _plausible[row.unit]!;
      final grams = double.parse(row.grams);
      final volume = _millilitres[row.unit];
      final plausible =
          grams >= least &&
          grams <= most &&
          (volume == null || grams / volume <= _densest) &&
          fitsSmallerUnits(row);
      if (!plausible) {
        expect(row.note, matches(r'^confirmed: .+'), reason: row.line);
        confirmed.add('${row.code} ${row.unit} ${row.grams} g, ${row.note}');
      } else {
        // A note that is no longer needed would hide the next mistake.
        expect(row.note, '-', reason: row.line);
      }
    }
    printOnFailure(confirmed.join('\n'));
    expect(confirmed, hasLength(35));
  });

  test('the agreed weights are in it', () {
    final grams = {for (final row in rows) (row.code, row.unit): row.grams};
    _agreed.forEach((key, value) => expect(grams[key], value, reason: '$key'));
  });

  test('all liquid oils have the same spoons, and no fat has a small one', () {
    for (final row in rows) {
      if (!row.code.startsWith('Q')) continue;
      final name = foods[row.code]!.originalName;
      final liquid = name.contains('öl') && row.code != 'Q550000'; // coconut
      final spoon = row.unit == 'tablespoon' || row.unit == 'teaspoon';
      expect(row.origin == _liquidOil, liquid && spoon, reason: row.line);
      // Too light a spoon of fat hides the most calories, so none is a guess.
      if (spoon) expect(row.origin, startsWith('fdc:'), reason: row.line);
      if (row.unit == 'tablespoon') {
        expect(double.parse(row.grams), inInclusiveRange(13, 15));
      }
    }
  });

  test('units fit the food', () {
    for (final code in ['E111100', 'E111132']) {
      expect(unitsOf[code], ['piece', 'some'], reason: 'eggs come in pieces');
    }
    unitsOf.forEach((code, units) {
      final name = foods[code]!.originalName;
      if (name.contains('öl') && code.startsWith('Q')) {
        expect(units, ['teaspoon', 'tablespoon', 'some'], reason: name);
      }
      if (units.contains('clove')) expect(code, 'G490100');
    });
  });
}
