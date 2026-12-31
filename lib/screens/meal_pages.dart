// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/bin.dart';
import '../app/cooking.dart';
import '../app/eating.dart';
import '../app/own_foods.dart';
import '../app/pots.dart';
import '../app/receiving.dart';
import '../app/recipes.dart';
import '../app/sending.dart';
import '../app/shown_day.dart';
import '../app/targets.dart';
import '../data/app_database.dart';
import '../data/data_file_store.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/food_uses.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../domain/often_used.dart';
import '../widgets/app_page.dart' show hideNotice;
import '../widgets/navigation.dart';
import 'amount_page.dart';
import 'bin_page.dart';
import 'folder_page.dart';
import 'meal_page.dart';
import 'own_food_pages.dart';
import 'pots_page.dart';
import 'recipe_page.dart';
import 'save_recipe_page.dart';
import 'scan_pages.dart';
import 'search_page.dart';
import 'send_page.dart';
import 'target_pages.dart';

/// Opens the pages from the first food to the cooked pot one after the other,
/// for the tabs, which share the open meal, the recipes and the pots. Tells its
/// listeners when that meal has changed. `EatingPages` opens those of the day.
class MealPages extends ChangeNotifier {
  /// [now] is the phone's clock. [openScan] is another one in tests, without a
  /// camera and without the internet.
  MealPages({
    required AppDatabase store,
    required this.openFoods,
    DateTime Function() now = DateTime.now,
    OpenScan openScan = ScanPages.new,
  }) : _store = store,
       cooking = Cooking(store),
       recipes = Recipes(store),
       pots = Pots(store, now: now),
       day = ShownDay(store, now: now),
       targets = Targets(store, now: now),
       sending = Sending(store, now: now),
       receiving = Receiving(store),
       ownFoods = OwnFoodPages(OwnFoods(store), openFoods: openFoods) {
    scan = openScan(ownFoods);
    cooking.addListener(_onMeal);
    recipes.addListener(_onRecipes);
    ownFoods.foods
      ..addListener(_onFoods)
      ..addFollower(_onFoodChanged);
    unawaited(ownFoods.foods.load());
    unawaited(cooking.load());
    pots
      ..addListener(notifyListeners)
      ..onEaten = () => Future.wait([day.load(), eating.load()]);
    unawaited(recipes.load());
    unawaited(pots.load());
    unawaited(day.load());
    unawaited(eating.load());
    unawaited(targets.load());
  }

  final AppDatabase _store;
  final OpenFoods openFoods;

  /// The open meal.
  final Cooking cooking;
  final Recipes recipes;
  final Pots pots;

  /// The one on the tab My day.
  final ShownDay day;

  /// What the user wants to eat per day, if they want such a number at all.
  final Targets targets;
  final Sending sending;
  final Receiving receiving;
  late final eating = Eating(_store, day: day, pots: pots);
  final OwnFoodPages ownFoods;
  late final ScanPages scan;
  late final bin = Bin(
    _store,
    cooking: cooking,
    recipes: recipes,
    ownFoods: ownFoods.foods,
    pots: pots,
  );

  /// Called when a meal was begun. It is on the tab Cook, also if it was begun
  /// from the other one.
  VoidCallback? onBegun;

  /// Called when the open meal has become a recipe, before its page opens.
  VoidCallback? onSaved;

  /// Called when a target was set, before the pages about it close. The tab My
  /// day shows it.
  VoidCallback? onTargetSet;

  var _uses = const <FoodUse>[];
  var _usesAsked = 0;
  var _recipesVersion = 0;
  var _hasFoods = false;
  var _isDisposed = false;

  void _onMeal() {
    notifyListeners();
    unawaited(_readUses());
  }

  void _onRecipes() {
    if (recipes.version == _recipesVersion) return;
    final isFirst = _recipesVersion == 0;
    _recipesVersion = recipes.version;
    unawaited(_readUses());
    if (!isFirst) unawaited(eating.sourcesChanged());
  }

