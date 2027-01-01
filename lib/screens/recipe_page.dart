// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/data_file_store.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../data/recipe_store.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/steady_place.dart';
import '../widgets/target_box.dart';
import '../widgets/waiting_page.dart';
import 'change_recipe_page.dart';
import 'cooked_page.dart';
import 'count_stepper.dart';
import 'delete_page.dart';
import 'folder_choice_pages.dart';
import 'folder_page.dart';
import 'foods_gate.dart';
import 'ingredient_page.dart';
import 'meal_page.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'note_page.dart';
import 'nutrients_page.dart';
import 'save_recipe_page.dart';
import 'saving.dart';
import 'scaled_pages.dart';

/// One saved recipe: what a portion has, and what is in it.
class RecipePage extends StatefulWidget {
  const RecipePage({super.key, required this.id, required this.pages});

  /// The name of its route, for the way back to it.
  static const name = 'recipe';

  final String id;
  final MealPages pages;

  @override
  State<RecipePage> createState() => _RecipePageState();
}

class _RecipePageState extends State<RecipePage> with Saving {
  SavedRecipe? _recipe;
  final _portionsField = GlobalKey<CountStepperState>();

  /// The number of portions to look at, or null for that of the recipe. Nothing
  /// of it is stored.
  int? _portions;

  /// What the user takes instead of the amounts from the recipe, for each number
  /// of portions by the ingredient's id. For another number they would be wrong,
  /// and they are there again when the user comes back to theirs.
  final _own = <int, Map<String, OpenIngredient>>{};
  var _isUnread = false;
  var _version = -1;

  Recipes get _recipes => widget.pages.recipes;

  @override
  void initState() {
    super.initState();
    _recipes.addListener(_onRecipes);
    _onRecipes();
  }

  @override
  void dispose() {
    _recipes.removeListener(_onRecipes);
    super.dispose();
  }

  void _onRecipes() {
    if (_recipes.version == _version) return;
    unawaited(_read());
  }

  Future<void> _read() async {
    final version = _version = _recipes.version;
    SavedRecipe? recipe;
    try {
      recipe = await _recipes.read(widget.id);
    } catch (_) {
      // The page says so.
    }
    if (!mounted || version != _version) return;
    setState(() {
      // What was chosen was for the amounts that it had.
      if (_recipe?.meal case final before?
          when before.pot != recipe?.meal.pot ||
              before.portions != recipe?.meal.portions) {
        _portions = null;
        _own.clear();
      }
      _recipe = recipe;
      _isUnread = recipe == null;
    });
  }

  /// The recipe for [_portions], always worked out from the recipe itself.
  OpenMeal _scaled(OpenMeal recipe) {
    final portions = _portions ?? recipe.portions;
    if (portions == recipe.portions) return recipe;
    final meal = recipe.scaledTo((
      portions: portions,
      // Still for whole days, or no longer for days.
      mealsPerDay: switch (recipe.mealsPerDay) {
        final meals? when portions % meals == 0 => meals,
        _ => null,
      },
    ), units: AppTexts.of(context).units);
    final own = _ownNow;
    return own.isEmpty
        ? meal
        : meal.withIngredients([
            for (final it in meal.ingredients)
              switch (own[it.id]) {
                final mine? => it.withAmount(mine.grams, mine.entered),
                null => it,
              },
          ]);
  }

  Map<String, OpenIngredient> get _ownNow => _own[_portions] ?? const {};

  void _open(Widget page) {
    if (isSaving || isHasty) return;
    // Otherwise it would go on with the number from before without a word.
    if (_portionsField.currentState case final it? when it.isWrong) {
      return it.show();
    }
    openPage(context, page);
  }

  void _openIngredient(String name, OpenMeal recipe, OpenIngredient it) {
    final portions = _portions!;
    _open(
      ScaledIngredientPage(
        name: name,
        recipe: recipe,
        meal: _scaled(recipe),
        ingredient: it,
        onAmount: (mine) => setState(() {
          final own = _own[portions] ??= {};
          mine == null ? own.remove(it.id) : own[it.id] = mine;
        }),
      ),
    );
  }

  /// Amounts that the user has changed are nowhere but here, so they are not
  /// dropped without a word.
  bool get _hasOwn => _own.values.any((it) => it.isNotEmpty);

