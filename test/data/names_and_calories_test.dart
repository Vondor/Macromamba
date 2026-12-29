// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';

/// An everyday name on the wrong food gives a person wrong calories, and
/// nothing else would notice. The ranges are what such a food has in general,
/// and are narrow enough to tell it from the food it is easily mixed up with.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodCatalogue> catalogues;
  setUpAll(() async {
    catalogues = {
      for (final language in ['de', 'en', 'pl'])
        language: await openFoodCatalogue(language),
    };
  });

  double calories(BasicFood food) =>
      switch (food.per100Grams[Nutrient.calories]) {
        KnownAmount(:final value) => value,
        AtLeastAmount(:final value) => value,
        _ => fail("${food.code} has no calories"),
      };

  for (final (language, foods) in [
    (
      'en',
      {
        'skimmed milk': (30, 38),
        'semi-skimmed milk': (42, 50),
        'whole milk': (58, 70),
        'buttermilk': (30, 45),
        'evaporated milk': (110, 160),
        'condensed milk': (300, 340),
        'skimmed milk powder': (330, 380),
        'whole milk powder': (470, 520),
        'coffee cream': (110, 140),
        'cream': (290, 330),
        'heavy cream': (340, 380),
        'butter': (720, 760),
        'olive oil': (880, 900),
        'rice': (330, 370),
        'cooked rice': (100, 140),
        'pasta': (330, 370),
        'cooked pasta': (130, 170),
        'dry polenta': (320, 370),
        'cooked polenta': (70, 130),
        'oats': (340, 380),
        'oatmeal': (60, 150),
        'dried chickpeas': (300, 380),
        'tinned chickpeas': (110, 160),
        'dried kidney beans': (300, 350),
        'tinned kidney beans': (90, 140),
        'kidney beans': (90, 140),
        'chickpeas': (110, 160),
        'lentils': (80, 130),
        'white beans': (90, 140),
        'dried lentils': (300, 360),
        'crushed tomatoes': (15, 40),
        'lean ground beef': (110, 180),
        '2% milk': (42, 52),
        'whey': (20, 30),
        'pepper': (250, 330),
        'peppers': (20, 45),
        'paprika': (20, 45),
        'chicken breast': (95, 125),
        'chicken wings': (180, 230),
        'bacon': (250, 350),
        'lean bacon': (100, 150),
        'fatback': (680, 800),
        'lard': (880, 900),
        'pork belly': (280, 380),
        'pork loin': (100, 150),
        'pork escalope': (95, 125),
        'breaded pork schnitzel': (190, 260),
        'grapes': (55, 75),
        'raisins': (270, 320),
        'dried cranberries': (270, 340),
        'hot chocolate powder': (350, 410),
        'tuna in brine': (85, 115),
        'tuna in oil': (180, 230),
        'chicken stock': (0, 20),
        'chicken soup': (30, 80),
      },
    ),
    (
      'de',
      {
        'Schinkenspeck': (100, 150),
        'Bauchspeck': (250, 350),
        'Rückenspeck': (680, 800),
        'Hähnchenbrustfilet': (95, 125),
        'Magerquark': (60, 75),
        'Sahnequark': (140, 175),
        'Haferflocken': (340, 380),
        'Porridge': (60, 150),
        'Parmesankäse': (370, 430),
        'Streukäse': (300, 400),
        'Spirelli': (330, 370),
        'stückige Tomaten': (15, 40),
        'Molke': (20, 30),
        'Kidneybohnen': (90, 140),
        'Kichererbsen': (110, 160),
        'Linsen': (80, 130),
        'getrocknete Tortellini': (340, 390),
        'Trinkschokoladenpulver': (350, 410),
        'Hackbraten': (180, 240),
        'Leberkäse': (270, 320),
        'Wiener Schnitzel': (170, 230),
        'geräucherter Kochschinken': (95, 135),
        'Räucherschinken': (230, 330),
        'Kartoffeln': (70, 95),
        'Pommes frites': (200, 300),
        'Kartoffelchips': (500, 560),
      },
    ),
    (
      'pl',
      {
        'słonina': (680, 800),
        'fasola': (90, 140),
        'ciecierzyca': (110, 160),
        'soczewica': (80, 130),
        'sucha soczewica': (300, 360),
        'serwatka': (20, 30),
        'schab': (100, 150),
        'kotlet schabowy': (190, 260),
        'owsianka': (60, 150),
        'płatki owsiane': (340, 380),
        'twaróg chudy': (60, 100),
        'twaróg tłusty': (140, 190),
        'fasola w sosie pomidorowym': (75, 110),
        'pierś z kurczaka': (95, 125),
        'mąka tortowa': (330, 365),
        'śmietanka 30 %': (290, 330),
        'śmietanka 36 %': (340, 380),
      },
    ),
  ]) {
    test('the first food has the calories of its name, $language', () {
      for (final MapEntry(key: name, value: (least, most)) in foods.entries) {
        final food = catalogues[language]!.find(name).foods.first;
        expect(
          calories(food),
          inInclusiveRange(least, most),
          reason: '$name: ${food.originalName}',
        );
      }
    });
  }

  test('bacon never means pure back fat', () {
    for (final (language, text) in [
      ('en', 'bacon'),
      ('en', 'back bacon'),
      ('en', 'smoked bacon'),
      ('de', 'Schinkenspeck'),
      ('pl', 'boczek'),
      ('pl', 'bekon'),
    ]) {
      for (final food in catalogues[language]!.find(text, limit: 50).foods) {
        expect(calories(food), lessThan(500), reason: '$text: ${food.code}');
      }
    }
  });

  test('a name that only sounds right leads nowhere', () {
    // The food file has none of these. The right column is what they were, or
    // could be, taken for.
    for (final (language, text, wrong) in [
      ('pl', 'pierogi', 'X9A3080'),
      ('en', 'pierogi', 'X9A3080'),
      ('pl', 'kaszanka', 'W343400'),
      ('en', 'black pudding', 'W343400'),
      ('pl', 'fasolka po bretońsku', 'H900900'),
      ('en', 'double cream', 'M173800'),
      ('en', 'squid', 'T020100'),
      ('pl', 'kalmary', 'T020100'),
      ('pl', 'uszka', 'E609200'),
      ('en', 'meatloaf', 'W256100'),
      ('pl', 'pieczeń rzymska', 'W256100'),
      ('pl', 'kotlet schabowy', 'U541100'),
      ('en', 'chicken breast with skin', 'V416100'),
      ('de', 'Hähnchenbrustfilet mit Haut', 'V416100'),
    ]) {
      final found = catalogues[language]!.find(text, limit: 50).foods;
      expect(
        found.map((food) => food.code),
        isNot(contains(wrong)),
        reason: text,
      );
    }
  });

  test('a name says if the food is dried, powder or breaded', () {
    for (final (code, de, en, pl) in [
      ('F414400', 'gezuckert', 'sweetened', 'słodzona'),
      ('S740000', 'pulver', 'powder', 'proszku'),
      ('E609200', 'getrocknet', 'dried', 'suszone'),
      ('F504400', 'getrocknet', 'dried', 'suszone'),
      ('H725100', 'getrocknet', 'dried', 'sucha'),
      ('H742100', 'getrocknet', 'dried', 'sucha'),
      ('Y332132', 'paniert', 'breaded', 'kotlet schabowy'),
    ]) {
      for (final (language, sign) in [('de', de), ('en', en), ('pl', pl)]) {
        final foods = catalogues[language]!;
        expect(
          foods.nameOf(foods.foods[code]!).toLowerCase(),
          contains(sign),
          reason: '$code $language',
        );
      }
    }
  });
}
