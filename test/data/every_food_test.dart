// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/everyday_names.dart';
import 'package:macromamba/data/food_catalogue.dart';

/// In a file of its own, because it takes long and can run beside the others.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final language in ['de', 'en', 'pl']) {
    test('each of the 7,140 foods is found by its name, $language', () async {
      final foods = await openFoodCatalogue(language);
      expect(foods.foods.all, hasLength(7140));
      final missed = [
        for (final food in foods.foods.all)
          if (!foods
              .find(food.nameIn(language), limit: 3)
              .foods
              .any((found) => _isSame(found, food, language)))
            food.nameIn(language),
      ];
      expect(missed, isEmpty);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('each is also found behind an amount in words, $language', () async {
      final foods = await openFoodCatalogue(language);
      final names = EverydayNames.parse(
        File('assets/foods/everyday-names.tsv').readAsStringSync(),
      );
      // No name may begin like an amount, or that part of it would be ignored.
      final amounts = RegExp(
        r'^(some|a|an|etwas|ein|eine|troch|odrobin|kilka|szczypt|gar[sś][cć])\b',
        caseSensitive: false,
      );
      for (final food in foods.foods.all) {
        for (final name in [
          food.originalName,
          food.nameIn(language),
          ...names.of(food.code, language),
        ]) {
          expect(name, isNot(matches(amounts)), reason: food.code);
        }
      }
      final some = switch (language) {
        'de' => 'etwas',
        'pl' => 'trochę',
        _ => 'some',
      };
      List<String> codes(String text) => [
        for (final food in foods.find(text, limit: 5).foods) food.code,
      ];
      for (final code in names.codes) {
        final name = names.of(code, language).first;
        expect(codes('$some $name'), codes(name), reason: name);
        expect(codes(name), contains(code), reason: name);
      }
    });
  }
}

/// A few foods share one name; then any of them will do.
bool _isSame(BasicFood a, BasicFood b, String language) =>
    a.nameIn(language) == b.nameIn(language);
