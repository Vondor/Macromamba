// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/recipe_names.dart';

void main() {
  bool fits(String name, String typed) =>
      nameFits(plainName(name), plainName(typed));

  test('a name is found by parts of it, without marks and capitals', () {
    for (final (name, typed) in [
      ('Żurek z jajkiem', 'zurek'),
      ('Zurek', 'Żur'),
      ('Łosoś', 'losos'),
      ('Süße Knödel', 'susse kno'),
      ('Crème brûlée', 'creme BRULEE'),
      // Written as two characters each.
      ('Cre\u0300me', 'crème'),
      ('Chili for the weekend', 'weekend  chili'),
      ('Pancakes', ''),
      ('Pancakes', '  '),
      ('Soup (copy) 100% [a+b]*', '[a+b]* (copy)'),
    ]) {
      expect(fits(name, typed), isTrue, reason: '$typed in $name');
    }
    expect(fits('Chili', 'chili soup'), isFalse);
    expect(fits('Chili', 'x'), isFalse);
  });

  test('names are sorted without looking at marks', () {
    final names = ['Zupa', 'Öl', 'apple', 'Żurek', 'Obst', 'Ofen'];
    expect(names..sort((a, b) => plainName(a).compareTo(plainName(b))), [
      'apple',
      'Obst',
      'Ofen',
      'Öl',
      'Zupa',
      'Żurek',
    ]);
  });
}
