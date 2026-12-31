// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

/// Compares the language files, because Flutter itself only prints a hint
/// about a missing text and shows it in English.
void main() {
  final files = {
    for (final language in ['en', 'de', 'pl'])
      language: jsonDecode(
        File('lib/l10n/app_$language.arb').readAsStringSync(),
      ) as Map<String, Object?>,
  };

  test('there are the three languages of D-010 and no other file', () {
    final names = Directory('lib/l10n')
        .listSync()
        .map((file) => file.uri.pathSegments.last)
        .where((name) => name.endsWith('.arb'));
    expect(names, unorderedEquals(files.keys.map((l) => 'app_$l.arb')));
  });

  test('"21 Mal" stays on one line in German', () {
    final de = lookupAppTexts(const Locale('de'));
    for (final text in [
      de.oilTimes('21'),
      de.timesWouldBe('21', '42 g'),
      de.ingredientsTimes('21'),
    ]) {
      expect(text, contains('21\u00a0Mal'));
      expect(text, isNot(contains('-mal')));
    }
  });

  test('no text is missing in German, English or Polish', () {
    expect(problems(files), isEmpty);
  });

  test(
    'Polish and German texts close their quotation marks as they should',
    () {
      for (final (language, right) in [
        ('pl', RegExp('^[^„“”]*(„[^„“”]*”[^„“”]*)*\$')),
        ('de', RegExp('^[^„“”]*(„[^„“”]*“[^„“”]*)*\$')),
      ]) {
        for (final MapEntry(:key, :value) in files[language]!.entries) {
          if (value is String) expect(value, matches(right), reason: key);
        }
      }
    },
  );

  test('the Polish button that sets the portions has the right forms', () {
    final texts = lookupAppTexts(const Locale('pl'));
    for (final (count, text) in [
      (1, 'Ustaw 1 porcję'),
      (2, 'Ustaw 2 porcje'),
      (4, 'Ustaw 4 porcje'),
      (5, 'Ustaw 5 porcji'),
      (12, 'Ustaw 12 porcji'),
      (21, 'Ustaw 21 porcji'),
      (22, 'Ustaw 22 porcje'),
    ]) {
      expect(texts.takePortions(count), text);
    }
  });

  test('the list of texts that are rightly the same names no others', () {
    for (final MapEntry(key: name, value: languages) in _same.entries) {
      final texts = {for (final language in languages) files[language]![name]};
      expect(texts, hasLength(1), reason: name);
      expect(texts, isNot(contains(null)), reason: name);
    }
  });

  group('the check finds', () {
    const english = <String, Object?>{
      'a': 'An apple',
      'b': '{count, plural, one{{count} piece} other{{count} pieces}}',
    };
    const polish = <String, Object?>{
      'a': 'Jabłko',
      'b':
          '{count, plural, one{{count} sztuka} few{{count} sztuki} '
          'many{{count} sztuk} other{{count} sztuki}}',
    };

    test('nothing wrong in complete files', () {
      expect(problems({'en': english, 'pl': polish}), isEmpty);
    });
    test('a missing text', () {
      expect(
        problems({
          'en': english,
          'pl': {...polish}..remove('a'),
        }),
        ['pl: a is missing'],
      );
    });
    test('an empty text', () {
      expect(
        problems({
          'en': english,
          'pl': {...polish, 'a': ' '},
        }),
        ['pl: a is empty'],
      );
    });
    test('a text left in English', () {
      expect(
        problems({
          'en': english,
          'pl': {...polish, 'a': 'An apple'},
        }),
        ['pl: a is the same as in en'],
      );
    });
    test('a text that is the same in Polish and German', () {
      expect(
        problems({
          'en': english,
          'de': {'a': 'Ein Apfel', 'b': english['b']!},
          'pl': {...polish, 'a': 'Ein Apfel'},
        }),
        ['de: b is the same as in en', 'pl: a is the same as in de'],
      );
    });
    test('a text that English lacks', () {
      expect(
        problems({
          'en': english,
          'pl': {...polish, 'c': 'C'},
        }),
        ['en: c is missing'],
      );
    });
    test('a missing plural form', () {
      final wrong = '${english['b']}'.replaceAll('piece', 'sztuka');
      expect(
        problems({
          'en': english,
          'pl': {...polish, 'b': wrong},
        }),
        ['pl: b has no few', 'pl: b has no many'],
      );
    });
    test('another placeholder', () {
      expect(
        problems({
          'en': {'a': '{x} g'},
          'pl': {'a': '{y} gram'},
        }),
        ['pl: a has other placeholders than en'],
      );
    });
  });
}

