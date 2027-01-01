// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/recipe_store.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'foods_gate.dart';
import 'ingredient_page.dart';
import 'meal_page.dart';
import 'meal_pages.dart';
import 'note_page.dart';
import 'recipe_page.dart';
import 'saving.dart';

/// The page of the meal for a saved recipe. What is changed there is stored at
/// once, but apart from the recipe, which only takes it over with "Save" or
/// "Keep them". The open meal of the tab Cook is not touched.
class ChangeRecipePage extends StatefulWidget {
  const ChangeRecipePage({
    super.key,
    required this.recipe,
    required this.cooking,
    required this.pages,
    this.beginsWithNote = false,
  });

  /// As it is without the changes.
  final SavedRecipe recipe;

  /// The changes. This page disposes of it.
  final Cooking cooking;
  final MealPages pages;

  /// Whether the user wants to write the note. If nothing else was changed
  /// before, there is only that to do then.
  final bool beginsWithNote;

  @override
  State<ChangeRecipePage> createState() => _ChangeRecipePageState();
}

class _ChangeRecipePageState extends State<ChangeRecipePage> {
  var _isLeaving = false;

  late var _recipe = widget.recipe;

  String get _id => widget.recipe.meal.id;

  @override
  void initState() {
    super.initState();
    widget.pages.ownFoods.foods.addFollower(_foodChanged);
    if (!widget.beginsWithNote || _isOnlyNote) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      openPage(
        context,
        WriteNotePage(cooking: widget.cooking, title: widget.recipe.name),
      );
    });
  }

  /// The changes from before would be saved with the note otherwise, without a
  /// word.
  bool get _isOnlyNote => widget.beginsWithNote && !widget.recipe.isChanged;

  /// The recipe has taken over the new values of the food as its changes have,
  /// so that is no difference between them.
  Future<void> _foodChanged(OwnFood food, {Food? before}) async {
    await widget.cooking.foodChanged(food, before: before);
    final recipe = await widget.pages.recipes.read(_id);
    if (mounted) setState(() => _recipe = recipe);
  }

  @override
  void dispose() {
    widget.pages.ownFoods.foods.removeFollower(_foodChanged);
    widget.cooking.dispose();
    super.dispose();
  }

  RecipeChanges get _changes =>
      RecipeChanges(from: _recipe.meal, to: widget.cooking.meal!);

  /// "Save" without any change is no edit of the recipe.
  Future<void> _keep() => _changes.isEmpty
      ? _forget()
      : widget.pages.recipes.keep(_id, widget.cooking);

  Future<void> _forget() => widget.pages.recipes.forget(_id, widget.cooking);

  static void _toRecipe(BuildContext from) => closeUntil(from, RecipePage.name);

  Future<void> _leave(BuildContext from) async {
    if (_isLeaving) return;
    final now = widget.cooking.meal;
    if (now == null) return _toRecipe(from);
    final changes = _changes;
    if (!changes.isEmpty) {
      return openPage(
        from,
        KeepChangesPage(
          name: widget.recipe.name,
          changes: changes,
          canKeep: now.ingredients.isNotEmpty,
          openFoods: widget.pages.openFoods,
          keep: _keep,
          forget: _forget,
          onDone: _toRecipe,
        ),
      );
    }
    _isLeaving = true;
    try {
      await _forget();
    } catch (_) {
      // Nothing is lost: the copy is the same as the recipe, and used again the
      // next time.
    }
    if (from.mounted) _toRecipe(from);
  }

  @override
  Widget build(BuildContext context) => _isOnlyNote
      ? WriteNotePage(
          title: widget.recipe.name,
          cooking: widget.cooking,
          store: _keep,
          onDone: _toRecipe,
          onLeave: (from) => unawaited(_leave(from)),
        )
      : MealPage(
          title: widget.recipe.name,
          isRecipe: true,
          cooking: widget.cooking,
          openFoods: widget.pages.openFoods,
          ownFoods: widget.pages.ownFoods,
          targets: widget.pages.targets,
          onAdd: (from, foods) =>
              widget.pages.addFood(from, foods, widget.cooking),
          store: _keep,
          onSave: _toRecipe,
          onLeave: (from) => unawaited(_leave(from)),
        );
}

