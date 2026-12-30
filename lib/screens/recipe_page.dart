// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/cooking.dart';
import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/recipe_store.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'change_recipe_page.dart';
import 'cooked_page.dart';
import 'delete_page.dart';
import 'foods_gate.dart';
import 'meal_page.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'save_recipe_page.dart';
import 'saving.dart';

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
      _recipe = recipe;
      _isUnread = recipe == null;
    });
  }

  void _open(Widget page) {
    if (!isSaving && !isHasty) openPage(context, page);
  }

  Future<void> _change() async {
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
      ),
      name: MealPage.name,
    );
  }

  @override
  Widget build(BuildContext context) {
    final title = _recipe?.name ?? _recipes.nameOf(widget.id);
    return stayWhileSaving(
      FoodsGate(
        openFoods: widget.pages.openFoods,
        title: title,
        onBack: goBack,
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
    final (:name, :meal, :isChanged) = recipe;
    return AppPage(
      title: name,
      onBack: goBack,
      action: IconAction(
        AppIcons.more,
        label: texts.moreForRecipe,
        onTap: () => _open(RecipeMenuPage(recipe: recipe, pages: widget.pages)),
      ),
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        ButtonPair(
          AppButton(
            isChanged ? texts.goOnChanging : texts.change,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_change()),
          ),
          AppButton(
            texts.cookedIt,
            onTap: () => _open(CookedPage(recipe: recipe, pages: widget.pages)),
          ),
        ),
      ],
      children: [
        if (isChanged) AppNote(texts.changesNotSavedText, icon: AppIcons.edit),
        ...mealContents(context, meal, foods, onOpen: _open),
      ],
    );
  }
}

/// What else can be done with a recipe. Steps M4.4 and M7.2 of
/// docs/BUILD_PLAN.md each add their own row.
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
          closeToFirst(from);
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
