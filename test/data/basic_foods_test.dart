// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import 'store_helper.dart';

const unknown = Amount.unknown();
const traces = Amount.traces();

/// Counted in the original file with another program than the one that made the
/// food file: how often there is no value, how often a 0 hides an unknown part,
/// and how often traces are marked or hidden by a 0. See
/// docs/FOOD_DATA.md, "Totals that hide a gap".
const counts = {
  'ENERCC': (0, 4, 0),
  'PROT625': (0, 0, 23),
  'FAT': (3, 0, 25),
  'CHO': (0, 56, 43),
  'SUGAR': (0, 69, 50),
  'FASAT': (23, 47, 6),
  'FIBT': (14, 0, 39),
  'NACL': (0, 26, 7),
  'ALC': (65, 0, 111),
  'VITA': (6, 545, 126),
  'VITD': (136, 213, 72),
  'VITE': (152, 0, 30),
  'VITK': (373, 227, 53),
  'THIA': (31, 0, 43),
  'RIBF': (23, 0, 61),
  'NIAEQ': (9, 15, 30),
  'PANTAC': (98, 0, 32),
  'VITB6': (49, 0, 70),
  'BIOT': (466, 0, 54),
  'FOL': (4, 253, 27),
  'VITB12': (95, 0, 115),
  'VITC': (164, 0, 256),
  'K': (16, 0, 3),
  'CA': (14, 0, 5),
  'MG': (18, 0, 9),
  'P': (27, 0, 2),
  'FE': (22, 0, 5),
  'ZN': (59, 0, 0),
  'ID': (852, 0, 60),
};

/// Counted in the same way: how often a total above 0 lacks a part that is too
/// much to pass over.
const atLeast = {
  'ENERCC': 184,
  'CHO': 143,
  'SUGAR': 42,
  'FASAT': 22,
  'NIAEQ': 72,
};

