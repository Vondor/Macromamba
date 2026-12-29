// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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

  test('no text is missing in German, English or Polish', () {
    expect(problems(files), isEmpty);
  });

  test('the list of texts that stay the same names no others', () {
    for (final name in _sameInAll) {
      final texts = {for (final file in files.values) file[name]};
      expect(texts.length, lessThan(files.length), reason: name);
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
        ['pl: a is still English'],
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

/// Texts that are rightly the same as in English, in German or Polish or both.
const _sameInAll = {
  'languageGerman',
  'languageEnglish',
  'languagePolish',
  'grams',
  'milligrams',
  'micrograms',
  'kilocalories',
  'percent',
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
            if (files['en']![name] case final String english) ...[
              if (language != 'en' &&
                  text.trim() == english.trim() &&
                  !_sameInAll.contains(name))
                '$language: $name is still English',
              if (!setEquals(_placeholders(text), _placeholders(english)))
                '$language: $name has other placeholders than en',
            ],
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
