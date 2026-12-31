// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/recipe_note.dart';

void main() {
  test('a note keeps its words and lines', () {
    for (final it in [
      'Stir',
      '1. Fry\n2. Stir\n\n\nServe with 100 g rice',
      '- a\n  - b\n    - c',
      'x' * mostNoteLength,
      'Żółć, süß 🌶️ 👨‍👩‍👧',
    ]) {
      expect(tidyNote(it), it);
      expect(tidyNote('\n \n$it\n\n'), it);
      expect(tidyNote(tidyNote(it)!), it);
    }
  });

  test('all kinds of line breaks are one', () {
    expect(tidyNote('a\r\nb\rc\u2028d\u2029e\u0085f'), 'a\nb\nc\nd\ne\nf');
  });

  test('nothing to see is no note', () {
    for (final it in ['', ' ', '\n\n', '\u200b\n\u202e', '\u0000']) {
      expect(tidyNote(it), isNull, reason: it.codeUnits.toString());
    }
  });

  test('what a database cannot hold is taken out, whatever is typed', () {
    expect(tidyNote('a\u0000b\ud83dc\udf36d'), 'abcd');
  });

  test('its start stands in one line', () {
    expect(startOfNote('Fry.\n\n  Stir  well.'), 'Fry. Stir well.');
  });
}
