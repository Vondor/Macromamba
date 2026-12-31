// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/folder_store.dart';
import '../data/recipe_store.dart';
import '../domain/nutrition/amount.dart';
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
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'folder_choice_pages.dart';
import 'meal_pages.dart';

/// The tab with all saved recipes: the folders first, then those in none.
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

  void _begin() => widget.pages.beginRecipe(context);

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final typed = _controller.text.trim();
    final found = _recipes.find(typed);
    final folders = _recipes.findFolders(typed);
    return AppPage(
      title: texts.tabRecipes,
      // There is nothing to sort before there are recipes.
      moreAction: _recipes.isEmpty
          ? null
          : IconAction(
              AppIcons.more,
              label: texts.moreForRecipes,
              onTap: () =>
                  openPage(context, RecipesMenuPage(pages: widget.pages)),
            ),
      action: IconAction(AppIcons.plus, label: texts.newRecipe, onTap: _begin),
      list: _list(context, folders, found, isSearch: typed.isNotEmpty),
      children: [
        ...recipesUnread(texts, _recipes),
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
        if (!_recipes.isEmpty && found.isEmpty && folders.isEmpty)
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

  /// The search looks into all folders, so the recipes it finds stand in one
  /// list, below the folders with such a name.
  Widget _list(
    BuildContext context,
    List<RecipeFolder> folders,
    List<ListedRecipe> found, {
    required bool isSearch,
  }) {
    final texts = AppTexts.of(context);
    final others = isSearch ? found : _recipes.inFolder(null);
    final hasHeading = !isSearch && folders.isNotEmpty && others.isNotEmpty;
    return SliverMainAxisGroup(
      slivers: [
        if (folders.isNotEmpty)
          SliverSemantics(
            container: true,
            explicitChildNodes: true,
            liveRegion: isSearch,
            label: isSearch ? texts.folderCount(folders.length) : null,
            sliver: SliverList.builder(
              itemCount: folders.length,
              itemBuilder: (context, i) => AppRow(
                key: ValueKey(folders[i].id),
                folders[i].name,
                text: texts.recipeCount(folders[i].recipes),
                icon: AppIcons.folder,
                isLast:
                    i == folders.length - 1 && (hasHeading || others.isEmpty),
                onTap: () => widget.pages.openFolder(context, folders[i].id),
              ),
            ),
          ),
        if (hasHeading)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSizes.gap, bottom: 6),
              child: AppHeading(
                texts.withoutFolder,
                style: AppTextStyle.sectionTitle,
              ),
            ),
          ),
        RecipeRows(
          _recipes,
          found: others,
          isSearch: isSearch,
          showsFolder: isSearch,
          showsChanges: true,
          onTap: (it) => widget.pages.openRecipe(context, it.id),
        ),
      ],
    );
  }
}

/// Says on a page of recipes that they could not be read.
List<Widget> recipesUnread(AppTexts texts, Recipes recipes) => [
  if (recipes.problem != null) ...[
    AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
    AppButton(
      texts.tryAgain,
      kind: ButtonKind.secondary,
      onTap: () => unawaited(recipes.load()),
    ),
  ],
];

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
    this.showsFolder = false,
    this.showsChanges = false,
    this.ticked,
    required this.onTap,
  });

  final Recipes recipes;
  final List<ListedRecipe> found;
  final bool isSearch;

  /// Whether a row says which folder its recipe is in.
  final bool showsFolder;

  /// Whether a row says that its recipe has changes that are not saved.
  final bool showsChanges;

  /// The ids of those that are ticked, if that is what [onTap] is for.
  final Set<String>? ticked;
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
        itemBuilder: (context, i) {
          final it = found[i];
          final text = [
            if (recipes.isNamedTwice(it)) texts.portions(it.portions),
            _calories(texts, i),
            if (showsChanges && it.isChanged) texts.changesNotSaved,
          ].join('\n');
          final isLast = i == found.length - 1;
          return ticked == null
              ? AppRow(
                  key: ValueKey(it.id),
                  it.name,
                  text: text,
                  isLast: isLast,
                  onTap: () => onTap(it),
                )
              : TickRow(
                  key: ValueKey(it.id),
                  it.name,
                  text: text,
                  isTicked: ticked!.contains(it.id),
                  isLast: isLast,
                  onTap: () => onTap(it),
                );
        },
      ),
    );
  }

  /// The calories, behind the folder if that is wanted.
  String _calories(AppTexts texts, int i) {
    final amount = recipes.caloriesAt(found, i);
    if (showsFolder) {
      if (recipes.folder(found[i].folderId) case final folder?) {
        return texts.inFolder(folder.name, switch (amount) {
          // About as wide as what comes, or a long name would then need one
          // more line and move the rows below.
          null => texts.caloriesPerPortion('\u2007\u2007… kcal'),
          final amount => _known(texts, amount, texts.caloriesUnknownInside),
        });
      }
    }
    // For a moment only. The line keeps its place, so that nothing jumps.
    return amount == null ? '…' : _known(texts, amount, texts.caloriesUnknown);
  }

  static String _known(AppTexts texts, Amount amount, String unknown) {
    const calories = Nutrient.calories;
    final shown = roundForDisplay(amount, calories, ShownFor.serving);
    return shown is ShownUnknown
        ? unknown
        : texts.caloriesPerPortion(texts.shownAmount(shown, calories.unit));
  }
}
