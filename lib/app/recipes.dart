// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/folder_store.dart';
import '../data/open_meal.dart';
import '../data/recipe_store.dart';
import '../data/store_exception.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/recipe_names.dart';
import 'cooking.dart';

/// The saved recipes and their folders, as all pages see them. The changes throw a
/// [StoreException] if they could not be stored; nothing has changed then.
class Recipes extends ChangeNotifier {
  Recipes(this._store)
    : _recipes = RecipeStore(_store),
      _folders = FolderStore(_store);

  final AppDatabase _store;
  final RecipeStore _recipes;
  final FolderStore _folders;

  /// Sorted by name, each with its name as [nameFits] wants it.
  var _all = const <(String, ListedRecipe)>[];
  var _allFolders = const <RecipeFolder>[];
  final _values = <String, Nutrients>{};
  final _asked = <String>{};
  StoreProblem? _problem;
  var _isLoaded = false;
  var _isDisposed = false;
  var _version = 0;

  /// Whether it is known which recipes there are.
  bool get isLoaded => _isLoaded;

  /// Why they, or the values of some, could not be read. The list from before
  /// is still there. [load] tries again.
  StoreProblem? get problem => _problem;

  bool get isEmpty => _all.isEmpty;

  /// Goes up whenever a recipe may have changed.
  int get version => _version;

  /// Empty for one that is not in the list.
  String nameOf(String id) =>
      [
        for (final (_, it) in _all)
          if (it.id == id) it.name,
      ].firstOrNull ??
      '';

  /// Whether the recipe [id] is there, and not in the bin.
  bool has(String id) => _all.any((it) => it.$2.id == id);

  /// Whether another one has the same name, so that a row must say more: a
  /// recipe that was replaced and brought back stands beside the new one.
  bool isNamedTwice(ListedRecipe recipe) =>
      _all.where((it) => it.$2.name == recipe.name).length > 1;

  /// All folders, sorted by name, with how many recipes are in each.
  List<RecipeFolder> get folders => _allFolders;

  /// The folder with this [id], or null if there is none, or it was deleted.
  RecipeFolder? folder(String? id) => [
    for (final it in _allFolders)
      if (it.id == id) it,
  ].firstOrNull;

  /// The folder that counts as called [name]: capitals and accents make no other
  /// one, as in a file. Not the one with the id [except].
  RecipeFolder? folderNamed(String name, {String? except}) {
    final plain = plainName(name);
    return [
      for (final it in _allFolders)
        if (it.id != except && plainName(it.name) == plain) it,
    ].firstOrNull;
  }

  /// The folder that the recipe [id] is in, or null.
  RecipeFolder? folderOf(String id) => folder(
    [
      for (final (_, it) in _all)
        if (it.id == id) it.folderId,
    ].firstOrNull,
  );

  /// Those in the folder with this [id], or with null those that are in none,
  /// sorted by name.
  List<ListedRecipe> inFolder(String? id) => [
    for (final (_, recipe) in _all)
      if (recipe.folderId == id) recipe,
  ];

  /// Those whose name has all [typed] words in it, whatever folder they are in,
  /// sorted by name.
  List<ListedRecipe> find(String typed) {
    final words = plainName(typed);
    return [
      for (final (name, recipe) in _all)
        if (nameFits(name, words)) recipe,
    ];
  }

  /// The folders whose name has all [typed] words in it, sorted by name.
  List<RecipeFolder> findFolders(String typed) {
    final words = plainName(typed);
    return [
      for (final it in _allFolders)
        if (nameFits(plainName(it.name), words)) it,
    ];
  }

