// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'recipe_names.dart';

/// As long as the note of a recipe can be, as a file counts it: an emoji counts
/// as two or more. About five printed pages.
const mostNoteLength = 10000;

/// [typed] as it is stored and as it stands in a file: with its lines, but
/// without empty ones around it and without what [honestName] takes out of a
/// name. Never longer than [typed]. Null if there is nothing to see in it.
String? tidyNote(String typed) {
  final lines = typed
      .replaceAll(impossibleInText, '')
      .replaceAll(_lineBreaks, '\n')
      .split('\n')
      .map((it) => honestName(it).trimRight())
      .toList();
  final first = lines.indexWhere(hasVisible);
  if (first < 0) return null;
  return lines
      .sublist(first, lines.lastIndexWhere(hasVisible) + 1)
      .join('\n')
      .trim();
}

/// The beginning of [note] in one line, for a row that leads to all of it.
String startOfNote(String note) => note.split(_spaces).join(' ');

final _spaces = RegExp(r'\s+');

final _lineBreaks = RegExp('\r\n|[\n\u000b-\r\u0085\u2028\u2029]');

/// An empty character or half of one, which a database can't hold.
final impossibleInText = RegExp(
  '\u0000|[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]',
);
