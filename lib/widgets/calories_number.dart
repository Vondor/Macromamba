// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/gym_view.dart';
import '../app/theme.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import 'app_box.dart';
import 'app_text.dart';
import 'meal_bar.dart';

/// The calories of [nutrients] in large type, with [label] above them, in the
/// gym view below the protein. The screen reader reads all of it as one, and
/// again when a number changes.
class CaloriesNumber extends StatelessWidget {
  const CaloriesNumber(
    this.nutrients, {
    super.key,
    required this.label,
    required this.shownFor,
    this.style = AppTextStyle.boxNumber,
    this.labelColor,
    this.color,
  });

  final Nutrients nutrients;
  final String label;
  final ShownFor shownFor;
  final AppTextStyle style;

  /// [AppColors.muted] if not given.
  final Color? labelColor;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    const nutrient = Nutrient.calories;
    final calories = roundForDisplay(nutrients[nutrient], nutrient, shownFor);
    final isGym = GymView.of(context);
    final spoken = texts.shownAmount(calories, nutrient.unit);
    final all = isGym
        ? texts.values(
            nutrients,
            isGym: true,
            isInside: true,
            shownFor: shownFor,
          )
        : spoken;
    final caloriesStyle = !isGym
        ? style
        : style == AppTextStyle.heroNumber
        ? AppTextStyle.gymCalories
        : AppTextStyle.pageTitle;
    return Semantics(
      container: true,
      liveRegion: true,
      label: texts.spoken('$label $all') ?? '$label $all',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSizes.smallGap,
          children: [
            AppText(
              label,
              AppTextStyle.note,
              color: labelColor ?? context.colors.muted,
            ),
            if (isGym) _protein(context, texts),
            switch (calories) {
              ShownNumber(:final value, atLeast: false, roundedToZero: false) =>
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: AppSizes.smallGap,
                  children: [
                    Flexible(
                      child: AppText(
                        texts.number(value),
                        caloriesStyle,
                        color: color,
                      ),
                    ),
                    AppText('kcal', AppTextStyle.unit, color: color),
                  ],
                ),
              // Words are as big as the number they stand for is important, but
              // have to fit.
              _ when isGym => AppText(
                calories is ShownUnknown ? texts.caloriesUnknown : spoken,
                AppTextStyle.pageTitle,
                color: color,
              ),
              _ => AppText(spoken, AppTextStyle.title, color: color),
            },
          ],
        ),
      ),
    );
  }

  Widget _protein(BuildContext context, AppTexts texts) {
    const nutrient = Nutrient.protein;
    final protein = roundForDisplay(nutrients[nutrient], nutrient, shownFor);
    if (protein is! ShownNumber || protein.atLeast || protein.roundedToZero) {
      return AppText(
        toBeginningOfSentenceCase(
          texts.proteinIn(nutrients, shownFor: shownFor),
        ),
        AppTextStyle.title,
        color: color,
      );
    }
    final number = AppText(
      texts.shownAmount(protein, nutrient.unit).replaceAll(' ', '\u00a0'),
      style,
      color: color,
    );
    final name = AppText(texts.proteinUnit, AppTextStyle.unit, color: color);
    return context.hasLargeText
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [number, name],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: AppSizes.smallGap,
            children: [
              Flexible(child: number),
              name,
            ],
          );
  }
}

/// What an amount of food has, in the gym view: protein, then the calories.
class GymValues extends StatelessWidget {
  const GymValues(this.nutrients, {super.key, this.isCentred = false});

  final Nutrients nutrients;
  final bool isCentred;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final protein = AppText(
      toBeginningOfSentenceCase(texts.proteinIn(nutrients)),
      AppTextStyle.smallStepperNumber,
      align: isCentred ? TextAlign.center : null,
    );
    final calories = AppText(
      // Behind the protein, or below it.
      texts.values(nutrients, isGym: false),
      AppTextStyle.unit,
      color: context.colors.muted,
      align: isCentred ? TextAlign.center : null,
    );
    return isCentred
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [protein, calories],
          )
        : SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSizes.gap,
              children: [protein, calories],
            ),
          );
  }
}

/// What an amount of food has, in the gym view: [GymValues] with carbs, fat and
/// protein below, and [head] above.
class GymBox extends StatelessWidget {
  const GymBox(this.nutrients, {super.key, this.head});

  final Nutrients nutrients;
  final String? head;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: AppBox(
        children: [
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (head case final head?)
                  AppText(head, AppTextStyle.note, color: context.colors.muted),
                GymValues(nutrients),
              ],
            ),
          ),
          MacroNumbers(
            carbs: texts.shownServing(nutrients, Nutrient.carbohydrates),
            fat: texts.shownServing(nutrients, Nutrient.fat),
            protein: texts.shownServing(nutrients, Nutrient.protein),
          ),
        ],
      ),
    );
  }
}

/// The calories, carbs, fat and protein of 100 g.
class Per100GramsNumbers extends StatelessWidget {
  const Per100GramsNumbers(this.per100Grams, {super.key, required this.label});

  final Nutrients per100Grams;
  final String label;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // The unit stays on the line of its number, also in a narrow column.
    String shown(Nutrient nutrient) => texts
        .shownAmount(
          roundForDisplay(
            per100Grams[nutrient],
            nutrient,
            ShownFor.per100Grams,
          ),
          nutrient.unit,
        )
        .replaceFirst(RegExp(r' (?=g$)'), '\u00a0');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        CaloriesNumber(
          per100Grams,
          label: label,
          shownFor: ShownFor.per100Grams,
        ),
        MacroNumbers(
          carbs: shown(Nutrient.carbohydrates),
          fat: shown(Nutrient.fat),
          protein: shown(Nutrient.protein),
        ),
      ],
    );
  }
}
