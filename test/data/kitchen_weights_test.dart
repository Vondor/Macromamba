// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// Checks the list of kitchen weights itself. The app reads only what it needs
// of it, so the few lines that take all of it apart are here. How the app reads
// it is in kitchen_weights_file_test.dart.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

/// The units, in the order they have in the file, and what is plausible for
/// one of them, in grams. What lies outside needs a note "confirmed: ...".
const _plausible = <String, (double, double)>{
  'piece': (1, 400),
  'slice': (5, 60),
  'clove': (2, 6),
  'teaspoon': (1, 12),
  'tablespoon': (3, 30),
  'cup': (15, 350),
  'can': (100, 450),
  'pack': (5, 500),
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
  ('G480100', 'piece'): '80', // onion
  ('H742902', 'can'): '255', // kidney beans
  ('G560900', 'can'): '400', // tomatoes
  ('F503100', 'piece'): '120', // banana
};

/// The foods that most meals are made of, and the unit their page opens with.
const _opensWith = {
  KitchenUnit.piece:
      // Onion, tomato, peppers, carrot, courgette, cucumber, potatoes,
      // mushroom, egg, apple, banana, lemon, orange, avocado, roll, tortilla,
      // mozzarella, chicken breast, salmon, sausage, stock cube, chocolate.
      'G480100 G561100 G543100 G620100 G582100 G520100 K110100 K120100 '
      'K701100 E111100 F110100 F503100 F601100 F603100 F502100 B511000 '
      'B783012 M032100 V416100 T410100 W211200 R810000 S500000',
  KitchenUnit.clove: 'G490100',
  KitchenUnit.slice:
      // Bread, toast, gouda, emmental, salami, cooked ham, bacon.
      'B311000 B314000 M402600 M304600 W140000 W424000 W411300',
  KitchenUnit.can:
      // Tomatoes, sweetcorn, kidney beans, chickpeas, coconut milk, tuna.
      'G560900 G570902 H742902 H720902 H154000 T121902',
  KitchenUnit.pack:
      // Minced meat, goulash, feta, tofu.
      'U010100 U020100 U050100 U151100 M012200 H861000',
  KitchenUnit.cup:
      // Rice, pasta, lentils, oats, milk, cream, yoghurt, quark, passata,
      // stock, frozen peas, almonds, spinach.
      'C352000 E401000 H725100 C133000 M111300 M173800 M141300 M713100 '
      'R161200 X416243 G760200 H210100 G211100',
  KitchenUnit.tablespoon:
      // Oils, butter, margarine, flour, wholemeal flour, sugar, honey, jam,
      // tomato paste, mustard, ketchup, soy sauce, vinegar, parmesan, crème
      // fraîche, sour cream, breadcrumbs, raisins, sunflower seeds, parsley.
      'Q120000 Q180000 Q320000 Q611000 Q400000 C214100 C211000 S111000 '
      'S120000 S132000 R160000 R132000 R141100 R143000 R121000 M306400 '
      'M176800 M172500 B821000 F840100 H430100 G250100',
  KitchenUnit.teaspoon: 'R111000 R258100 R421100',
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
      note = cells[8],
      _notes = cells[8].split('; ');

  final String line, code, unit, grams, origin, note;

  final List<String> _notes;

  /// Why a weight that is not plausible is right all the same.
  String? get confirmed =>
      _notes.where((it) => it.startsWith('confirmed: ')).firstOrNull;
  bool get isFirst => _notes.contains('first');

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
    expect(head.take(3), ['macromamba-kitchen-weights', '1', '556']);
    expect(head[3], contains('U.S. Department of Agriculture'));
    expect(head[3], contains('FoodData Central'));
    expect(lines[1], _columns);
    for (final line in lines.skip(2)) {
      expect(line.split('\t'), hasLength(9), reason: line);
      expect(line.split('\t'), everyElement(isNotEmpty), reason: line);
    }
  });

  test('at least 300 foods that exist have a unit', () {
    expect(unitsOf.length, int.parse(lines.first.split('\t')[2]));
    expect(unitsOf.length, greaterThanOrEqualTo(300));
    for (final code in unitsOf.keys) {
      expect(foods[code], isNotNull, reason: code);
    }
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
        expect(row.confirmed, matches(r'^confirmed: .+'), reason: row.line);
        confirmed.add(
          '${row.code} ${row.unit} ${row.grams} g, ${row.confirmed}',
        );
      } else {
        // A note that is no longer needed would hide the next mistake.
        expect(row.confirmed, isNull, reason: row.line);
      }
    }
    printOnFailure(confirmed.join('\n'));
    expect(confirmed, hasLength(34));
  });

  test('a mark for the opening unit says something the order does not', () {
    for (final row in rows.where((it) => it.isFirst)) {
      final units = unitsOf[row.code]!.map((it) => KitchenUnit.named(it)!);
      expect(
        KitchenUnit.likeliest(units)!.name,
        isNot(row.unit),
        reason: row.line,
      );
    }
  });

  test('ordinary foods open with what a home cook takes one of', () {
    final weights = KitchenWeights.parse(
      File('assets/foods/kitchen-weights.tsv').readAsStringSync(),
    );
    // Gone through by hand, food by food.
    _opensWith.forEach((unit, codes) {
      for (final code in codes.split(' ')) {
        final units = weights.of(code).keys;
        expect(units, isNotEmpty, reason: code);
        expect(
          weights.firstOf(code) ?? KitchenUnit.likeliest(units),
          unit,
          reason: '$code ${foods[code]?.originalName}',
        );
      }
    });
  });

  test('a small flatbread and a large one are told apart', () {
    final weights = KitchenWeights.parse(
      File('assets/foods/kitchen-weights.tsv').readAsStringSync(),
    ).of('B782100');
    expect(weights[KitchenUnit.piece]!.grams, 80);
    expect(weights[KitchenUnit.piece]!.size, [SizeNote.likePita]);
    expect(weights[KitchenUnit.pack]!.grams, 400);
    expect(weights[KitchenUnit.pack]!.size, [SizeNote.largeLoaf]);
    expect(weights.values.map((it) => it.isFromSource), everyElement(isFalse));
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
      expect(unitsOf[code], ['piece'], reason: 'eggs come in pieces');
    }
    unitsOf.forEach((code, units) {
      final name = foods[code]!.originalName;
      if (name.contains('öl') && code.startsWith('Q')) {
        expect(units, ['teaspoon', 'tablespoon'], reason: name);
      }
      if (units.contains('clove')) expect(code, 'G490100');
    });
  });
}
