// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/meal_chart.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/energy_shares.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/meal_chart_view.dart';

/// What the page of a meal and that of a recipe have in common.

/// What one portion has.
class PortionBox extends StatelessWidget {
  const PortionBox(this.meal, {super.key});

  final OpenMeal meal;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.onHero;
    final portion = meal.portion;
    String shown(Nutrient nutrient) => texts.shownServing(portion, nutrient);
    return AppBox(
      isHero: true,
      children: [
        CaloriesNumber(
          portion,
          label: texts.portionHas(meal.portions),
          shownFor: ShownFor.serving,
          style: AppTextStyle.heroNumber,
          labelColor: color,
          color: color,
        ),
        MealChartView(
          MealChartChoice.of(context),
          shares: EnergyShares.of(
            calories: portion[Nutrient.calories],
            carbs: portion[Nutrient.carbohydrates],
            fat: portion[Nutrient.fat],
            protein: portion[Nutrient.protein],
            alcohol: portion[Nutrient.alcohol],
            fibre: portion[Nutrient.fibre],
          ),
          carbs: shown(Nutrient.carbohydrates),
          fat: shown(Nutrient.fat),
          protein: shown(Nutrient.protein),
          alcohol: shown(Nutrient.alcohol),
        ),
        if (meal.perDay case final perDay?) ...[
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
                    texts.perDayPortions(meal.mealsPerDay!),
                    AppTextStyle.label,
                    color: color,
                  ),
                  AppText(
                    texts.shownServing(perDay, Nutrient.calories),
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
/// above, and this is what their calories add up to.
class PotTotal extends StatelessWidget {
  const PotTotal(this.calories, {super.key});

  final String calories;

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
            AppText(calories, AppTextStyle.label),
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
  });

  final String grams;
  final String calories;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    // Beside the name of the food it takes no more than this.
    constraints: BoxConstraints(maxWidth: context.hasLargeText ? 1000 : 170),
    child: Wrap(
      alignment: context.hasLargeText ? WrapAlignment.start : WrapAlignment.end,
      spacing: AppSizes.gap,
      children: [
        AppText(grams, AppTextStyle.label, color: context.colors.muted),
        AppText(calories, AppTextStyle.label),
      ],
    ),
  );
}
