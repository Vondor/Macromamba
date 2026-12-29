// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import 'app_text.dart';
import 'meal_bar.dart';

/// The calories of [nutrients] in large type, with [label] above them. The
/// screen reader reads both as one, and again when the number changes.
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
    final spoken = texts.shownAmount(calories, nutrient.unit);
    return Semantics(
      container: true,
      liveRegion: true,
      label: '$label $spoken',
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
            switch (calories) {
              ShownNumber(:final value, atLeast: false, roundedToZero: false) =>
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: AppSizes.smallGap,
                  children: [
                    Flexible(
                      child: AppText(texts.number(value), style, color: color),
                    ),
                    AppText('kcal', AppTextStyle.unit, color: color),
                  ],
                ),
              // Words are as big as the number they stand for is important, but
              // have to fit.
              _ => AppText(spoken, AppTextStyle.title, color: color),
            },
          ],
        ),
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
