// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'foods_gate.dart';
import 'ingredient_page.dart';
import 'saving.dart';

/// Makes the open meal a recipe with a name.
class SaveRecipePage extends StatelessWidget {
  const SaveRecipePage({
    super.key,
    required this.cooking,
    required this.recipes,
    required this.openFoods,
    required this.onSaved,
  });

  final Cooking cooking;
  final Recipes recipes;
  final OpenFoods openFoods;

  /// Gets the context of this page and the id of the recipe.
  final void Function(BuildContext context, String id) onSaved;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // Still there while the page closes, when the meal is a recipe already.
    final meal = cooking.meal;
    return RecipeNamePage<String>(
      title: texts.saveRecipe,
      label: texts.recipeName,
      meal: meal,
      openFoods: openFoods,
      hint: [
        if (meal != null) ...[
          texts.recipeRemembers(meal.portions),
          if (meal.finishedGrams case final grams?)
            texts.recipeRemembersWeight(texts.enteredGrams(grams)),
        ],
      ].join(' '),
      store: (name) => recipes.save(cooking, name),
      onStored: onSaved,
      cancel: texts.dontSave,
      // The meal stays the open one, which the first page shows.
      onCancel: closeToFirst,
    );
  }
}

/// Asks for the name of a recipe with [meal] in it.
class RecipeNamePage<T> extends StatefulWidget {
  const RecipeNamePage({
    super.key,
    required this.title,
    required this.label,
    this.initialName = '',
    required this.meal,
    required this.openFoods,
    this.hint = '',
    required this.store,
    required this.onStored,
    required this.cancel,
    required this.onCancel,
  });

  final String title;

  /// Above the field.
  final String label;
  final String initialName;

  /// For the suggestion if the field stays empty.
  final OpenMeal? meal;
  final OpenFoods openFoods;

  /// Below the field.
  final String hint;

  /// Gets the name, never an empty one.
  final Future<T> Function(String name) store;
  final void Function(BuildContext context, T result) onStored;

  /// The text of the other button.
  final String cancel;
  final void Function(BuildContext context) onCancel;

  @override
  State<RecipeNamePage<T>> createState() => _RecipeNamePageState<T>();
}

class _RecipeNamePageState<T> extends State<RecipeNamePage<T>> with Saving {
  late final _controller = TextEditingController(text: widget.initialName);

  /// Longer than anybody needs, but a pasted page is no name. The present name
  /// can be longer, for example that of a copy, and is not cut off.
  late final _mostLetters = math.max(100, widget.initialName.characters.length);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _typed => _controller.text.trim();

  Future<void> _save(String suggestion) async {
    final name = _typed.isEmpty ? suggestion : _typed;
    late final T result;
    final isSaved = await save(() async => result = await widget.store(name));
    if (isSaved && mounted) widget.onStored(context, result);
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    FoodsGate(
      openFoods: widget.openFoods,
      title: widget.title,
      onBack: goBack,
      builder: (context, foods) {
        final texts = AppTexts.of(context);
        final suggestion = _suggestedName(texts, foods, widget.meal);
        void done() => unawaited(_save(suggestion));
        return AppPage(
          title: widget.title,
          onBack: goBack,
          foot: [
            if (saveProblem case final problem?) NotSavedNote(problem),
            AppButton(texts.save, onTap: done),
            AppButton(
              widget.cancel,
              kind: ButtonKind.quiet,
              onTap: () {
                if (!isSaving) widget.onCancel(context);
              },
            ),
          ],
          children: [
            AppField(
              widget.label,
              controller: _controller,
              hasFocusAtFirst: true,
              action: TextInputAction.done,
              inputFormatters: [LengthLimitingTextInputFormatter(_mostLetters)],
              onChanged: (_) => setState(() {}),
              onDone: done,
            ),
            if (_typed.isEmpty)
              AppText(
                texts.withoutName(suggestion),
                AppTextStyle.body,
                color: context.colors.muted,
              ),
            if (widget.hint.isNotEmpty)
              AppText(
                widget.hint,
                AppTextStyle.body,
                color: context.colors.muted,
              ),
          ],
        );
      },
    ),
  );
}

/// What a recipe is called if nobody names it: after its first food, because a
/// list full of "New recipe" would help nobody.
String _suggestedName(AppTexts texts, FoodCatalogue foods, OpenMeal? meal) {
  final ingredients = meal?.ingredients ?? const <OpenIngredient>[];
  if (ingredients.isEmpty) return texts.newRecipe;
  final first = ingredientName(foods, ingredients.first);
  // The same food twice is one.
  final others =
      {for (final it in ingredients) (it.foodSource, it.foodKey)}.length - 1;
  return others == 0 ? first : texts.suggestedName(first, others);
}
