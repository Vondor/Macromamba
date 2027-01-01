// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/own_food_store.dart';
import '../domain/label_check.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'saving.dart';

/// The questions of the form for an own food, each a page of its own. Where
/// "Save" was on the form, no button stores something questionable: a hasty
/// second tap would hit it.

Widget _picture(AppIcons icon, Color color) => Align(
  alignment: AlignmentDirectional.centerStart,
  child: AppIcon(icon, size: AppSizes.bigIcon, color: color),
);

/// Asks once whether values that look wrong are right.
class DoubtsPage extends StatelessWidget {
  const DoubtsPage({
    super.key,
    required this.name,
    required this.doubts,
    required this.values,
    required this.onRight,
  });

  /// That of the food.
  final String name;
  final List<LabelDoubt> doubts;

  /// What the doubts are about.
  final Nutrients values;

  /// Called when this page is closed.
  final VoidCallback onRight;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: name,
      onBack: () => closePage(context),
      isCentered: true,
      foot: [
        AppButton(
          texts.saveAnyway,
          kind: ButtonKind.secondary,
          onTap: () {
            if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
            closePage(context);
            onRight();
          },
        ),
        AppButton(texts.checkAgain, onTap: () => closePage(context)),
      ],
      children: [
        _picture(AppIcons.warning, context.colors.warning),
        AppHeading(texts.isThatRight),
        for (final doubt in doubts)
          AppText(_text(texts, doubt), AppTextStyle.lead),
      ],
    );
  }

  String _text(AppTexts texts, LabelDoubt doubt) {
    String calories(double value) => texts.kilocalories(texts.number(value));
    final typed = switch (values[Nutrient.calories]) {
      KnownAmount(:final value) => calories(value),
      _ => texts.unknown,
    };
    return switch (doubt) {
      TooMuchInIt(:final grams) => texts.tooMuchInIt(
        // Rounded up, or it could say that 100 g are more than 100 g.
        texts.grams(
          texts.shortNumber(((grams - 1e-9) * 10).ceilToDouble() / 10),
        ),
      ),
      MoreSugarThanCarbs() => texts.moreSugarThanCarbs,
      MoreSaturatedThanFat() => texts.moreSaturatedThanFat,
      LooksLikeKilojoules() => texts.looksLikeKilojoules,
      MaybeKilojoules() => texts.maybeKilojoules,
      ImpossibleCalories() => texts.impossibleCalories,
      TooManyCalories(:final expected) => texts.tooManyCalories(
        typed,
        calories(expected),
      ),
      TooFewCalories(:final expected) => texts.tooFewCalories(
        typed,
        calories(expected),
      ),
    };
  }
}

/// Asks before what was typed is thrown away.
class LeaveFormPage extends StatelessWidget {
  const LeaveFormPage({super.key, required this.onLeave});

  /// Called when this page is closed.
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      isCentered: true,
      foot: [
        AppButton(texts.goOnTyping, onTap: () => closePage(context)),
        AppButton(
          texts.dontSave,
          kind: ButtonKind.secondary,
          onTap: () {
            if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
            closePage(context);
            onLeave();
          },
        ),
      ],
      children: [
        _picture(AppIcons.edit, context.colors.accent),
        AppHeading(texts.notSavedYet),
        AppText(texts.notSavedYetText, AppTextStyle.lead),
      ],
    );
  }
}

/// Such as "This food is in 3 recipes", or null if it is nowhere.
String? _whereItIs(AppTexts texts, FoodUsers users) =>
    switch ((users.recipes.length, users.isInOpenMeal)) {
      (0, false) => null,
      (0, true) => texts.inOpenMeal,
      (final count, false) => texts.inRecipes(count),
      (final count, true) => texts.inRecipesAndMeal(count),
    };

/// The names of the first three recipes, and how many more there are.
String _recipeNames(AppTexts texts, List<String> recipes) {
  final names = recipes.take(3).join('; ');
  final rest = recipes.length - 3;
  return rest > 0 ? texts.namesAndMore(names, rest) : names;
}

/// Says what a changed food is in, and asks whether to change it there too.
class FoodUsedPage extends StatefulWidget {
  const FoodUsedPage({
    super.key,
    required this.name,
    required this.users,
    required this.onChange,
    required this.onNew,
    required this.onDone,
  });

  /// The one the food had until now.
  final String name;
  final FoodUsers users;
  final Future<OwnFood> Function() onChange;
  final Future<OwnFood> Function() onNew;

  /// Called when this page is closed, with what was stored.
  final ValueChanged<OwnFood> onDone;

  @override
  State<FoodUsedPage> createState() => _FoodUsedPageState();
}

class _FoodUsedPageState extends State<FoodUsedPage> with Saving {
  Future<void> _answer(Future<OwnFood> Function() store) async {
    late final OwnFood saved;
    final isSaved = await save(() async => saved = await store());
    if (!isSaved || !mounted) return;
    closePage(context);
    widget.onDone(saved);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final recipes = widget.users.recipes;
    return stayWhileSaving(
      AppPage(
        title: widget.name,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.changeEverywhere,
            onTap: () => unawaited(_answer(widget.onChange)),
          ),
          AppButton(
            texts.saveAsNew,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_answer(widget.onNew)),
          ),
          AppButton(texts.cancel, kind: ButtonKind.quiet, onTap: goBack),
        ],
        children: [
          AppHeading(_whereItIs(texts, widget.users) ?? ''),
          if (recipes.isNotEmpty)
            AppText(_recipeNames(texts, recipes), AppTextStyle.lead),
          AppText(
            texts.changesThereToo,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        ],
      ),
    );
  }
}

/// Asks before a food is deleted, and says what becomes of what it is in.
class DeleteFoodPage extends StatefulWidget {
  const DeleteFoodPage({
    super.key,
    required this.name,
    required this.users,
    this.hasProductBehind = false,
    required this.onDelete,
    required this.onDone,
  });

  final String name;
  final FoodUsers users;

  /// Whether the scanned product that it is a correction of counts again then.
  final bool hasProductBehind;
  final Future<void> Function() onDelete;

  /// Called when this page is closed and the food is gone.
  final VoidCallback onDone;

  @override
  State<DeleteFoodPage> createState() => _DeleteFoodPageState();
}

class _DeleteFoodPageState extends State<DeleteFoodPage> with Saving {
  @override
  void initState() {
    super.initState();
    // "Delete" leads here, and stood about where it stands on this page.
    beginHasty();
  }

  Future<void> _delete() async {
    if (isHasty) return;
    final isDone = await save(widget.onDelete);
    if (!isDone || !mounted) return;
    closePage(context);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final whereItIs = _whereItIs(texts, widget.users);
    return stayWhileSaving(
      AppPage(
        title: widget.name,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(texts.delete, onTap: () => unawaited(_delete())),
          AppButton(texts.keepIt, kind: ButtonKind.secondary, onTap: goBack),
        ],
        children: [
          _picture(AppIcons.bin, context.colors.warning),
          AppHeading(texts.deleteFood),
          if (whereItIs != null)
            AppText('$whereItIs. ${texts.staysThere}', AppTextStyle.lead),
          AppText(
            widget.hasProductBehind
                ? texts.productCountsAgain
                : texts.notFoundAnyMore,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        ],
      ),
    );
  }
}
