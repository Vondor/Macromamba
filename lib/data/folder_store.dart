// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/recipe_names.dart';
import 'app_database.dart';
import 'store_exception.dart';
import 'tables.dart';

/// A folder and how many recipes are in it.
typedef RecipeFolder = ({String id, String name, int recipes});

/// Reads and writes the folders of the recipes (docs/DATA_FORMAT.md, "Folders").
/// A recipe is in one or in none, and which one is a column of the recipe.
/// Whatever happens to a folder, no recipe is written for it: one whose folder
/// is in the bin, erased or unknown is in none. All of a change happens or
/// nothing, and all throw a StoreException.
///
/// Which recipes are in a folder is in the list of all recipes (`ListedRecipe`).
final class FolderStore {
  const FolderStore(this._store);

  final AppDatabase _store;

  /// All that are not in the bin, also empty ones, sorted by name.
  Future<List<RecipeFolder>> readAll() async => [
    for (final row in await _store.select('''
SELECT f.id, f.name, COUNT(r.id) AS recipes FROM folder f
  LEFT JOIN recipe r ON r.folder_id = f.id AND r.kind = 'saved'
    AND r.deleted_at IS NULL
  WHERE f.deleted_at IS NULL
  GROUP BY f.id, f.name'''))
      (
        id: row['id']! as String,
        name: row['name']! as String,
        recipes: row['recipes']! as int,
      ),
  ]..sort((a, b) => compareNamed(_named(a), _named(b)));

  static Named _named(RecipeFolder it) => (plainName(it.name), it.name, it.id);

  /// Makes a folder with these [recipes] in it and returns its id.
  Future<String> make(String name, {Iterable<String> recipes = const []}) =>
      _store.write((change) async {
        final id = await change.insert(SyncedTable.folder, {'name': name});
        await _move(change, recipes, id);
        return id;
      });

  Future<void> rename(String id, String name) => _store.write((change) async {
    await _check(change, id);
    await change.update(SyncedTable.folder, id, {'name': name});
  });

  /// Into the bin. Its recipes stay, and are in no folder then.
  Future<void> delete(String id) => _store.write((change) async {
    await _check(change, id);
    await change.delete(SyncedTable.folder, id);
  });

  /// Back from the bin, with the recipes that were in it, except those that were
  /// moved or deleted since.
  Future<void> bringBack(String id) =>
      _store.write((change) => change.restore(SyncedTable.folder, id));

  /// Puts these [recipes] into the folder [id], or into none. That is no edit of
  /// them: no older version comes of it. Also for the open meal, which is in the
  /// folder once it is saved.
  Future<void> move(Iterable<String> recipes, String? id) =>
      _store.write((change) => _move(change, recipes, id));

  static Future<void> _move(
    Change change,
    Iterable<String> recipes,
    String? id,
  ) async {
    if (id != null) await _check(change, id);
    for (final recipe in recipes.toSet()) {
      final rows = await change.select(
        '''
SELECT folder_id FROM recipe WHERE id = ? AND deleted_at IS NULL
  AND (kind = 'saved' OR kind = 'draft' AND origin_id IS NULL)''',
        [recipe],
      );
      if (rows.isEmpty) throw const StoreException(StoreProblem.other);
      // Also out of a folder that lies in the bin and could come back.
      if (rows.single['folder_id'] != id) await change.moveRecipe(recipe, id);
    }
  }

  static Future<void> _check(Change change, String id) async {
    final rows = await change.select(
      'SELECT 1 FROM folder WHERE id = ? AND deleted_at IS NULL',
      [id],
    );
    if (rows.isEmpty) throw const StoreException(StoreProblem.other);
  }
}
