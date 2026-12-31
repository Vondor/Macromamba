// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/recipe_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/waiting_page.dart';
import 'meal_pages.dart';

/// The tab with all saved recipes.
class RecipesPage extends StatefulWidget {
  const RecipesPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<RecipesPage> createState() => _RecipesPageState();
}

class _RecipesPageState extends State<RecipesPage> {
  final _controller = TextEditingController();

  Recipes get _recipes => widget.pages.recipes;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _recipes,
    builder: (context, _) => _recipes.isLoaded
        ? _page(context)
        : WaitingPage(title: AppTexts.of(context).tabRecipes),
  );

  /// This page works without the foods. If they are not open, the search says
  /// why.
  void _begin() {
    final opening = widget.pages.openFoods(
      Localizations.localeOf(context).languageCode,
    );
    if (opening is Future<FoodCatalogue>) opening.ignore();
    widget.pages.beginMeal(context, opening is FoodCatalogue ? opening : null);
  }

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final typed = _controller.text.trim();
    final found = _recipes.find(typed);
    return AppPage(
      title: texts.tabRecipes,
      action: IconAction(AppIcons.plus, label: texts.newRecipe, onTap: _begin),
      list: RecipeRows(
        _recipes,
        found: found,
        isSearch: typed.isNotEmpty,
        showsChanges: true,
        onTap: (it) => widget.pages.openRecipe(context, it.id),
      ),
      children: [
        if (_recipes.problem != null) ...[
          AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_recipes.load()),
          ),
        ],
        if (!_recipes.isEmpty)
          RecipeSearchField(
            controller: _controller,
            onChanged: () => setState(() {}),
          )
        else if (_recipes.problem == null) ...[
          const SizedBox(height: AppSizes.page),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.book,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          AppHeading(texts.noRecipes),
          AppText(texts.noRecipesText, AppTextStyle.lead),
          AppButton(texts.newRecipe, onTap: _begin),
        ],
        if (!_recipes.isEmpty && found.isEmpty)
          Semantics(
            liveRegion: true,
            child: AppHeading(
              texts.nothingFound(typed),
              style: AppTextStyle.pageTitle,
            ),
          ),
      ],
    );
  }
}

class RecipeSearchField extends StatelessWidget {
  const RecipeSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
  });

  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppField(
      texts.searchRecipes,
      controller: controller,
      hint: texts.searchRecipes,
      icon: AppIcons.search,
      action: TextInputAction.search,
      inputFormatters: [LengthLimitingTextInputFormatter(100)],
      onChanged: (_) => onChanged(),
    );
  }
}

/// The [found] recipes with the calories of a portion, for [AppPage.list]. Only
/// the rows in sight are built, and only for them the calories read.
class RecipeRows extends StatelessWidget {
  const RecipeRows(
    this.recipes, {
    super.key,
    required this.found,
    required this.isSearch,
    this.showsChanges = false,
    required this.onTap,
  });

  final Recipes recipes;
  final List<ListedRecipe> found;
  final bool isSearch;

  /// Whether a row says that its recipe has changes that are not saved.
  final bool showsChanges;
  final ValueChanged<ListedRecipe> onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    if (found.isEmpty) return const SliverToBoxAdapter();
    return SliverSemantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: isSearch,
      label: isSearch ? texts.recipesFound(found.length) : null,
      sliver: SliverList.builder(
        itemCount: found.length,
        itemBuilder: (context, i) => AppRow(
          key: ValueKey(found[i].id),
          found[i].name,
          text: [
            if (recipes.isNamedTwice(found[i]))
              texts.portions(found[i].portions),
            _calories(texts, i),
            if (showsChanges && found[i].isChanged) texts.changesNotSaved,
          ].join('\n'),
          isLast: i == found.length - 1,
          onTap: () => onTap(found[i]),
        ),
      ),
    );
  }

  String _calories(AppTexts texts, int i) {
    final amount = recipes.caloriesAt(found, i);
    // For a moment only. The line keeps its place, so that nothing jumps.
    if (amount == null) return '…';
    const calories = Nutrient.calories;
    final shown = roundForDisplay(amount, calories, ShownFor.serving);
    return shown is ShownUnknown
        ? texts.caloriesUnknown
        : texts.caloriesPerPortion(texts.shownAmount(shown, calories.unit));
  }
}