  void _leave() {
    if (isSaving) return;
    if (!_hasOwn) return closePage(context);
    final portions = _ownNow.isNotEmpty
        ? _portions!
        : _own.entries.lastWhere((it) => it.value.isNotEmpty).key;
    openPage(
      context,
      LeaveScaledPage(
        title: _recipe!.name,
        portions: portions,
        onSave: () {
          final recipe = _recipe;
          if (!mounted || recipe == null) return;
          setState(() => _portions = portions);
          openPage(
            context,
            SaveScaledPage(
              recipe: recipe,
              scaled: _scaled(recipe.meal),
              pages: widget.pages,
            ),
          );
        },
        onDrop: () {
          if (mounted) closePage(context);
        },
      ),
    );
  }

  Future<void> _change({bool beginsWithNote = false}) async {
    if (isHasty) return;
    ({SavedRecipe recipe, Cooking changing})? begun;
    final isBegun = await save(
      () async => begun = await _recipes.change(widget.id),
    );
    if (!isBegun || !mounted) return begun?.changing.dispose();
    openPage(
      context,
      ChangeRecipePage(
        recipe: begun!.recipe,
        cooking: begun!.changing,
        pages: widget.pages,
        beginsWithNote: beginsWithNote,
      ),
      name: MealPage.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _recipe?.name ?? _recipes.nameOf(widget.id);
    return PopScope(
      canPop: !isSaving && !_hasOwn,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _leave();
      },
      child: FoodsGate(
        openFoods: widget.pages.openFoods,
        title: title,
        onBack: _leave,
        builder: (context, foods) => switch (_recipe) {
          final recipe? => _page(context, foods, recipe),
          null when _isUnread => _problem(context, title),
          null => WaitingPage(title: title, onBack: goBack),
        },
      ),
    );
  }

  Widget _problem(BuildContext context, String title) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: title,
      onBack: goBack,
      foot: [
        AppButton(
          texts.tryAgain,
          kind: ButtonKind.secondary,
          onTap: () => unawaited(_read()),
        ),
      ],
      children: [
        AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
      ],
    );
  }

  Widget _page(BuildContext context, FoodCatalogue foods, SavedRecipe recipe) {
    final texts = AppTexts.of(context);
    final (:name, meal: original, :isChanged) = recipe;
    final meal = _scaled(original);
    final isScaled = meal.portions != original.portions;
    final own = isScaled ? _ownNow : const <String, OpenIngredient>{};
    void writeNote() => unawaited(_change(beginsWithNote: true));
    return AppPage(
      title: name,
      onBack: _leave,
      action: IconAction(
        AppIcons.more,
        label: texts.moreForRecipe,
        onTap: () => _open(RecipeMenuPage(recipe: recipe, pages: widget.pages)),
      ),
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        ButtonPair(
          isScaled
              ? AppButton(
                  texts.save,
                  kind: ButtonKind.secondary,
                  onTap: () => _open(
                    SaveScaledPage(
                      recipe: recipe,
                      scaled: meal,
                      pages: widget.pages,
                    ),
                  ),
                )
              : AppButton(
                  isChanged ? texts.goOnChanging : texts.change,
                  kind: ButtonKind.secondary,
                  onTap: () => unawaited(_change()),
                ),
          AppButton(
            texts.cookedIt,
            onTap: () => _open(
              CookedPage(
                recipe: (name: name, meal: meal, isChanged: isChanged),
                pages: widget.pages,
              ),
            ),
          ),
        ),
      ],
      children: [
        if (isChanged) AppNote(texts.changesNotSavedText, icon: AppIcons.edit),
        // As high for every number, also if the chart needs less room without an
        // amount of the user's: the buttons below are tapped several times in a
        // row.
        KeptHeight(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.gap,
            children: [
              PortionBox(
                meal,
                label: texts.onePortionHas,
                mealsPerDay: original.mealsPerDay,
              ),
              if (widget.pages.targets.current case final target?
                  when target.hasMeal)
                MealTargetBox(meal.portion, target: target),
            ],
          ),
        ),
        CountStepper(
          texts.portionsName,
          key: _portionsField,
          text: texts.recipeIsFor(original.portions),
          showsText: isScaled,
          value: meal.portions,
          onChanged: (portions) => setState(() => _portions = portions),
        ),
        if (meal.mealsPerDay != null) DaysRow(meal),
        AppButton(
          texts.seeAllValues,
          kind: ButtonKind.link,
          onTap: () => _open(NutrientsPage.ofRecipe(meal)),
        ),
        if (meal.finishedGrams case final grams?)
          ...finishedWeight(texts, meal, grams, isGym: GymView.of(context))
        else if (original.finishedGrams != null)
          AppRow(
            texts.finishedWeight,
            text: texts.weightNotForThis,
            isLast: true,
          ),
        MealIngredients(
          meal,
          foods,
          own: own.keys.toSet(),
          onTap: !isScaled
              ? null
              : (it) =>
                    _openIngredient(ingredientName(foods, it), original, it),
        ),
        if (meal.portions > original.portions)
          AppNote(switch (wholeTimes(original, meal)) {
            final times? => texts.oilTimes(texts.number(times)),
            null => texts.oilLess,
          }),
        if (own.isEmpty && _hasOwn) AppNote(texts.amountsOfOther),
        if (original.note case final note?)
          NoteSection(
            note,
            title: name,
            hint: isScaled ? texts.noteAsWritten : null,
            onChange: writeNote,
          )
        else
          AppButton(texts.addNote, kind: ButtonKind.link, onTap: writeNote),
      ],
    );
  }
}

