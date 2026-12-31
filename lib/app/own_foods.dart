// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/open_food_facts.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../data/store_exception.dart';
import '../domain/food_search.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/recipe_names.dart';
import 'unit_weights.dart';

/// Something that has a copy of a food's name and values and shows them.
/// [before] is the product that the food took the place of, if it did.
typedef FoodFollower = Future<void> Function(OwnFood food, {Food? before});

/// Foods of all kinds that fit what was typed, the best first. As in
/// [FoundFoods].
typedef FoundOfAll = ({List<Food> foods, int total, bool isGuess});

/// The user's own foods, and beside them the products the user has scanned, as
/// all pages see them. The changes throw a [StoreException] if they could not
/// be stored; nothing has changed then.
class OwnFoods extends ChangeNotifier {
  OwnFoods(AppDatabase store)
    : _store = OwnFoodStore(store),
      _productStore = ProductStore(store) {
    weights = UnitWeights(store, this);
  }

  final OwnFoodStore _store;
  final ProductStore _productStore;

  /// What a piece or a spoon of any food weighs, also of the basic ones.
  late final UnitWeights weights;

  /// Sorted by name, each with its name as [nameFits] wants it.
  var _all = <(String, OwnFood)>[];
  final _byCode = <String, OwnFood>{};

  /// All that are stored, by their barcode.
  var _products = <String, Product>{};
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

  /// Also one of the [products].
  Food? anyWithCode(String code) =>
      _byCode[code] ?? products.where((it) => it.code == code).firstOrNull;

  /// The products the user can pick, sorted by name. One that the user has
  /// corrected is not there: the own food that came of it has taken its place.
  List<Product> get products => _shownProducts ??= [
    for (final it in _products.values)
      if (_ownWithBarcode(it.barcode) == null) it,
  ]..sort((a, b) => plainName(a.name).compareTo(plainName(b.name)));
  List<Product>? _shownProducts;

  OwnFood? _ownWithBarcode(String barcode) =>
      _all.where((it) => it.$2.barcode == barcode).firstOrNull?.$2;

  /// What the user has for the package with this [barcode], in the form in
  /// which it is stored.
  Food? withBarcode(String barcode) =>
      _ownWithBarcode(barcode) ?? _products[barcode];

  /// The product that is shown again when [food] is deleted, as nothing else
  /// has its place.
  Product? productBehind(OwnFood food) {
    final barcode = food.barcode;
    if (barcode == null) return null;
    final isAlone = _all.every(
      (it) => it.$2.barcode != barcode || it.$2.id == food.id,
    );
    return isAlone ? _products[barcode] : null;
  }

  /// Keeps a product of Open Food Facts that the user has compared with the
  /// package.
  Future<Product> keepProduct(ListedProduct product, String name) async {
    final kept = await _productStore.keep(
      product.barcode,
      name,
      product.per100Grams,
      isPer100Millilitres: product.isPer100Millilitres,
    );
    _putProduct(kept);
    return kept;
  }

  /// Notes for what the values of a package are, which was not known.
  Future<Food> label(Food food, {required bool isPer100Millilitres}) async {
    if (food is OwnFood) {
      return change(
        food,
        food.name,
        food.per100Grams,
        isPer100Millilitres: isPer100Millilitres,
      );
    }
    final kept = await _productStore.label(
      food as Product,
      isPer100Millilitres: isPer100Millilitres,
    );
    _putProduct(kept);
    return kept;
  }

  void _putProduct(Product product) {
    _products[product.barcode] = product;
    _forget();
    notifyListeners();
  }

  /// Whether the values of the food with this [source] and [key] are for 100 ml, also of a
  /// product that has been corrected. Null if it is not known, or not there.
  bool? isPer100Millilitres(String source, String key) =>
      source == Product.sourceName
      ? _products[Product.barcodeOf(key)]?.isPer100Millilitres
      : _byCode[foodCode(source, key)]?.isPer100Millilitres;

  /// What was made of the lists before a change.
  void _forget() {
    _search = null;
    _shownProducts = null;
  }

  /// Those whose name has all [typed] words in it, sorted by name.
  List<OwnFood> find(String typed) {
    final words = plainName(typed);
    return [
      for (final (name, food) in _all)
        if (nameFits(name, words)) food,
    ];
  }