  Future<void> load() async {
    final version = ++_version;
    try {
      final read = [
        for (final it in await _recipes.readAll()) (plainName(it.name), it),
      ]..sort(_byName);
      final folders = await _folders.readAll();
      // A change in between is read by the next call.
      if (version != _version) return;
      _all = read;
      _allFolders = folders;
      _problem = null;
    } catch (error) {
      if (version != _version) return;
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Those with the same name always stand in the same order.
  static int _byName((String, ListedRecipe) a, (String, ListedRecipe) b) {
    for (final order in [
      a.$1.compareTo(b.$1),
      a.$2.name.compareTo(b.$2.name),
    ]) {
      if (order != 0) return order;
    }
    return a.$2.id.compareTo(b.$2.id);
  }

  /// So many are read at once, and so many before they come into sight.
  static const _block = 60;
  static const _ahead = 30;

  /// The calories and the protein in a portion of [shown] at [index], or null if they are not
  /// read yet. Then they come soon, as those of the next ones: with many
  /// recipes it would take too long to read all of them for the first page. If
  /// they can't be read, [problem] says so, and none are asked for until [load]:
  /// asking again at once would never end.
  Nutrients? valuesAt(List<ListedRecipe> shown, int index) {
    final ahead = shown.skip(index).take(_ahead);
    if (_problem == null && ahead.any((it) => _isMissing(it.id))) {
      final next = [
        for (final it in shown.skip(index).take(_block))
          if (_isMissing(it.id)) it,
      ];
      _asked.addAll(next.map((it) => it.id));
      unawaited(_readValues(next));
    }
    return _values[shown[index].id];
  }

  bool _isMissing(String id) =>
      !_values.containsKey(id) && !_asked.contains(id);

  Future<void> _readValues(List<ListedRecipe> recipes) async {
    final version = _version;
    try {
      final found = await _recipes.readValues(recipes);
      // Something may have changed in the meantime.
      if (version == _version) _values.addAll(found);
    } catch (error) {
      if (version == _version) _problem = asStoreException(error).problem;
    }
    _asked.removeAll(recipes.map((it) => it.id));
    // Also without an answer that counts, so that the rows ask again.
    notifyListeners();
  }

  Future<SavedRecipe> read(String id) => _recipes.read(id);

  /// Makes the open meal of [cooking] a recipe and returns its id. With
  /// [cookedOn] it makes a pot of it too.
  Future<String> save(
    Cooking cooking,
    String name, {
    DateTime? cookedOn,
  }) async {
    final id = await cooking.handOver((id, portions) async {
      await _recipes.save(id, name, portions: portions, cookedOn: cookedOn);
      return id;
    });
    await _reload(id);
    return id;
  }

  Future<void> rename(String id, String name) async {
    await _recipes.rename(id, name);
    await _reload(id);
  }

  Future<String> copy(String id, String name) async {
    final copy = await _recipes.copy(id, name);
    await _reload(copy);
    return copy;
  }

  /// Makes [scaled], which is [recipe] for another number of portions, a recipe
  /// of its own and returns its id.
  Future<String> saveScaled(
    OpenMeal recipe,
    OpenMeal scaled,
    String name,
  ) async {
    final id = await _recipes.saveScaled(recipe, scaled, name);
    await _reload(id);
    return id;
  }

  /// [recipe] becomes [scaled]. As it was, it lies in the bin.
  Future<void> replace(OpenMeal recipe, OpenMeal scaled) async {
    await _recipes.replace(recipe, scaled);
    await _reload(recipe.id);
  }

  /// The recipe as it is, and the meal in which it is changed. That one ends
  /// with [keep] or [forget], also after a restart in between.
  Future<({SavedRecipe recipe, Cooking changing})> change(String id) async {
    final (:recipe, :draft) = await _recipes.change(id);
    return (recipe: recipe, changing: Cooking.ofRecipe(_store, draft));
  }

  Future<void> keep(String id, Cooking changing) async {
    await changing.handOver(
      (draft, portions) => _recipes.keep(draft, portions: portions),
    );
    await _reload(id);
  }

  Future<void> forget(String id, Cooking changing) async {
    await changing.handOver((draft, _) => _recipes.forget(draft));
    await _reload(id);
  }

  /// Into the bin, where [bringBack] finds it.
  Future<void> delete(String id) async {
    await _recipes.delete(id);
    await _reload(id);
  }

  Future<void> bringBack(String id) async {
    await _recipes.bringBack(id);
    await _reload(id);
  }

  /// Makes a folder with these [recipes] in it.
  Future<void> makeFolder(String name, Iterable<String> recipes) =>
      _inFolders(_folders.make(name, recipes: recipes));

  Future<void> renameFolder(String id, String name) =>
      _inFolders(_folders.rename(id, name));

  /// Into the bin. Its recipes stay and are in none then.
  Future<void> deleteFolder(String id) => _inFolders(_folders.delete(id));

  /// Its recipes are in it again.
  Future<void> bringBackFolder(String id) => _inFolders(_folders.bringBack(id));

  /// Puts all these [recipes] into the folder [id], or into none.
  Future<void> move(Iterable<String> recipes, String? id) =>
      _inFolders(_folders.move(recipes, id));

  Future<void> _inFolders(Future<Object?> change) async {
    await change;
    await load();
  }

  /// Reads everything again, because foods in them have changed.
  Future<void> reloadAll() {
    _values.clear();
    return load();
  }

  Future<void> _reload(String id) {
    _values.remove(id);
    return load();
  }

  @override
  void notifyListeners() {
    // The store may answer after the page is gone.
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