  /// Also when one was deleted or came back.
  void _onFoods() {
    notifyListeners();
    // The first time they were only read, together with what was eaten.
    if (_hasFoods) unawaited(eating.sourcesChanged());
    _hasFoods = true;
  }

  /// All meals have taken over its new name and values in the store.
  Future<void> _onFoodChanged(OwnFood food, {Food? before}) => Future.wait([
    cooking.foodChanged(food, before: before),
    recipes.reloadAll(),
  ]);

  /// Shows what was added to the store beside the pages. The open meal is as it
  /// was.
  Future<void> readAdded() => Future.wait([
    recipes.reloadAll(),
    ownFoods.foods.load(),
    pots.load(),
    day.load(),
    eating.sourcesChanged(),
  ]);

  Future<void> _readUses() async {
    unawaited(ownFoods.foods.weights.loadHabits());
    final asked = ++_usesAsked;
    try {
      final uses = await readFoodUses(_store);
      // Not if a later change has been read already.
      if (_isDisposed || asked != _usesAsked) return;
      _uses = uses;
      notifyListeners();
    } catch (_) {
      // The list from before is good enough to go on with.
    }
  }

  /// Without the foods that are [inPot] already. If the [foods] are not open
  /// yet, some may be in it that are gone; the page leaves those out.
  List<String> oftenUsedOf(FoodCatalogue? foods, {OpenMeal? inPot}) {
    final codes = {
      for (final it in inPot?.ingredients ?? const <OpenIngredient>[])
        foodCode(it.foodSource, it.foodKey),
    };
    return oftenUsed(
      _uses,
      exists: (code) =>
          (foods == null ||
              foods.foods[code] != null ||
              ownFoods.foods.anyWithCode(code) != null) &&
          !codes.contains(code),
    );
  }

  /// The same for the day: what was eaten before stands before what is cooked
  /// with.
  List<String> oftenEatenOf(FoodCatalogue? foods) => {
    for (final it in eating.foodCodes)
      if (foods == null ||
          foods.foods[it] != null ||
          ownFoods.foods.anyWithCode(it) != null)
        it,
    ...oftenUsedOf(foods),
  }.take(oftenUsedCount).toList();

  /// Whether there is an open meal with foods in it.
  bool get hasMeal => cooking.meal?.ingredients.isNotEmpty ?? false;

  /// Each page is opened from the one before it, [from].
  void openMeal(BuildContext from) =>
      openPage(from, _mealPage(), name: MealPage.name);

  /// The same as [beginMeal] from a page that works without the foods. If they are
  /// not open, the search says why.
  void beginRecipe(BuildContext from, {String? folderId}) {
    final opening = openFoods(Localizations.localeOf(from).languageCode);
    if (opening is Future<FoodCatalogue>) opening.ignore();
    beginMeal(
      from,
      opening is FoodCatalogue ? opening : null,
      folderId: folderId,
    );
  }

  /// Searches the first food of a new meal. Saved as a recipe, that one is in
  /// the folder [folderId].
  void beginMeal(BuildContext from, FoodCatalogue? foods, {String? folderId}) =>
      openPage(
        from,
        SearchPage(
          openFoods: openFoods,
          ownFoods: ownFoods,
          isNewMeal: hasMeal,
          oftenUsed: oftenUsedOf(foods),
          onPick: (from, food) => beginMealWith(from, food, folderId: folderId),
          onScan: (from) => scan.open(
            from,
            onFood: (from, food) =>
                beginMealWith(from, food, folderId: folderId),
          ),
        ),
      );

  /// Reads the first food of a new meal from its package.
  void beginMealByScan(BuildContext from) => scan.open(
    from,
    onFood: beginMealWith,
    onSearch: (from) => beginMeal(from, null),
  );

  void beginMealWith(BuildContext from, Food food, {String? folderId}) =>
      openPage(
        from,
        AmountPage(
          food: food,
          openFoods: openFoods,
          ownFoods: ownFoods,
          onPut: (ingredient, {entered}) async {
            await cooking.start(
              ingredient,
              entered: entered,
              folderId: folderId,
            );
            onBegun?.call();
          },
          onDone: (from) =>
              openPageAfterFirst(from, _mealPage(), name: MealPage.name),
        ),
      );

