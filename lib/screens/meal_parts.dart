// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/gym_view.dart';
import '../app/meal_chart.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/energy_shares.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/meal_chart_view.dart';
import 'finished_page.dart';
import 'ingredient_page.dart';
import 'nutrients_page.dart';

/// What the pages of a meal, a recipe and a cooked pot have in common.

/// What is in an unfinished [meal], in a word or two.
String contentOf(AppTexts texts, OpenMeal meal) => meal.ingredients.isEmpty
    ? texts.note
    : texts.foodsInMeal(meal.ingredients.length);

/// The box with the calories of [values], which [label] stands above, with
/// where they come from and the grams of carbohydrates, fat and protein.
class ValuesBox extends StatelessWidget {
  const ValuesBox(
    this.values, {
    super.key,
    required this.label,
    this.chart,
    this.more = const [],
  });

  final Nutrients values;
  final String label;

  /// What the chart is drawn from, if part of the [values] has only calories: it
  /// would look like something else than carbohydrates, fat and protein.
  final Nutrients? chart;

  /// Stands below, in [AppColors.onHero].
  final List<Widget> more;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.onHero;
    final chart = this.chart ?? values;
    String shown(Nutrient nutrient) => texts.shownServing(values, nutrient);
    return AppBox(
      isHero: true,
      children: [
        CaloriesNumber(
          values,
          label: label,
          shownFor: ShownFor.serving,
          style: AppTextStyle.heroNumber,
          labelColor: color,
          color: color,
        ),
        MealChartView(
          MealChartChoice.of(context),
          shares: EnergyShares.of(
            calories: chart[Nutrient.calories],
            carbs: chart[Nutrient.carbohydrates],
            fat: chart[Nutrient.fat],
            protein: chart[Nutrient.protein],
            alcohol: chart[Nutrient.alcohol],
            fibre: chart[Nutrient.fibre],
          ),
          carbs: shown(Nutrient.carbohydrates),
          fat: shown(Nutrient.fat),
          protein: shown(Nutrient.protein),
          alcohol: shown(Nutrient.alcohol),
        ),
        ...more,
      ],
    );
  }
}

/// The calories, with the protein before them in the gym view.
String _values(BuildContext context, Nutrients nutrients) => GymView.of(context)
    ? AppTexts.of(context).values(nutrients, isGym: true)
    : AppTexts.of(context).shownServing(nutrients, Nutrient.calories);

/// What one portion has.
class PortionBox extends StatelessWidget {
  const PortionBox(this.meal, {super.key, this.label, this.mealsPerDay});

  final OpenMeal meal;

  /// Says how many portions there are if it is null.
  final String? label;

  /// How many portions are eaten a day, if that also holds for a [meal] with
  /// other portions.
  final int? mealsPerDay;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.onHero;
    return ValuesBox(
      meal.portion,
      label: label ?? texts.portionHas(meal.portions),
      more: [
        if (mealsPerDay ?? meal.mealsPerDay case final meals?) ...[
          // Room above, as below the line.
          const SizedBox.shrink(),
          ColoredBox(
            color: color.withValues(alpha: 0.4),
            child: const SizedBox(
              width: double.infinity,
              height: AppSizes.line,
            ),
          ),
          MergeSemantics(
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSizes.gap,
                children: [
                  AppText(
                    texts.perDayPortions(meals),
                    AppTextStyle.label,
                    color: color,
                  ),
                  AppText(
                    _values(context, meal.perDay ?? meal.portion.scaled(meals)),
                    AppTextStyle.macroNumber,
                    color: color,
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The number of portions of a meal that is cooked for several days, and which
/// days those are. [onTap] changes it.
class DaysRow extends StatelessWidget {
  const DaysRow(this.meal, {super.key, this.onTap});

  final OpenMeal meal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final meals = texts.mealsEachDay(meal.mealsPerDay!);
    return AppRow(
      texts.portions(meal.portions),
      text: switch (meal.days) {
        final days? => '${texts.dayCount(days)}, $meals',
        // Never a rounded number of days.
        null => '$meals, ${texts.noWholeDays}',
      },
      changeLabel: texts.change,
      onTap: onTap,
    );
  }
}

/// Stands above the ingredients. They are the whole pot, unlike the big number
/// above, and this is what they add up to.
class PotTotal extends StatelessWidget {
  const PotTotal(this.meal, {super.key});

  final OpenMeal meal;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: AppSizes.smallGap),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSizes.gap,
          children: [
            AppText(AppTexts.of(context).inThePot, AppTextStyle.sectionTitle),
            AppText(_values(context, meal.total), AppTextStyle.label),
          ],
        ),
      ),
    ),
  );
}

/// The right end of an ingredient's row, for its [AppRow.trailing].
class AmountAndCalories extends StatelessWidget {
  const AmountAndCalories({
    super.key,
    required this.grams,
    required this.calories,
    this.isScaled = false,
  });

