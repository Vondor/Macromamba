// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/screens/note_page.dart';

import 'cook_harness.dart';

const shortNote =
    'Fry the chicken first and take it out.\n\n'
    'Tastes better the next day. Lime goes well with it.';

/// More than any phone shows at once.
const longNote = '''
1. Rinse the rice until the water stays clear.
2. Cook it with 160 ml water for 12 minutes, then let it stand for 10.
3. Cut the chicken into strips.
4. Heat the oil. Fry the chicken for 6 minutes and take it out.
5. Fry the broccoli in the same pan for 4 minutes.
6. Add 2 spoons of water and cover the pan for 3 minutes.
7. Boil the egg for 7 minutes.
8. Put the chicken back into the pan.
9. Season with salt, pepper and a little lime.
10. Put the rice into the bowls.
11. Put the rest on top.
12. Peel the egg and cut it in half.

To take along: let it cool first, and keep the egg apart.

In the freezer it keeps for 3 months, without the egg.
Warm it up with a spoon of water.''';

/// All of [note], whose paragraphs are texts of their own.
Finder findNote(String note) =>
    find.byWidgetPredicate((it) => it is NoteText && it.note == note);

extension Notes on CookingTester {
  /// Writes the [note] of the recipe called [name], past the pages. The app has
  /// to be started anew then.
  Future<void> note(String name, String note) => tester.runAsync(() async {
    final recipes = RecipeStore(store.real);
    final id = (await recipes.readAll())
        .singleWhere((it) => it.name == name)
        .id;
    final draft = (await recipes.change(id)).draft;
    await OpenMealStore(store.real).setNote(draft.id, note);
    await recipes.keep(draft.id);
  });

  /// All notes that are in use: "saved: Stir".
  Future<List<String>> storedNotes() async => (await tester.runAsync(
    () async => [
      for (final row in await store.real.select(
        'SELECT kind, note FROM recipe '
        'WHERE note IS NOT NULL AND deleted_at IS NULL ORDER BY kind, note',
      ))
        '${row['kind']}: ${row['note']}',
    ],
  ))!;
}