  /// Like [find], among the [products].
  List<Product> findProducts(String typed) {
    final words = plainName(typed);
    return [
      for (final it in products)
        if (nameFits(plainName(it.name), words)) it,
    ];
  }

  /// Whether another food than [except] is called so.
  bool hasName(String name, {OwnFood? except}) {
    final plain = plainName(name);
    return _all.any((it) => it.$1 == plain && it.$2.id != except?.id);
  }

  /// Searches these and the [products] together with the [basic] foods. Where
  /// both fit equally well, the basic ones come last.
  FoundOfAll findAmongAll(FoodCatalogue basic, String text, {int limit = 20}) {
    final theirs = basic.find(text, limit: limit);
    if (_all.isEmpty && products.isEmpty) {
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
      foods.add(isMine ? anyWithCode(mine.codes[i++])! : theirs.foods[j++]);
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
      for (final (code, name) in [
        for (final (_, food) in _all) (food.code, food.name),
        for (final it in products) (it.code, it.name),
      ])
        SearchableFood(
          code: code,
          originalName: name,
          name: name,
          // It is what this person calls it.
          everydayNames: [name],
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
      final products = await _productStore.readAll();
      _products = {for (final it in products) it.barcode: it};
      _all = [];
      _byCode.clear();
      for (final food in read) {
        _all.add((plainName(food.name), food));
        _byCode[food.code] = food;
      }
      _all.sort(_byName);
      _forget();
      _problem = null;
    } catch (error) {
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  static int _byName((String, OwnFood) a, (String, OwnFood) b) =>
      compareNamed((a.$1, a.$2.name, a.$2.id), (b.$1, b.$2.name, b.$2.id));

  /// If it [takesPlace], what was made of [copyOf] is made of the new food from
  /// then on, and all followers show it when this ends.
  Future<OwnFood> add(
    String name,
    Nutrients per100Grams, {
    Food? copyOf,
    String? barcode,
    bool takesPlace = false,
    bool isFromPackage = false,
    bool? isPer100Millilitres,
  }) async {
    final food = await _store.add(
      name,
      per100Grams,
      copyOf: copyOf,
      barcode: barcode,
      takesPlace: takesPlace,
      isFromPackage: isFromPackage,
      isPer100Millilitres: isPer100Millilitres,
    );
    if (takesPlace) await _tellFollowers(food, before: copyOf);
    // It may have been given those of its food.
    if (copyOf?.source == OwnFood.sourceName) await weights.load();
    _put(food);
    return food;
  }

  /// Ends when all followers show the new name and values.
  Future<OwnFood> change(
    OwnFood food,
    String name,
    Nutrients per100Grams, {
    bool? isPer100Millilitres,
  }) async {
    final changed = await _store.change(
      food,
      name,
      per100Grams,
      isPer100Millilitres: isPer100Millilitres,
    );
    await _tellFollowers(changed);
    _put(changed);
    return changed;
  }

  Future<void> _tellFollowers(OwnFood food, {Food? before}) async {
    for (final follower in [..._followers]) {
      try {
        await follower(food, before: before);
      } catch (_) {
        // It is stored. Who could not read it again has the old copy until the
        // next time.
      }
    }
  }

  Future<void> delete(OwnFood food) async {
    await _store.delete(food);
    _remove(food);
    notifyListeners();
  }

  Future<void> restore(OwnFood food) => bringBack(food.id);

  /// Brings back the food with this [id], which lies in the bin.
  Future<void> bringBack(String id) async {
    await _store.bringBack(id);
    await load();
  }

  Future<FoodUsers> usersOf(Food food) => _store.usersOf(food);

  void addFollower(FoodFollower follower) => _followers.add(follower);
  void removeFollower(FoodFollower follower) => _followers.remove(follower);

  void _put(OwnFood food) {
    _remove(food);
    _all
      ..add((plainName(food.name), food))
      ..sort(_byName);
    _byCode[food.code] = food;
    _forget();
    notifyListeners();
  }

  void _remove(OwnFood food) {
    _all.removeWhere((it) => it.$2.id == food.id);
    _byCode.remove(food.code);
    _forget();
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
