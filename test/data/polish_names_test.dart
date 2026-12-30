// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/everyday_names.dart';
import 'package:macromamba/data/polish_names.dart';

/// Checks the translated names of the food file. What a rule finds is listed
/// with its code, the original name and the Polish one. docs/FOOD_DATA.md,
/// "Polish names", says how the names are made.
void main() {
  String read(String name) => File('assets/foods/$name.tsv').readAsStringSync();
  final text = read('polish-names');
  final names = PolishNames.parse(text);
  final foods = BasicFoods.parse(read('basic-foods'));
  final everyday = EverydayNames.parse(read('everyday-names'));

  /// What the rules below find in these names.
  void expectNothing(List<String> found) =>
      expect(found, isEmpty, reason: '\n${found.join('\n')}\n');

  test('every food has a Polish name, and every name its food', () {
    // Empty names, double codes and a wrong count are refused by parse().
    expect(names.codes, [for (final food in foods.all) food.code]);
  });

  test('no name is a copy of the original, unless the word is the same', () {
    expectNothing(copies(foods, names.of));
    // The list has no word that is not needed.
    for (final word in _sameWords) {
      expect(foods.all.map((food) => food.originalName), contains(word));
    }
  });

  test('no two foods share a name', () {
    // The originals all differ, and what differs may matter (raw, cooked, fat),
    // so not one double is allowed.
    expectNothing(doubles(foods, names.of));
  });

  test('no two foods are shown under one name', () {
    String shown(String code) {
      final own = everyday.of(code, 'pl');
      return own.isEmpty ? names.of(code)! : own.first;
    }

    expectNothing(doubles(foods, shown));
  });

  test('a name says what matters for the calories, with its numbers', () {
    expectNothing(lost(foods, names.of));
  });

  test('names are written alike', () {
    for (final code in names.codes) {
      final name = names.of(code)!;
      expect(name, matches(RegExp('^[A-ZŁŚŻĆŹÓ]')), reason: code);
      expect(
        name,
        isNot(matches(RegExp(r'  |[\r"]| [,;)]|\( |;[^ ]|,[^ \d]|[,; ]$'))),
        reason: code,
      );
      expect(
        '('.allMatches(name).length,
        ')'.allMatches(name).length,
        reason: '$code $name',
      );
    }
    expect(text.endsWith('\n'), isTrue);
  });

  test('the file says that the names are our change to the data', () {
    final comments = text.split('\n').takeWhile((line) => line[0] == '#');
    final said = comments.map((line) => line.substring(1).trim()).join(' ');
    expect(said, contains('2025 Max Rubner-Institut'));
    expect(said, contains('CC-BY-4.0'));
    expect(said, contains('our own change to the data'));
    expect(said, contains('Software'));
  });

  group('the rules find', () {
    final onion = foods['G480100']!.code;
    String? Function(String) changed(Map<String, String> other) =>
        (code) => other[code] ?? names.of(code);

    test('a copy', () {
      final found = copies(foods, changed({onion: 'speisezwiebel roh'}));
      expect(found.single, startsWith(onion));
    });
    test('a double', () {
      // The boiled onion.
      final found = doubles(foods, changed({onion: names.of('G480132')!}));
      expect(found.single, allOf(contains(onion), contains('G480132')));
    });
    for (final (what, code, wrong) in [
      ('a lost "raw"', 'G480100', 'Cebula'),
      ('a "cooked" that is raw', 'G480132', 'Cebula surowa'),
      ('a lost "without skin"', 'V4A6100', 'Pierś z kurczaka, surowa'),
      ('a wrong fat content', 'M111300', 'Mleko pełne świeże, 1,5 % tłuszczu'),
      ('a lost "dried"', 'G560400', 'Pomidor surowy'),
    ]) {
      test(what, () {
        final found = lost(foods, changed({code: wrong}));
        expect(found, hasLength(1));
        expect(found.single, startsWith(code));
      });
    }
  });

  group('refused:', () {
    const head = 'macromamba-polish-names\t1\t';
    for (final (what, wrong) in [
      ('an empty file', ''),
      ('another file', 'something\t1\t0\ncode\tpl\n'),
      ('another version', 'macromamba-polish-names\t2\t0\ncode\tpl\n'),
      ('another language', '${head}0\ncode\tde\n'),
      ('a wrong count', '${head}2\ncode\tpl\nA1\tJajko\n'),
      ('a missing name', '${head}1\ncode\tpl\nA1\n'),
      ('an empty name', '${head}1\ncode\tpl\nA1\t\n'),
      ('a blank at the edge', '${head}1\ncode\tpl\nA1\tJajko \n'),
      ('a food twice', '${head}2\ncode\tpl\nA1\tJajko\nA1\tJajo\n'),
      ('a wrong order', '${head}2\ncode\tpl\nA2\tJajko\nA1\tOlej\n'),
    ]) {
      test(what, () {
        expect(() => PolishNames.parse(wrong), throwsFormatException);
      });
    }
  });
}

