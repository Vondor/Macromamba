// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// A Polish name for every basic food, which its source does not have. Software
/// translated them, so the app shows the original name with them.
/// docs/FOOD_DATA.md describes the file.
final class PolishNames {
  PolishNames._(this._byCode);

  /// Throws a [FormatException] if [text] is not such a file, has an empty
  /// name, codes that are not in their order, or more or fewer names than it
  /// says at its start.
  factory PolishNames.parse(String text) {
    final lines = const LineSplitter()
        .convert(text)
        .where((line) => !line.startsWith('#'))
        .iterator;
    List<String> next() => lines.moveNext()
        ? lines.current.split('\t')
        : throw const FormatException('the Polish names are cut off');

    if ((next(), next()) case (
      ['macromamba-polish-names', '1', final count],
      ['code', 'pl'],
    )) {
      final byCode = <String, String>{};
      var last = '';
      while (lines.moveNext()) {
        final row = lines.current.split('\t');
        if (row case [final code, final name]
            when code.compareTo(last) > 0 &&
                name.isNotEmpty &&
                name.trim() == name) {
          byCode[last = code] = name;
        } else {
          throw FormatException('a wrong row in the Polish names', row);
        }
      }
      if ('${byCode.length}' != count) {
        throw FormatException('${byCode.length} Polish names, not', count);
      }
      return PolishNames._(byCode);
    }
    throw const FormatException('not a file of Polish names');
  }

  final Map<String, String> _byCode;

  /// The codes of the foods that have a name, in their order.
  Iterable<String> get codes => _byCode.keys;

  /// The name of a food, or null if it has none.
  String? of(String code) => _byCode[code];
}