/// What else can be done with a recipe. Step M7.2 of docs/BUILD_PLAN.md adds a
/// row.
class RecipeMenuPage extends StatefulWidget {
  const RecipeMenuPage({super.key, required this.recipe, required this.pages});

  final SavedRecipe recipe;
  final MealPages pages;

  @override
  State<RecipeMenuPage> createState() => _RecipeMenuPageState();
}

class _RecipeMenuPageState extends State<RecipeMenuPage> with Saving {
  String get _id => widget.recipe.meal.id;
  Recipes get _recipes => widget.pages.recipes;

  void _rename() {
    if (isSaving || isHasty) return;
    final texts = AppTexts.of(context);
    openPage(
      context,
      RecipeNamePage<void>(
        title: texts.rename,
        label: texts.newName,
        initialName: widget.recipe.name,
        meal: widget.recipe.meal,
        openFoods: widget.pages.openFoods,
        store: (name) => _recipes.rename(_id, name),
        onStored: (from, _) => closeUntil(from, RecipePage.name),
        cancel: texts.cancel,
        onCancel: closePage,
      ),
    );
  }

  void _putInFolder() {
    if (isSaving || isHasty) return;
    openPage(
      context,
      WhichFolderPage(
        pages: widget.pages,
        moving: {_id},
        name: widget.recipe.name,
        onDone: (from) => closeUntil(from, RecipePage.name),
      ),
    );
  }

  void _send() {
    if (isSaving || isHasty) return;
    widget.pages.openSend(context, PickedRecipes({_id}));
  }

  /// Opens the copy, whose title says that it is one.
  Future<void> _copy() async {
    if (isHasty) return;
    final name = AppTexts.of(context).nameOfCopy(widget.recipe.name);
    late final String copy;
    final isCopied = await save(
      () async => copy = await _recipes.copy(_id, name),
    );
    if (isCopied && mounted) widget.pages.showRecipe(context, copy);
  }

  void _delete() {
    if (isSaving || isHasty) return;
    final texts = AppTexts.of(context);
    final messenger = ScaffoldMessenger.of(context);
    openPage(
      context,
      DeletePage(
        title: widget.recipe.name,
        question: texts.deleteRecipe,
        note: widget.recipe.isChanged ? texts.changesGoAlong : null,
        onDelete: () => _recipes.delete(_id),
        onDone: (from) {
          // Back into the folder, if it was opened from there.
          closeUntil(from, FolderPage.name);
          showNotice(messenger, (texts) => texts.recipeDeleted);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      AppPage(
        title: widget.recipe.name,
        onBack: goBack,
        foot: [
          AppButton(
            texts.delete,
            kind: ButtonKind.secondary,
            icon: AppIcons.bin,
            isWarning: true,
            onTap: _delete,
          ),
          AppText(
            texts.canGetItBack,
            AppTextStyle.note,
            color: context.colors.muted,
            align: TextAlign.center,
          ),
        ],
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppRow(texts.rename, icon: AppIcons.edit, onTap: _rename),
              AppRow(
                texts.putInFolder,
                text: switch (_recipes.folderOf(_id)) {
                  final folder? => texts.nowInFolder(folder.name),
                  null => null,
                },
                icon: AppIcons.folder,
                onTap: _putInFolder,
              ),
              AppRow(texts.sendRecipe, icon: AppIcons.share, onTap: _send),
              AppRow(
                texts.makeCopy,
                text: texts.makeCopyText,
                icon: AppIcons.copy,
                hasArrow: false,
                isLast: true,
                onTap: () => unawaited(_copy()),
              ),
            ],
          ),
          if (saveProblem case final problem?) NotSavedNote(problem),
        ],
      ),
    );
  }
}