  /// Searches one more food for the meal of [cooking], whose page is [from].
  void addFood(BuildContext from, FoodCatalogue foods, Cooking cooking) {
    void askAmount(BuildContext from, Food food) => openPage(
      from,
      AmountPage(
        food: food,
        openFoods: openFoods,
        ownFoods: ownFoods,
        onPut: cooking.add,
        onDone: (from) => closeUntil(from, MealPage.name),
      ),
    );
    openPage(
      from,
      SearchPage(
        openFoods: openFoods,
        ownFoods: ownFoods,
        oftenUsed: oftenUsedOf(foods, inPot: cooking.meal),
        onPick: askAmount,
        onScan: (from) => scan.open(from, onFood: askAmount),
      ),
    );
  }

  Widget _mealPage() => MealPage(
    cooking: cooking,
    openFoods: openFoods,
    ownFoods: ownFoods,
    targets: targets,
    onAdd: (from, foods) => addFood(from, foods, cooking),
    onSave: (from) => openPage(
      from,
      SaveRecipePage(
        cooking: cooking,
        recipes: recipes,
        pots: pots,
        openFoods: openFoods,
        onSaved: (from, id, {required isCooked}) {
          onSaved?.call();
          isCooked ? showPots(from) : showSaved(from, id);
        },
      ),
    ),
  );

  /// Is over when the page is closed.
  Future<void> openPots(BuildContext from) => _whileOpen(
    openPage(
      from,
      PotsPage(pots: pots, pages: this),
      name: PotsPage.name,
    ),
  );

  /// Closes everything above the first page before.
  void showPots(BuildContext from) => unawaited(
    _whileOpen(
      openPageAfterFirst(
        from,
        PotsPage(pots: pots, pages: this),
        name: PotsPage.name,
      ),
    ),
  );

  /// The page of all pots is over at once when it is closed, not only when it
  /// has moved out of sight: by then somebody may have eaten on the one below.
  Future<void> _whileOpen(Future<void> page) async {
    await page;
    pots.forgetRecent();
  }

  /// [onShown] is called when the window with the apps was there.
  void openSend(BuildContext from, Picked picked, {VoidCallback? onShown}) =>
      openPage(from, SendPage(pages: this, picked: picked, onShown: onShown));

  void openBin(BuildContext from) => openPage(from, BinPage(pages: this));

  /// Where a target is set, changed and removed.
  void openTarget(BuildContext from) {
    // The one about the last target would cover the buttons of this one.
    hideNotice(ScaffoldMessenger.of(from));
    openPage(from, GoalPage(pages: this));
  }

  void openRecipe(BuildContext from, String id) =>
      openPage(from, _recipePage(id), name: RecipePage.name);

  /// Closes everything above the first page before, or above the folder it was
  /// opened from.
  void showRecipe(BuildContext from, String id) => openPageAfterFirst(
    from,
    _recipePage(id),
    name: RecipePage.name,
    keep: FolderPage.name,
  );

  /// The way back leads to the folder that the new recipe is in.
  void showSaved(BuildContext from, String id) =>
      switch (recipes.folderOf(id)) {
        final folder? => openTwoAfterFirst(
          from,
          (FolderPage(id: folder.id, pages: this), FolderPage.name),
          (_recipePage(id), RecipePage.name),
        ),
        null => showRecipe(from, id),
      };

  void openFolder(BuildContext from, String id) => openPage(
    from,
    FolderPage(id: id, pages: this),
    name: FolderPage.name,
  );

  /// Another recipe is another page, not the same one with other numbers.
  Widget _recipePage(String id) =>
      RecipePage(key: ValueKey(id), id: id, pages: this);

  @override
  void notifyListeners() {
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    cooking.dispose();
    recipes.dispose();
    pots.dispose();
    day.dispose();
    targets.dispose();
    eating.dispose();
    ownFoods.foods.dispose();
    super.dispose();
  }
}
