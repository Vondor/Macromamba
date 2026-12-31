// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/own_food_store.dart';
import '../data/store_exception.dart';
import '../domain/food_search.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/recipe_names.dart';
import 'unit_weights.dart';

/// Something that has a copy of a food's name and values and shows them.
typedef FoodFollower = Future<void> Function(OwnFood food);

/// Foods of all kinds that fit what was typed, the best first. As in
/// [FoundFoods].
typedef FoundOfAll = ({List<Food> foods, int total, bool isGuess});

/// The user's own foods, as all pages see them. The changes throw a
/// [StoreException] if they could not be stored; nothing has changed then.
class OwnFoods extends ChangeNotifier {
  OwnFoods(AppDatabase store) : _store = OwnFoodStore(store) {
    weights = UnitWeights(store, this);
  }

  final OwnFoodStore _store;

  /// What a piece or a spoon of any food weighs, also of the basic ones.
  late final UnitWeights weights;

  /// Sorted by name, each with its name as [nameFits] wants it.
  var _all = <(String, OwnFood)>[];
  final _byCode = <String, OwnFood>{};
  (String, FoodSearch)? _search;
  final _followers = <FoodFollower>[];
  StoreProblem? _problem;
  var _isLoaded = false;
  var _isDisposed = false;

  /// Whether it is known which there are.
  bool get isLoaded => _isLoaded;

  /// Why they could not be read. [load] tries again.
  StoreProblem? get problem => _problem;

  int get count => _all.length;

  /// Whether the form shows the fields that not everybody needs. Until the app
  /// is closed it stays as somebody left it.
  var showsMoreFields = false;

  /// Null also for one that lies in the bin.
  OwnFood? withCode(String code) => _byCode[code];

  /// Those whose name has all [typed] words in it, sorted by name.
  List<OwnFood> find(String typed) {
    final words = plainName(typed);
    return [
      for (final (name, food) in _all)
        if (nameFits(name, words)) food,
    ];
  }

  /// Whether another food than [except] is called so.
  bool hasName(String name, {OwnFood? except}) {
    final plain = plainName(name);
    return _all.any((it) => it.$1 == plain && it.$2.id != except?.id);
  }

  /// Searches these together with the [basic] foods. Where both fit equally
  /// well, the user's own come first.
  FoundOfAll findAmongAll(FoodCatalogue basic, String text, {int limit = 20}) {
    final theirs = basic.find(text, limit: limit);
    if (_all.isEmpty) {
      return (
        foods: theirs.foods,
        total: theirs.total,
        isGuess: theirs.isGuess,
      );
    }
    final mine = _searchIn(basic.language).find(text, limit: limit);
    // What was typed and what it might have been meant for don't mix.
    final useMine = !mine.isGuess || theirs.isGuess;
    final useTheirs = !theirs.isGuess || mine.isGuess;
    final foods = <Food>[];
    var i = useMine ? 0 : mine.codes.length;
    var j = useTheirs ? 0 : theirs.foods.length;
    while (foods.length < limit &&
        (i < mine.codes.length || j < theirs.foods.length)) {
      final isMine =
          j == theirs.foods.length ||
          (i < mine.codes.length && mine.ranks[i] <= theirs.ranks[j]);
      foods.add(isMine ? _byCode[mine.codes[i++]]! : theirs.foods[j++]);
    }
    return (
      foods: foods,
      total: (useMine ? mine.total : 0) + (useTheirs ? theirs.total : 0),
      isGuess: mine.isGuess && theirs.isGuess,
    );
  }

  /// Made anew after a change, when somebody searches.
  FoodSearch _searchIn(String language) {
    if (_search case (final its, final search) when its == language) {
      return search;
    }
    final search = FoodSearch([
      for (final (_, food) in _all)
        SearchableFood(
          code: food.code,
          originalName: food.name,
          name: food.name,
          // It is what this person calls it.
          everydayNames: [food.name],
          isOwn: true,
        ),
    ], language: language);
    _search = (language, search);
    return search;
  }

  Future<void> load() => Future.wait([_load(), weights.load()]);

  Future<void> _load() async {
    try {
      final read = await _store.readAll();
      _all = [];
      _byCode.clear();
      for (final food in read) {
        _all.add((plainName(food.name), food));
        _byCode[food.code] = food;
      }
      _all.sort(_byName);
      _search = null;
      _problem = null;
    } catch (error) {
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// Those with the same name always stand in the same order.
  static int _byName((String, OwnFood) a, (String, OwnFood) b) {
    for (final order in [
      a.$1.compareTo(b.$1),
      a.$2.name.compareTo(b.$2.name),
    ]) {
      if (order != 0) return order;
    }
    return a.$2.id.compareTo(b.$2.id);
  }

  Future<OwnFood> add(
    String name,
    Nutrients per100Grams, {
    Food? copyOf,
  }) async {
    final food = await _store.add(name, per100Grams, copyOf: copyOf);
    // It may have been given those of its food.
    if (copyOf?.source == OwnFood.sourceName) await weights.load();
    _put(food);
    return food;
  }

  /// Ends when all followers show the new name and values.
  Future<OwnFood> change(
    OwnFood food,
    String name,
    Nutrients per100Grams,
  ) async {
    final changed = await _store.change(food, name, per100Grams);
    for (final follower in [..._followers]) {
      try {
        await follower(changed);
      } catch (_) {
        // It is stored. Who could not read it again has the old copy until the
        // next time.
      }
    }
    _put(changed);
    return changed;
  }

  Future<void> delete(OwnFood food) async {
    await _store.delete(food);
    _remove(food);
    notifyListeners();
  }

  Future<void> restore(OwnFood food) async {
    await _store.restore(food);
    _put(food);
  }

  /// Brings back the food with this [id], which lies in the bin.
  Future<void> bringBack(String id) async {
    await _store.bringBack(id);
    await load();
  }

  Future<FoodUsers> usersOf(OwnFood food) => _store.usersOf(food);

  void addFollower(FoodFollower follower) => _followers.add(follower);
  void removeFollower(FoodFollower follower) => _followers.remove(follower);

  void _put(OwnFood food) {
    _remove(food);
    _all
      ..add((plainName(food.name), food))
      ..sort(_byName);
    _byCode[food.code] = food;
    notifyListeners();
  }

  void _remove(OwnFood food) {
    _all.removeWhere((it) => it.$2.id == food.id);
    _byCode.remove(food.code);
    _search = null;
  }

  @override
  void notifyListeners() {
    // The store may answer after the page is gone.
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    weights.dispose();
    super.dispose();
  }
}
