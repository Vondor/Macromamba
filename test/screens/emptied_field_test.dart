// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';

import '../widgets/harness.dart';
import 'gym_harness.dart';
import 'week_harness.dart';

void main() {
  setUpAll(loadFont);
  for (final byButton in [false, true]) {
    testWidgets('an emptied plate, then portions, changes nothing; '
        'button: $byButton', (t) async {
      final app = await startOnThursday(
        t,
        prepare: (db) async {
          final meals = OpenMealStore(db);
          final meal = await meals.start((
            foodSource: 'basic',
            foodKey: 'S',
            foodName: 'Stew',
            per100Grams: dish(100, 5, 5, 10),
            grams: 1200,
          ));
          await meals.setDivision(meal.id, (portions: 3, mealsPerDay: null));
          await meals.setFinishedGrams(meal.id, 1000);
          await RecipeStore(db).save(meal.id, 'Stew');
          final it = (await RecipeStore(db).read(meal.id)).meal;
          await DayStore(db).add(
            Eaten.recipe('Stew', it).weighed(333.4, wholeGrams: 1000),
            (day: '2026-12-31', time: '10:30'),
          );
        },
      );
      await app.tapTab('My day');
      final before = await t.runAsync(() => storedRows(app.store.real));
      await app.tapText('Stew');
      await app.type('');
      await app.tapText('Count portions instead');
      byButton ? await app.tapText('Save') : await app.systemBack();
      expect(find.text('Eaten today'), findsOneWidget);
      expect(await t.runAsync(() => storedRows(app.store.real)), before);
    });
  }
}