/// A made-up food file.
String madeUp(
  List<String> rows, {
  int? count,
  String head = 'code\tname:de\tname:en\tENERCC[kcal]\tFE[mg]',
}) =>
    '# made up\nmacromamba-foods\t1\t${count ?? rows.length}\tExample source\n'
    '$head\n${rows.join('\n')}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late BasicFoods foods;
  setUpAll(() async => foods = await openBasicFoods());

  group('the shipped foods', () {
    test('are all there, each with a German and an English name', () {
      final leftOut = File('tools/foods/left-out.txt')
          .readAsLinesSync()
          .where((line) => line.isNotEmpty && !line.startsWith('#'));
      // 7,140 rows in the original (docs/FOOD_DATA.md).
      expect(foods.all.length, 7140 - leftOut.length);
      for (final food in foods.all) {
        for (final name in [food.nameIn('de'), food.nameIn('en')]) {
          expect(name, isNotEmpty);
          expect(name, name.trim());
        }
      }
      expect(foods.source, startsWith('Max Rubner-Institut (2025): '));
    });

    test('have the nutrients of the one list, in its order', () {
      // A shorter food file is allowed, so change this line together with it.
      expect(foods.nutrients, Nutrient.all);
      expect(Nutrient.all.map((n) => n.code), counts.keys);
      expect(Nutrient.all.toSet(), hasLength(Nutrient.all.length));
    });

    test('match the ten foods checked by hand', () {
      // docs/FOOD_DATA.md: kcal, protein, fat, carbohydrates.
      const checked = {
        'C133000': ('Hafer Flocken', 'Oat flakes', 348, 13.22, 6.65, 53.3),
        'C352000': (
          'Reis poliert, roh',
          'White rice raw',
          351,
          7.931,
          0.62,
          77.1,
        ),
        'E111100': ('Hühnerei roh', 'Chicken egg raw', 135, 13.175, 9, 0.34),
        'F110100': ('Apfel roh', 'Apple raw', 58, 0.424, 0.5, 11.7),
        'F503100': ('Banane roh', 'Banana raw', 79, 1.319, 0.4, 15.89),
        'H725100': ('Linse reif', 'Lentil mature', 323, 23.357, 1.7, 44.8),
        'M111300': (
          'Vollmilch frisch, 3,5 % Fett, pasteurisiert',
          'Whole milk, fresh, 3.5 % fat, pasteurised',
          62,
          3.55,
          3.49,
          4.03,
        ),
        'Q120000': ('Olivenöl', 'Olive oil', 899, 0, 99.9, 0),
        'T410100': ('Lachs roh', 'Salmon raw', 180, 19.9, 11.2, 0),
        'V4A6100': (
          'Hähnchen Brust, ohne Haut, roh',
          'Chicken breast, without skin, raw',
          109,
          21.81,
          2.42,
          0,
        ),
      };
      expect(checked, hasLength(10));
      for (final MapEntry(key: code, value: food) in checked.entries) {
        final (de, en, kcal, protein, fat, carbohydrates) = food;
        final found = foods[code]!;
        expect((found.nameIn('de'), found.nameIn('en')), (de, en));
        final values = found.per100Grams;
        for (final (nutrient, value) in [
          (Nutrient.calories, kcal),
          (Nutrient.protein, protein),
          (Nutrient.fat, fat),
          (Nutrient.carbohydrates, carbohydrates),
        ]) {
          expect(
            values[nutrient],
            Amount.known(value.toDouble()),
            reason: '$code $nutrient',
          );
        }
      }
    });

    test('match 50 random foods of the original, value by value', () {
      final lines = File('test/data/basic_foods_sample.tsv')
          .readAsLinesSync()
          .where((line) => !line.startsWith('#'))
          .map((line) => line.split('\t'))
          .toList();
      final head = lines.removeAt(0);
      expect(lines, hasLength(50));
      expect(head.skip(3), Nutrient.all.map((n) => n.code));
      final marked = <String, List<String>>{};
      for (final [code, de, en, ...values] in lines) {
        final food = foods[code]!;
        // Three names of the original have a space too many.
        expect((food.originalName, food.nameIn('en')), (de.trim(), en.trim()));
        for (final (i, nutrient) in Nutrient.all.indexed) {
          final found = food.per100Grams[nutrient];
          final expected = switch (values[i]) {
            '-' || '' => unknown,
            'TR' || '<LOD' || '<LOQ' || '<LOD or <LOQ' => traces,
            // The 15 digits that a spreadsheet shows; vitamin B6 from µg to mg.
            final number => Amount.known(
              double.parse(
                double.parse(number).toStringAsPrecision(15) +
                    (nutrient == Nutrient.vitaminB6 ? 'e-3' : ''),
              ),
            ),
          };
          if (found == expected) continue;
          // Only a 0 may differ, and "at least" keeps the number.
          expect(
            expected == Amount.known(0) ||
                found is AtLeastAmount &&
                    found.value == double.parse(values[i]),
            isTrue,
            reason: '$code $nutrient: $found, not $expected',
          );
          (marked['${nutrient.code} $found'] ??= []).add(code);
        }
      }
      expect(marked, sampleMarks);
    });

    test('have as many unknown values and traces as the original', () {
      for (final nutrient in Nutrient.all) {
        final amounts = [for (final f in foods.all) f.per100Grams[nutrient]];
        final (inSource, hiddenByZero, inTraces) = counts[nutrient.code]!;
        expect(
          (
            amounts.whereType<UnknownAmount>().length,
            amounts.whereType<TracesAmount>().length,
            amounts.whereType<AtLeastAmount>().length,
          ),
          (inSource + hiddenByZero, inTraces, atLeast[nutrient.code] ?? 0),
          reason: nutrient.code,
        );
      }
    });

    test('are read as they stand in the file, every value of every food', () {
      final lines = File('assets/foods/basic-foods.tsv')
          .readAsLinesSync()
          .where((line) => !line.startsWith('#'))
          .map((line) => line.split('\t'))
          .toList();
      expect(lines[0][2], '${foods.all.length}');
      expect(lines.length - 2, foods.all.length);
      var read = 0;
      for (final [code, _, _, ...values] in lines.skip(2)) {
        final amounts = foods[code]!.per100Grams;
        for (final (i, nutrient) in Nutrient.all.indexed) {
          final text = values[i];
          final expected = switch (text) {
            '-' => unknown,
            'tr' => traces,
            _ when text.startsWith('>=') => Amount.atLeast(
              double.parse(text.substring(2)),
            ),
            _ => Amount.known(double.parse(text)),
          };
          if (amounts[nutrient] != expected) {
            fail('$code $nutrient: ${amounts[nutrient]}, not $text');
          }
          // "At least 0" says nothing; the tool writes unknown instead.
          expect(expected, isNot(Amount.atLeast(0)));
          read++;
        }
      }
      expect(read, 7140 * 29);
    });

    test('mark what a gap in the original hides', () {
      Amount of(String code, Nutrient nutrient) =>
          foods[code]!.per100Grams[nutrient];
      // Topinambur: sodium and starch unknown.
      expect(of('K430100', Nutrient.salt), unknown);
      expect(of('K430100', Nutrient.carbohydrates), isA<AtLeastAmount>());
      // Rocket: starch unknown, 0 carbohydrates in the original.
      expect(of('G130100', Nutrient.carbohydrates), unknown);
      expect(of('G130100', Nutrient.calories), Amount.atLeast(21));
      // Vodka: all sugars unknown. Chestnut: glucose and fructose unknown.
      expect(of('P712000', Nutrient.carbohydrates), unknown);
      expect(of('P712000', Nutrient.calories), Amount.atLeast(225));
      expect(of('H230100', Nutrient.sugar), Amount.atLeast(13.9));
      expect(of('H230100', Nutrient.carbohydrates), Amount.atLeast(41.2));
      expect(of('H230100', Nutrient.calories), Amount.atLeast(210));
      // Appenzeller: tryptophan unknown. Pumpkin seed: niacin itself unknown.
      expect(of('M301300', Nutrient.niacin), Amount.atLeast(0.1));
      expect(of('H310100', Nutrient.niacin), Amount.atLeast(8.167));
      // Soya flour: stearic acid unknown.
      expect(of('H764400', Nutrient.saturatedFat), Amount.atLeast(2.53));
      // Feta: only galactose unknown. Maize starch too, with a number.
      expect(of('M012200', Nutrient.sugar), unknown);
      expect(of('M012200', Nutrient.carbohydrates), unknown);
      expect(of('M012200', Nutrient.calories), Amount.known(284));
      expect(of('C446000', Nutrient.sugar), unknown);
      expect(of('C446000', Nutrient.carbohydrates), Amount.known(85.9));
      // Coated peanuts: a little carotene, 0 vitamin A in the original.
      expect(of('H810100', Nutrient.vitaminA), traces);
      // Cod: vitamin D3 unknown. Broad beans: vitamin K1 unknown.
      expect(of('T204172', Nutrient.vitaminD), unknown);
      expect(of('H750100', Nutrient.vitaminK), unknown);
      // Emmental: sugars and starch below what can be detected.
      expect(of('M304600', Nutrient.sugar), traces);
      expect(of('M304600', Nutrient.carbohydrates), traces);
      // A true 0 stays one.
      expect(of('Q120000', Nutrient.sugar), Amount.known(0));
    });

    test('are the same ones for every caller', () async {
      expect(identical(await openBasicFoods(), foods), isTrue);
    });
  });

  group('a food file', () {
    test('with fewer or other names and nutrients needs no other code', () {
      final file = BasicFoods.parse(
        madeUp([
          'X000001\tButter\tmasło\t0.8',
          'X000002\tÖl\tolej\t-',
        ], head: 'code\tname:de\tname:pl\tFE[mg]'),
      );
      expect(file.nutrients, [Nutrient.iron]);
      final butter = file['X000001']!;
      expect(butter.nameIn('pl'), 'masło');
      expect(butter.nameIn('en'), 'Butter');
      expect(butter.per100Grams[Nutrient.iron], Amount.known(0.8));
      expect(butter.per100Grams[Nutrient.calories], unknown);
      expect(file['X000003'], isNull);
    });

    test('is refused if anything in it is not as it should be', () {
      const good = 'X000001\tButter\tButter\t741\t0.1';
      expect(BasicFoods.parse(madeUp([good])).all, hasLength(1));
      for (final text in [
        '',
        '# only a comment',
        'macromamba-foods\t2\t0\tExample source\ncode\tname:de',
        // Without the number of foods, or with another one.
        'macromamba-foods\t1\tExample source\ncode\tname:de',
        madeUp([good], count: 2),
        madeUp([good], count: 0),
        madeUp([good, good]),
        madeUp(['$good\t1']),
        madeUp(['X000001\tButter\tButter\t741']),
        madeUp(['X000001\t\tButter\t741\t0.1']),
        madeUp(['X000001\tButter\tButter\t741\t']),
        // A wrong unit, an unknown nutrient, one twice, no German name.
        madeUp([good], head: 'code\tname:de\tname:en\tENERCC[kcal]\tFE[ug]'),
        madeUp([good], head: 'code\tname:de\tname:en\tENERCC[kcal]\tXX[mg]'),
        madeUp([good], head: 'code\tname:de\tname:en\tFE[mg]\tFE[mg]'),
        madeUp([good], head: 'code\tname:pl\tname:en\tENERCC[kcal]\tFE[mg]'),
      ]) {
        expect(
          () => BasicFoods.parse(text),
          throwsFormatException,
          reason: text,
        );
      }
      for (final value in ['-1', 'TR', '1e3', '1,5', '>=', 'NaN', '> 1']) {
        final food = BasicFoods.parse(
          madeUp(['X000001\tButter\tButter\t$value\t0.1']),
        ).all.single;
        expect(() => food.per100Grams, throwsFormatException, reason: value);
      }
    });
  });

  test('a new food file changes no saved recipe', () async {
    final folder = Directory.systemTemp.createTempSync('mm-new-foods');
    addTearDown(() => folder.deleteSync(recursive: true));
    final old = BasicFoods.parse(
      madeUp(['X000001\tButter\tButter\t741\t-', 'X000002\tÖl\tOil\t884\ttr']),
    );
    final butter = old['X000001']!;

    var db = await openStore(folder);
    await db.write((change) async {
      final recipe = await change.insert(SyncedTable.recipe, {
        'kind': 'saved',
        'name': 'Example cake',
        'portions': 4,
      });
      await change.insert(SyncedTable.recipeIngredient, {
        'recipe_id': recipe,
        'position': 0,
        'food_source': 'basic',
        'food_key': butter.code,
        'food_name': butter.nameIn('en'),
        'nutrients': encodeAmounts(butter.per100Grams),
        'amount': 200,
        'unit': 'g',
        'grams': 200,
      });
    });
    const query =
        'SELECT * FROM recipe_ingredient JOIN recipe ON recipe_id = recipe.id';
    final before = await db.select(query);
    await db.close();

    // The next version of the app: butter has other values and another name.
    final next = BasicFoods.parse(
      madeUp(['X000001\tButter, mild\tButter, mild\t700\t0.2']),
    );
    expect(next['X000001']!.per100Grams[Nutrient.calories], Amount.known(700));
    db = await openStore(folder);
    addTearDown(db.close);
    final after = await db.select(query);
    expect(after, before);
    expect(after.single['food_name'], 'Butter');
    final values = decodeAmounts(after.single['nutrients']! as String);
    expect(values[Nutrient.calories], Amount.known(741));
    expect(values[Nutrient.iron], unknown);
  });

  test('amounts come back from the store as they were', () {
    final values = Nutrients({
      Nutrient.salt: Amount.known(0),
      Nutrient.protein: Amount.known(0.7),
      Nutrient.carbohydrates: Amount.atLeast(3.2),
      Nutrient.vitaminD: traces,
      Nutrient.iron: unknown,
    });
    final text = encodeAmounts(values);
    expect(
      text,
      '{"NACL":0.0,"PROT625":0.7,"CHO":{"at_least":3.2},"VITD":"traces","FE":null}',
    );
    final back = decodeAmounts(text);
    for (final nutrient in Nutrient.all) {
      expect(back[nutrient], values[nutrient]);
    }
    expect(decodeAmounts('{"LATER":1}').nutrients, isEmpty);
  });
}

/// The totals in the sample that are not as in the original, and in which
/// foods, by the rules of docs/FOOD_DATA.md. Found in the original file by what
/// it says about the parts of each total.
const sampleMarks = {
  'VITA unknown': ['C241100', 'C492082', 'N003000', 'N4A1000'],
  'VITK traces': ['C515400'],
  'VITK unknown': ['K707100', 'P219000'],
  'ENERCC atLeast(36.0)': ['K707100'],
  'CHO atLeast(2.9)': ['K707100'],
  'FOL unknown': ['Q440000'],
  'NIAEQ traces': ['Q440000'],
  'VITD traces': ['R132000'],
  'VITD unknown': ['U871162', 'U882242', 'U891172'],
};