/// Asks somebody who leaves a changed recipe what to do with the changes.
class KeepChangesPage extends StatefulWidget {
  const KeepChangesPage({
    super.key,
    required this.name,
    required this.changes,
    required this.canKeep,
    required this.openFoods,
    required this.keep,
    required this.forget,
    required this.onDone,
  });

  /// That of the recipe.
  final String name;
  final RecipeChanges changes;

  /// Not if nothing is left in the pot.
  final bool canKeep;
  final OpenFoods openFoods;
  final Future<void> Function() keep;
  final Future<void> Function() forget;

  /// Gets the context of this page, after one of the two.
  final void Function(BuildContext context) onDone;

  @override
  State<KeepChangesPage> createState() => _KeepChangesPageState();
}

class _KeepChangesPageState extends State<KeepChangesPage> with Saving {
  Future<void> _answer(Future<void> Function() store) async {
    final isStored = await save(store);
    if (isStored && mounted) widget.onDone(context);
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    FoodsGate(
      openFoods: widget.openFoods,
      title: widget.name,
      onBack: goBack,
      builder: _page,
    ),
  );

  Widget _page(BuildContext context, FoodCatalogue foods) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: widget.name,
      onBack: goBack,
      isCentered: true,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        if (widget.canKeep)
          AppButton(
            texts.keepThem,
            onTap: () => unawaited(_answer(widget.keep)),
          ),
        AppButton(
          texts.forgetThem,
          kind: ButtonKind.secondary,
          onTap: () => unawaited(_answer(widget.forget)),
        ),
        AppButton(texts.goOnCooking, kind: ButtonKind.quiet, onTap: goBack),
      ],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppIcon(
            AppIcons.edit,
            size: AppSizes.bigIcon,
            color: context.colors.accent,
          ),
        ),
        AppHeading(widget.canKeep ? texts.keepChanges : texts.recipeNeedsFood),
        for (final line
            in widget.canKeep
                ? _changes(texts, foods, widget.changes)
                : [texts.recipeNeedsFoodText])
          AppText(line, AppTextStyle.lead),
      ],
    );
  }

  /// One line for each kind of change.
  static List<String> _changes(
    AppTexts texts,
    FoodCatalogue foods,
    RecipeChanges changes,
  ) {
    String names(List<OpenIngredient> its) =>
        [for (final it in its) ingredientName(foods, it)].join('; ');
    return [
      if (changes.added.isNotEmpty) texts.addedFoods(names(changes.added)),
      if (changes.takenOut.isNotEmpty)
        texts.takenOutFoods(names(changes.takenOut)),
      if (changes.otherAmounts.isNotEmpty)
        texts.otherAmounts(names(changes.otherAmounts)),
      if (changes.otherValues.isNotEmpty)
        texts.otherValues(names(changes.otherValues)),
      if (changes.portions case (:final before, :final now))
        texts.otherPortions(now, before),
      if (changes.mealsPerDay case (:final now, :final days))
        switch ((now, days)) {
          (null, _) => texts.notForDays,
          (final meals?, null) => texts.mealsEachDay(meals),
          (final meals?, final days?) =>
            '${texts.dayCount(days)}, ${texts.mealsEachDay(meals)}',
        },
      if (changes.finishedGrams case (:final now))
        now == null
            ? texts.noWeightAnyMore
            : texts.otherWeight(texts.enteredGrams(now)),
      if (changes.note case (:final before, :final now))
        switch ((before, now)) {
          (null, _) => texts.noteAdded,
          (_, null) => texts.noteRemoved,
          _ => texts.noteChanged,
        },
    ];
  }
}
