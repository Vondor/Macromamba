// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/widgets/app_rows.dart';

import 'cook_harness.dart';

/// The recipes of the approved pictures, with the calories of a portion.
const pictured = {
  'Baking': {'Banana bread': 290, 'Cheesecake': 380},
  'Meal prep': {
    'Chicken with rice': 524,
    'Chili con carne': 628,
    'Overnight oats': 465,
  },
  null: {'Lasagne': 640, 'Pancakes': 420, 'Potato soup': 310},
};

/// Fills the folders behind the pages. The app has to be started anew then.
extension FillFolders on CookingTester {
  Future<String> _cook(String name, int calories) async {
    final meal = await OpenMealStore(store.real).start((
      foodSource: 'basic',
      foodKey: 'X000003',
      foodName: 'Onion',
      per100Grams: Nutrients({
        Nutrient.calories: Amount.known(calories.toDouble()),
      }),
      grams: 100,
    ));
    await RecipeStore(store.real).save(meal.id, name);
    return meal.id;
  }

  /// Recipes with their calories, by the name of their folder.
  Future<void> fillFolders([
    Map<String?, Map<String, int>> folders = pictured,
  ]) async {
    await tester.runAsync(() async {
      for (final MapEntry(key: folder, value: recipes) in folders.entries) {
        final ids = [
          for (final MapEntry(key: name, value: calories) in recipes.entries)
            await _cook(name, calories),
        ];
        if (folder == null) continue;
        await FolderStore(store.real).make(folder, recipes: ids);
      }
    });
  }

  /// What is stored, apart from the app, such as "Baking: Cheesecake". Those in
  /// no folder come last, after "-".
  Future<List<String>> storedFolders() async => (await tester.runAsync(
    () async => [
      for (final row in await store.real.select('''
SELECT f.name AS folder, group_concat(r.name, ', ') AS recipes
  FROM (SELECT * FROM recipe WHERE kind = 'saved' AND deleted_at IS NULL
    ORDER BY name) r
  LEFT JOIN folder f ON f.id = r.folder_id AND f.deleted_at IS NULL
  GROUP BY f.id ORDER BY f.name IS NULL, f.name'''))
        '${row['folder'] ?? '-'}: ${row['recipes']}',
    ],
  ))!;

  /// The titles of all rows that are built, from top to bottom. A ticked one has
  /// "x " before it.
  List<String> get rows => [
    for (final it in tester.widgetList(
      find.byWidgetPredicate((it) => it is AppRow || it is TickRow),
    ))
      switch (it) {
        TickRow(:final title, :final isTicked) => isTicked ? 'x $title' : title,
        AppRow(:final title) => title,
        _ => '',
      },
  ];

  /// The second line of the row with this title.
  String? textOf(String title) => switch (tester.widget(
    find.byWidgetPredicate(
      (it) =>
          it is AppRow && it.title == title ||
          it is TickRow && it.title == title,
    ),
  )) {
    AppRow(:final text) => text,
    TickRow(:final text) => text,
    _ => null,
  }?.replaceAll('\u00a0', ' ');
}