/// The plural forms each language needs (Unicode CLDR).
const _forms = {
  'en': ['one', 'other'],
  'de': ['one', 'other'],
  'pl': ['one', 'few', 'many', 'other'],
};

/// Texts that are rightly the same, and in which languages.
const _same = {
  'languageGerman': {'en', 'de', 'pl'},
  'languageEnglish': {'en', 'de', 'pl'},
  'languagePolish': {'en', 'de', 'pl'},
  'grams': {'en', 'de', 'pl'},
  'ounces': {'en', 'de', 'pl'},
  'pounds': {'en', 'de', 'pl'},
  'centimetres': {'en', 'de', 'pl'},
  'feetAndInches': {'en', 'de', 'pl'},
  'milligrams': {'en', 'de', 'pl'},
  'micrograms': {'en', 'de', 'pl'},
  'kilocalories': {'en', 'de', 'pl'},
  'kilograms': {'en', 'de', 'pl'},
  'ok': {'en', 'de', 'pl'},
  // The name of the app and a date.
  'fileFrom': {'en', 'de', 'pl'},
  'nameForPortions': {'en', 'de', 'pl'},
  // German has a space before the sign.
  'percent': {'en', 'pl'},
  'appVersion': {'en', 'de'},
  'vitamin': {'en', 'de'},
  'niacin': {'en', 'de'},
  'biotin': {'en', 'de'},
  'calcium': {'en', 'de'},
  'minute': {'en', 'de'},
  'magnesium': {'en', 'de'},
  'alcohol': {'de', 'pl'},
  'iodine': {'de', 'pl'},
  'foodName': {'de', 'en'},
  'gramsField': {'de', 'en'},
  'inFolder': {'en', 'de'},
  'oneWeighs': {'en', 'de', 'pl'},
  'weightOfUnit': {'en', 'de', 'pl'},
  'cupHolds': {'en', 'de', 'pl'},
  'newsOnDay': {'en', 'de', 'pl'},
  'dayAnd': {'en', 'de', 'pl'},
};

List<String> problems(Map<String, Map<String, Object?>> files) {
  final names = {
    for (final texts in files.values)
      ...texts.keys.where((name) => !name.startsWith('@')),
  };
  return [
    for (final MapEntry(key: language, value: texts) in files.entries)
      for (final name in names)
        if (texts[name] case final String text)
          if (text.trim().isEmpty)
            '$language: $name is empty'
          else ...[
            if (text.contains(', plural,'))
              for (final form in _forms[language]!)
                if (!text.contains('$form{')) '$language: $name has no $form',
            // Each pair once.
            for (final other in files.keys.takeWhile((it) => it != language))
              if (files[other]![name] case final String otherText
                  when otherText.trim() == text.trim() &&
                      !(_same[name] ?? const {}).containsAll([language, other]))
                '$language: $name is the same as in $other',
            if (files['en']![name] case final String english
                when !setEquals(_placeholders(text), _placeholders(english)))
              '$language: $name has other placeholders than en',
          ]
        else
          '$language: $name is missing',
  ];
}

bool setEquals(Set<String> a, Set<String> b) =>
    a.length == b.length && a.containsAll(b);

Set<String> _placeholders(String text) => {
  for (final match in RegExp(r'\{([a-zA-Z]+)[},]').allMatches(text)) match[1]!,
};
