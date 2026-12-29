// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';

/// How foods are found, tried with the foods and names of the app. The words
/// are the coder's own.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodCatalogue> catalogues;
  setUpAll(() async {
    catalogues = {
      for (final language in ['de', 'en', 'pl'])
        language: await openFoodCatalogue(language),
    };
  });

  List<String> find(String language, String text, {int limit = 3}) {
    final foods = catalogues[language]!;
    return [
      for (final food in foods.find(text, limit: limit).foods)
        foods.nameOf(food),
    ];
  }

  test('"butt" finds butter first, then its relatives', () {
    final foods = catalogues['en']!;
    final all = foods.find('butt', limit: 7140).foods;
    final names = [for (final food in all) foods.nameOf(food)];
    expect(names.first, 'Butter');
    expect(names, containsAll(<String>['Buttermilk', 'Butter biscuits']));
    expect(find('de', 'butt').first, 'Butter');
  });

  test('an onion is found in the plural and with a typing mistake', () {
    for (final text in [
      'zwiebel',
      'Zwiebeln',
      'zwibel',
      'ZWIEBEL',
      ' zwiebel ',
    ]) {
      expect(find('de', text).first, 'Zwiebel', reason: text);
    }
  });

  for (final (language, texts) in [
    ('de', ['Käse', 'kaese', 'kase', 'KÄSE']),
    ('de', ['Weißkohl', 'weisskohl', 'weiskohl']),
    ('pl', ['śmietana', 'smietana', 'Śmietana']),
    ('pl', ['żółty ser', 'zolty ser']),
    ('en', ['crème fraîche', 'creme fraiche']),
  ]) {
    test('${texts.join(', ')} find the same', () {
      final foods = catalogues[language]!;
      final found = {
        for (final text in texts)
          foods.find(text).foods.map((food) => food.code).join(' '),
      };
      expect(found, hasLength(1));
      expect(found.single, isNotEmpty);
    });
  }

  for (final (language, words) in [
    (
      'de',
      {
        'Ei': 'Ei',
        'eier': 'Ei',
        'hackfleisch': 'Hackfleisch',
        'Hack': 'Hackfleisch',
        'Hähn': 'Hähnchen',
        'kartoffel': 'Kartoffeln',
        'tomaten': 'Tomate',
        'quark': 'Quark',
        'schmand': 'Schmand',
        'öl': 'Rapsöl',
        'möhren': 'Möhre',
        'karotte': 'Möhre',
        'reis': 'Reis',
        'nudeln': 'Nudeln',
        'Mehl': 'Mehl',
        'zuchini': 'Zucchini',
        'brokoli': 'Brokkoli',
        'saure sahne': 'Saure Sahne',
      },
    ),
    (
      'en',
      {
        'egg': 'Egg',
        'eggs': 'Egg',
        'mince': 'Minced beef',
        'chicken breast': 'Chicken breast',
        'chick': 'Chicken',
        'courgette': 'Courgette',
        'zucchini': 'Courgette',
        'eggplant': 'Aubergine',
        'potatos': 'Potatoes',
        'olive oil': 'Olive oil',
        'rice': 'Rice',
        'letuce': 'Lettuce',
        'milk': 'Milk',
        'prawns': 'Prawns',
      },
    ),
    (
      'pl',
      {
        'jajka': 'Jajko',
        'cebula': 'Cebula',
        'cebuli': 'Cebula',
        'maslo': 'Masło',
        'twaróg': 'Twaróg półtłusty',
        'śmietana': 'Śmietana gęsta',
        'ziemniak': 'Ziemniaki',
        'mąka': 'Mąka',
        'kurczak': 'Kurczak',
        'marchewka': 'Marchew',
        'pomidory': 'Pomidor',
        'cukier': 'Cukier',
      },
    ),
  ]) {
    test('everyday words find the plain food, $language', () {
      for (final MapEntry(key: word, value: name) in words.entries) {
        expect(find(language, word), contains(name), reason: word);
      }
    });
  }

  test('an exact hit stands before a corrected one', () {
    // Both are words of their own, one letter apart.
    expect(find('de', 'Mohn').first.toLowerCase(), contains('mohn'));
    expect(find('de', 'Hirse').first, 'Hirse');
    expect(find('en', 'peas').first, 'Peas');
    expect(find('en', 'pear').first, 'Pear');
    expect(find('pl', 'mak').first, 'Mak');
  });

  test('what is typed first in a recipe or while typing', () {
    for (final (language, text, name) in [
      ('en', 'butter 100g', 'Butter'),
      ('de', '500g mehl', 'Mehl'),
      ('en', 'chicken breast 200g', 'Chicken breast'),
      ('pl', '500g mąki', 'Mąka'),
      ('de', 'mehl 405', 'Mehl'),
      ('de', 'mehl type 550', 'Weizenmehl Type 550'),
      ('de', 'milch 3,5', 'Milch'),
      ('de', 'milch 1,5', 'Fettarme Milch'),
      ('de', '3 eier', 'Ei'),
      ('pl', 'mąki', 'Mąka'),
      ('pl', 'mak', 'Mak'),
      ('pl', 'cukru', 'Cukier'),
      ('de', 'geriebener käse', 'Gouda'),
      ('en', 'grated cheese', 'Parmesan'),
      ('de', 'gouda käse', 'Gouda'),
      ('de', 'gehackter Knoblauch', 'Knoblauch'),
      ('de', 'gehackte Tomaten', 'Dosentomaten'),
      ('pl', 'makaron spaghetti', 'Makaron'),
      ('pl', 'dżem truskawkowy', 'Dżem'),
      ('en', 'chic', 'Chicken'),
      ('de', 'hafer', 'Haferflocken'),
      ('en', 'paprika', 'Red pepper'),
      ('de', 'butterr', 'Butter'),
      ('en', 'tuna', 'Tuna in brine'),
      ('de', 'Hühnersuppe', 'Hühnersuppe'),
      ('de', 'Wiener Schnitzel', 'Wiener Schnitzel'),
      ('pl', 'mąka tortowa', 'Mąka'),
    ]) {
      expect(find(language, text).first, name, reason: text);
    }
  });

  test('an amount in words is no part of the food', () {
    for (final (language, text, name) in [
      ('en', 'some butter', 'Butter'),
      ('en', 'Some eggs', 'Egg'),
      ('en', 'a bit of butter', 'Butter'),
      ('en', 'a little olive oil', 'Olive oil'),
      ('en', 'a pinch of salt', 'Salt'),
      ('de', 'etwas Butter', 'Butter'),
      ('de', 'ein bisschen Mehl', 'Mehl'),
      ('de', 'ein wenig Milch', 'Milch'),
      ('de', 'eine Prise Salz', 'Salz'),
      ('de', 'Prise Salz', 'Salz'),
      ('de', 'bißchen Mehl', 'Mehl'),
      ('en', 'knob of butter', 'Butter'),
      ('pl', 'trochę masła', 'Masło'),
      ('pl', 'troche masla', 'Masło'),
      ('pl', 'odrobina soli', 'Sól'),
      ('pl', 'kilka jajek', 'Jajko'),
      // Of another language than the app's.
      ('en', 'etwas butter', 'Butter'),
    ]) {
      expect(find(language, text).first, name, reason: text);
      expect(catalogues[language]!.find(text).isGuess, isFalse, reason: text);
    }
    // Without a food it is searched as it is, and it is no amount inside of a
    // word or behind the food.
    final foods = catalogues['en']!;
    List<String> codes(String text) => [
      for (final food in foods.find(text).foods) food.code,
    ];
    expect(codes('some 2'), isNot(codes('2')));
    expect(codes('somebutter'), isNot(codes('butter')));
  });

  test('tinned pulses come before dried ones, unless dried is typed', () {
    for (final (language, words, tinned, dried) in [
      ('de', ['Kidneybohnen', 'kidneyb'], 'H742902', 'H742100'),
      ('de', ['weiße Bohnen'], 'H740902', 'H739400'),
      ('de', ['Kichererbsen', 'kichere'], 'H720902', 'G770400'),
      ('de', ['Linsen'], 'H730902', 'H725100'),
      ('en', ['kidney beans'], 'H742902', 'H742100'),
      ('en', ['white beans', 'cannellini beans'], 'H740902', 'H739400'),
      ('en', ['chickpeas', 'chickp'], 'H720902', 'G770400'),
      ('en', ['lentils'], 'H730902', 'H725100'),
      ('pl', ['fasola czerwona', 'czerwona fasola'], 'H742902', 'H742100'),
      ('pl', ['fasola biała', 'fasola'], 'H740902', 'H739400'),
      ('pl', ['ciecierzyca', 'cieciorka'], 'H720902', 'G770400'),
      ('pl', ['soczewica'], 'H730902', 'H725100'),
    ]) {
      final foods = catalogues[language]!;
      for (final word in words) {
        final codes = [for (final food in foods.find(word).foods) food.code];
        expect(codes, containsAllInOrder([tinned, dried]), reason: word);
        // While the word is still being typed, the flour may come first.
        if (words.first == word) expect(codes.first, tinned, reason: word);
      }
      for (final said in switch (language) {
        'de' => ['getrocknete %', '% getrocknet', 'trockene %', '% trocken'],
        'en' => ['dried %', '% dried', 'dry %', '%, dry'],
        _ => ['sucha %', '% sucha', 'suszona %'],
      }) {
        final text = said.replaceFirst('%', words.first);
        expect(foods.find(text).foods.first.code, dried, reason: text);
      }
    }
  });

  test('cooked pulses are found, and never the dried ones instead', () {
    for (final (language, how, names) in [
      ('de', 'gekochte', ['Linsen', 'weiße Bohnen', 'Kidneybohnen']),
      ('de', 'gekochte', ['rote Linsen', 'Kichererbsen']),
      ('en', 'cooked', ['lentils', 'white beans', 'kidney beans']),
      ('en', 'cooked', ['red lentils', 'chickpeas']),
      ('en', 'boiled', ['lentils', 'white beans', 'kidney beans']),
      ('pl', 'gotowana', ['soczewica', 'fasola biała', 'fasola czerwona']),
      ('pl', 'gotowana', ['soczewica czerwona', 'ciecierzyca']),
    ]) {
      for (final name in names) {
        final found = catalogues[language]!.find('$how $name').foods;
        expect(
          found.first.code,
          matches(r'(032|132|212)$'),
          reason: '$how $name',
        );
        expect(
          [for (final food in found) food.code],
          isNot(contains(isIn(['H725100', 'H730000', 'H739400', 'H742100']))),
          reason: '$how $name',
        );
      }
    }
  });

  test('a spice that the food file does not have finds nothing', () {
    for (final (language, texts) in [
      ('de', ['Oregano', 'Majoran', 'Kreuzkümmel', 'Paprikapulver']),
      ('en', ['oregano', 'marjoram', 'cumin', 'smoked paprika']),
      (
        'pl',
        [
          'oregano', 'majeranek', 'cynamon', 'kminek', 'kmin rzymski', //
          'papryka w proszku',
        ],
      ),
      // Neither do these foods, whatever is near them.
      ('en', ['black beans', 'turkey mince', 'whey protein']),
    ]) {
      for (final text in texts) {
        expect(find(language, text), isEmpty, reason: text);
      }
    }
  });

  test('only as many as wanted, and how many there are', () {
    final found = catalogues['en']!.find('cheese', limit: 5);
    expect(found.foods, hasLength(5));
    expect(found.total, greaterThan(100));
  });

  test('nothing is found for nothing or for nonsense', () {
    for (final text in [
      '',
      '  ',
      '?!',
      'xqzvw',
      'grandma’s jam',
      '\u{1F9C5}',
    ]) {
      final found = catalogues['en']!.find(text);
      expect(found.foods, isEmpty, reason: text);
      expect(found.total, 0, reason: text);
    }
  });

  test('a food is called what people call it, with its exact name', () {
    final onion = catalogues['en']!.foods['G480100']!;
    expect(catalogues['en']!.nameOf(onion), 'Onion');
    expect(catalogues['en']!.exactNameOf(onion), onion.nameIn('en'));
    expect(catalogues['pl']!.nameOf(onion), 'Cebula');
    // The food file has no Polish names, so it is the original one.
    expect(catalogues['pl']!.exactNameOf(onion), onion.originalName);
    final rare = catalogues['pl']!.foods.all.firstWhere(
      (food) => catalogues['pl']!.nameOf(food) == food.originalName,
    );
    expect(catalogues['pl']!.exactNameOf(rare), isNull);
  });

  test('the catalogue is kept until another language is wanted', () async {
    final german = await openFoodCatalogue('de');
    expect(openFoodCatalogue('de'), same(german));
    final both = [openFoodCatalogue('en'), openFoodCatalogue('en')];
    expect(both.first, same(both.last));
    expect((await both.first).language, 'en');
    expect((await openFoodCatalogue('de')).language, 'de');
  });

  test('typing takes no time', () {
    // The limit for a slow phone is 100 ms. This machine is many times
    // faster, but the tests run without optimisation. tools/ci/store_check.dart
    // measures on real Androids.
    var slowest = Duration.zero;
    for (final (language, text) in [
      ('de', 'kartoffelpuree mit milch'),
      ('en', 'chiken brest'),
      ('pl', 'smietana kwasna'),
    ]) {
      for (var end = 1; end <= text.length; end++) {
        // The best of three, because other tests run at the same time.
        final times = <Duration>[];
        for (var i = 0; i < 3; i++) {
          // Otherwise the words of the last search are still remembered.
          catalogues[language]!.find('x');
          final watch = Stopwatch()..start();
          catalogues[language]!.find(text.substring(0, end));
          times.add(watch.elapsed);
        }
        times.sort();
        if (times.first > slowest) slowest = times.first;
      }
    }
    expect(slowest, lessThan(const Duration(milliseconds: 100)));
  });
}
