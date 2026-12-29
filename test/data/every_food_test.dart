// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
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
  }
}

/// A few foods share one name; then any of them will do.
bool _isSame(BasicFood a, BasicFood b, String language) =>
    a.nameIn(language) == b.nameIn(language);
