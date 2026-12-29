// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// What people call the most common foods, from a file in the app that is
/// written by hand. docs/FOOD_DATA.md describes it.
final class EverydayNames {
  EverydayNames._(this.languages, this._byCode);

  /// Throws a [FormatException] if [text] is not such a file, has an empty
  /// place, a name twice for one food and language, or codes that are not in
  /// their order.
  factory EverydayNames.parse(String text) {
    final lines = [
      for (final line in const LineSplitter().convert(text))
        if (!line.startsWith('#')) line.split('\t'),
    ];
    if (lines
        case [
          ['macromamba-everyday-names', '1', final count],
          ['code', ...final languages],
          ...final rows,
        ]
        when languages.isNotEmpty) {
      final byCode = <String, Map<String, List<String>>>{};
      var last = '';
      for (final row in rows) {
        final code = row.first;
        if (row.length != languages.length + 1 || code.compareTo(last) <= 0) {
          throw FormatException('a wrong row in the everyday names', row);
        }
        last = code;
        byCode[code] = {
          for (final (i, language) in languages.indexed)
            language: _names(row[i + 1]),
        };
      }
      if ('${byCode.length}' != count) {
        throw FormatException('${byCode.length} foods, not', count);
      }
      return EverydayNames._(languages, byCode);
    }
    throw const FormatException('not a file of everyday names');
  }

  static List<String> _names(String text) {
    final names = text.split('|');
    final isWrong =
        names.any((name) => name.isEmpty || name.trim() != name) ||
        {for (final name in names) name.toLowerCase()}.length != names.length;
    if (isWrong) throw FormatException('wrong everyday names', text);
    return List.unmodifiable(names);
  }

  final List<String> languages;
  final Map<String, Map<String, List<String>>> _byCode;

  /// The codes of the foods that have such names, in their order.
  Iterable<String> get codes => _byCode.keys;

  /// The names of a food in a language such as `pl`, the most usual first.
  /// Empty if there are none.
  List<String> of(String code, String language) =>
      _byCode[code]?[language] ?? const [];
}