  final String grams;

  /// Null in the gym view, where they stand below the name, behind the protein.
  final String? calories;

  /// Whether the amount is another one than in the recipe.
  final bool isScaled;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // Beside the name of the food it takes no more than this.
    constraints: BoxConstraints(maxWidth: context.hasLargeText ? 1000 : 170),
    child: Wrap(
      alignment: context.hasLargeText ? WrapAlignment.start : WrapAlignment.end,
      spacing: AppSizes.gap,
      children: [
        AppText(
          grams,
          AppTextStyle.label,
          color: isScaled
              ? context.colors.accent
              : calories == null
              ? context.colors.ink
              : context.colors.muted,
          align: context.hasLargeText ? TextAlign.start : TextAlign.end,
        ),
        if (calories case final calories?)
          AppText(calories, AppTextStyle.label),
      ],
    ),
  );
}

/// Calories and protein in one line, or below each other. In the gym view the
/// protein comes first.
class ServingValues extends StatelessWidget {
  const ServingValues(this.label, this.values, {super.key});

  final String label;
  final Nutrients values;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    if (GymView.of(context)) {
      return MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [AppText(label, AppTextStyle.label), GymValues(values)],
        ),
      );
    }
    final protein = roundForDisplay(
      values[Nutrient.protein],
      Nutrient.protein,
      ShownFor.serving,
    );
    final amount = texts.shownAmount(protein, Nutrient.protein.unit);
    return MergeSemantics(
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSizes.gap,
          children: [
            AppText(label, AppTextStyle.label),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSizes.gap,
              children: [
                AppText(
                  texts.shownServing(values, Nutrient.calories),
                  AppTextStyle.macroNumber,
                ),
                AppText(
                  protein is ShownNumber
                      ? texts.proteinOf(amount)
                      : '${texts.protein}: $amount',
                  AppTextStyle.rowText,
                  color: context.colors.muted,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// All that a meal is, only to look at: what a portion has and what is in the
/// pot. [onOpen] opens the page with all values.
List<Widget> mealContents(
  BuildContext context,
  OpenMeal meal,
  FoodCatalogue foods, {
  required void Function(Widget page) onOpen,
}) {
  final texts = AppTexts.of(context);
  return [
    PortionBox(meal),
    if (meal.mealsPerDay != null) DaysRow(meal),
    AppButton(
      texts.seeAllValues,
      kind: ButtonKind.link,
      onTap: () => onOpen(NutrientsPage.ofRecipe(meal)),
    ),
    if (meal.finishedGrams case final grams?)
      ...finishedWeight(texts, meal, grams, isGym: GymView.of(context)),
    MealIngredients(meal, foods),
  ];
}

/// The weight of the finished meal, only to look at.
List<Widget> finishedWeight(
  AppTexts texts,
  OpenMeal meal,
  double grams, {
  required bool isGym,
}) => [
  AppRow(
    texts.finishedWeight,
    text: [
      texts.enteredGrams(grams),
      if (meal.canWeigh(grams))
        texts.valuesPer100Grams(
          meal.per100GramsIf(grams),
          isGym: isGym,
          isInside: true,
        ),
    ].join(', '),
    isLast: true,
  ),
  if (!meal.canWeigh(grams)) const ImpossibleWeight(),
];

/// What is in the pot. With [onTap] the amounts are other ones than in the
/// recipe, and one can be changed.
class MealIngredients extends StatelessWidget {
  const MealIngredients(
    this.meal,
    this.foods, {
    super.key,
    this.onTap,
    this.own = const {},
  });

  final OpenMeal meal;
  final FoodCatalogue foods;
  final void Function(OpenIngredient ingredient)? onTap;

  /// The ids of those whose amount the user has chosen.
  final Set<String> own;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isGym = GymView.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PotTotal(meal),
        for (final (index, it) in meal.ingredients.indexed)
          AppRow(
            key: ValueKey(it.id),
            ingredientName(foods, it),
            text: switch ([
              if (isGym) texts.values(it.ingredient.nutrients, isGym: true),
              if (own.contains(it.id)) texts.yourAmount,
            ]) {
              [] => null,
              final lines => lines.join('\n'),
            },
            isLast: index == meal.ingredients.length - 1,
            hasArrow: onTap != null,
            trailing: AmountAndCalories(
              grams: onTap == null
                  ? texts.shownAmountOf(it.grams, it.entered, isGym: isGym)
                  : texts.simpleAmount(it.grams, isGym ? null : it.entered),
              calories: isGym
                  ? null
                  : texts.shownServing(
                      it.ingredient.nutrients,
                      Nutrient.calories,
                    ),
              isScaled: onTap != null,
            ),
            onTap: switch (onTap) {
              final onTap? => () => onTap(it),
              null => null,
            },
          ),
      ],
    );
  }
}