typedef NameOf = String? Function(String code);

/// Original names that are Polish words too.
const _sameWords = {
  'Arrak',
  'Calvados',
  'Cheeseburger',
  'Corned Beef',
  'Gin',
  'Hamburger',
  'Hot Dog',
  'Paella',
  'Salami',
  'Salami Ia',
  'Tofu',
};

List<String> copies(BasicFoods foods, NameOf nameOf) => [
  for (final food in foods.all)
    if (nameOf(food.code)!.toLowerCase() == food.originalName.toLowerCase() &&
        !_sameWords.contains(food.originalName))
      '${food.code} ${food.originalName}',
];

/// Names with the same words, in whatever order.
List<String> doubles(BasicFoods foods, NameOf nameOf) {
  final word = RegExp(r'[\p{L}\d]+', unicode: true);
  final first = <String, BasicFood>{};
  return [
    for (final food in foods.all)
      if (first.putIfAbsent(
            ([
              for (final match in word.allMatches(
                nameOf(food.code)!.toLowerCase(),
              ))
                match[0]!,
            ]..sort()).join(' '),
            () => food,
          )
          case final other when other != food)
        '${nameOf(food.code)}: ${other.code} ${other.originalName}, '
            '${food.code} ${food.originalName}',
  ];
}

/// What the German name says and the Polish one has to say as well. Where
/// a word has another meaning in a name, it is left out on the left side.
final _signs = [
  for (final (german, polish) in const [
    // Raw and cooked.
    (r'\broh\b(?! gerührt)', 'surow|surówk|śwież'),
    ('gekocht', 'gotowan|parzon|na miękko|w mundurkach'),
    ('gebraten', 'smażon|pieczon|sauté|jajecznica|omlet|sadzon'),
    ('gedünstet|geschmort', 'duszon'),
    ('gedämpft', 'na parze'),
    // With or without water.
    ('getrocknet', 'suszon|such'),
    ('[Pp]ulver', 'prosz'),
    ('tiefgefroren', 'mrożon'),
    ('Konserve', 'pusz'),
    ('abgetropft', 'odsączon'),
    // Fat.
    ('ohne Haut', 'bez skóry'),
    ('mit Haut', 'ze skór'),
    ('ohne Fett', 'bez tłuszczu'),
    ('fettreduziert', 'obniżon|zmniejszon'),
    ('entrahmt', 'odtłuszcz|półtłust'),
    (r'\bpaniert', 'panier'),
    // Sugar, salt and alcohol.
    ('ungesüßt|ungezuckert', 'niesłodz|bez cukru'),
    (r'\b(gesüßt|gezuckert)', '(?<!nie)słod[zk]|cukr'),
    ('alkoholfrei', 'bezalkohol'),
    ('ungesalzen|ohne Salz', 'niesol|bez soli'),
  ])
    (RegExp(german), RegExp(polish, caseSensitive: false)),
];

final _numbers = RegExp(r'\d+(,\d+)?');

/// Numbers that are not in both names, with the reason.
const _otherNumbers = {
  // Nut butters: the English name says that they are nothing but nuts, and so
  // does the Polish one.
  'F960800', 'H110800', 'H130800', 'H212800', //
  // "Dreiviertelfett" is 3/4.
  'Q4A1000',
  // "1/1 trocken" is a word of the trade for a dried fish.
  'T800100',
};

List<String> lost(BasicFoods foods, NameOf nameOf) {
  // One original has a point: "3.5 % Fett".
  String numbers(String name) => ([
    for (final match in _numbers.allMatches(name.replaceAll('3.5', '3,5')))
      match[0]!,
  ]..sort()).join(' ');
  return [
    for (final food in foods.all)
      if ((food.originalName, nameOf(food.code)!) case (final de, final pl))
        if ([
              for (final (german, polish) in _signs)
                if (german.firstMatch(de) case final sign?)
                  if (!polish.hasMatch(pl)) sign[0],
              if (numbers(de) != numbers(pl) &&
                  !_otherNumbers.contains(food.code))
                'numbers',
            ]
            case final signs when signs.isNotEmpty)
          '${food.code} $de: $pl (${signs.join(', ')})',
  ];
}
