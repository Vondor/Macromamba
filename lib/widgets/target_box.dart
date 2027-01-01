// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/gym_view.dart';
import '../app/theme.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/targets/daily_target.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/target_texts.dart';
import 'app_box.dart';
import 'app_text.dart';
import 'day_bar.dart';
import 'meal_bar.dart';

/// What was eaten on a day beside the target of that day. It says how far the
/// two are apart, in the same colour below and above: never whether that is
/// good.
class DayTargetBox extends StatelessWidget {
  const DayTargetBox(
    this.total, {
    super.key,
    required this.protein,
    required this.target,
    required this.isToday,
  });

  final Nutrients total;

  /// "At least" as soon as an entry has calories only, unlike in [total]: a
  /// target needs all of it.
  final Amount protein;

  /// That of the day, with a number per day.
  final DailyTarget target;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isGym = GymView.of(context);
    final isProteinFirst =
        isGym || target.isProteinFirst || target.calories == null;
    final blocks = [
      (Nutrient.calories, total[Nutrient.calories], target.calories),
      if (isGym || target.protein != null)
        (Nutrient.protein, protein, target.protein),
    ];
    final ordered = isProteinFirst ? blocks.reversed.toList() : blocks;
    return AppBox(
      children: [
        AppText(
          isToday ? texts.eatenSoFar : texts.eatenOnDay,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        for (final (index, (nutrient, eaten, amount)) in ordered.indexed) ...[
          if (index > 0) const SizedBox.shrink(),
          _Block(
            nutrient,
            eaten,
            target: amount,
            isToday: isToday,
            style: index == 0
                ? AppTextStyle.boxNumber
                : AppTextStyle.gymCalories,
          ),
        ],
        const SizedBox.shrink(),
        MacroNumbers(
          carbs: texts.shownServing(total, Nutrient.carbohydrates),
          fat: texts.shownServing(total, Nutrient.fat),
          protein: texts.shownServing(total, Nutrient.protein),
        ),
      ],
    );
  }
}

/// The calories or the protein. Read out as one sentence.
class _Block extends StatelessWidget {
  const _Block(
    this.nutrient,
    this.eaten, {
    required this.target,
    required this.isToday,
    required this.style,
  });

  final Nutrient nutrient;
  final Amount eaten;
  final TargetAmount? target;
  final bool isToday;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.muted;
    final values = Nutrients({nutrient: eaten});
    final isProtein = nutrient == Nutrient.protein;
    final shown = roundForDisplay(eaten, nutrient, ShownFor.serving);
    // Such as "2,090 kcal" and "at least 104 g protein".
    final whole = isProtein
        ? texts.proteinIn(values)
        : shown is ShownUnknown
        ? texts.caloriesUnknown
        : texts.shownAmount(shown, nutrient.unit);
    String amount(TargetAmount it, {bool isSpoken = false}) => isProtein
        ? texts.gramsOf(it, isSpoken: isSpoken)
        : texts.kcal(it, isSpoken: isSpoken);
    final target = this.target;
    final comparison = target == null
        ? null
        : TargetComparison(eaten, nutrient, target);
    final words = comparison == null
        ? null
        : _words(texts, comparison, target!);
    final behind = target == null
        ? isProtein
              ? texts.proteinUnit
              : 'kcal'
        : isProtein
        ? texts.proteinOf(texts.ofTarget(amount(target)))
        : texts.ofTarget(amount(target));
    return Semantics(
      container: true,
      liveRegion: true,
      label: [
        if (target == null)
          whole
        else
          texts.eatenOfTarget(whole, amount(target, isSpoken: true)),
        ?words,
      ].join(', '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.smallGap,
          children: [
            if (shown case ShownNumber(
              :final value,
              atLeast: false,
              roundedToZero: false,
            ))
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.end,
                spacing: AppSizes.smallGap,
                children: [
                  AppText(
                    isProtein
                        ? texts.gramsOf((from: value, to: value))
                        : texts.number(value),
                    style,
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: AppText(behind, AppTextStyle.label, color: color),
                  ),
                ],
              )
            else ...[
              AppText(
                toBeginningOfSentenceCase(whole),
                style == AppTextStyle.boxNumber
                    ? AppTextStyle.title
                    : AppTextStyle.pageTitle,
              ),
              if (target != null)
                AppText(
                  texts.ofTarget(amount(target)),
                  AppTextStyle.label,
                  color: color,
                ),
            ],
            if (comparison != null) _Bar(comparison),
            if (words != null) AppText(words, AppTextStyle.label),
          ],
        ),
      ),
    );
  }

  String _words(AppTexts texts, TargetComparison it, TargetAmount target) {
    final by = (from: it.difference.toDouble(), to: it.difference.toDouble());
    final isProtein = nutrient == Nutrient.protein;
    final amount = isProtein ? texts.gramsOf(by) : texts.kcal(by);
    return switch (it.place) {
      TargetPlace.over => texts.overTarget(
        it.isAtLeast ? texts.atLeast(amount) : amount,
      ),
      TargetPlace.below when isProtein && isToday => texts.proteinToGo(amount),
      TargetPlace.below => texts.belowTarget(amount),
      TargetPlace.within when target.from.round() == target.to.round() =>
        texts.exactlyTarget,
      TargetPlace.within => texts.withinTarget,
      TargetPlace.unknown => texts.maybeMoreTarget,
    };
  }
}

/// Full at the first number of the target, and in one colour whatever comes
/// after it.
class _Bar extends StatelessWidget {
  const _Bar(this.comparison);

  final TargetComparison comparison;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 12,
    child: CustomPaint(
      painter: DayBarPainter(
        share: comparison.share,
        isWholeDay: comparison.share >= 1,
        isAtLeast: comparison.isAtLeast,
        fill: context.colors.bar,
        frame: context.colors.muted,
      ),
    ),
  );
}

/// What one portion has beside what somebody wants per meal.
class MealTargetBox extends StatelessWidget {
  const MealTargetBox(this.portion, {super.key, required this.target});

  final Nutrients portion;

  /// With a number per meal.
  final DailyTarget target;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppBox(
      children: [
        AppText(
          texts.mealTarget(
            texts.amounts(one(target.mealCalories), one(target.mealProtein)),
          ),
          AppTextStyle.label,
        ),
        for (final (nutrient, amount) in [
          (Nutrient.protein, one(target.mealProtein)),
          (Nutrient.calories, one(target.mealCalories)),
        ])
          if (amount != null)
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  _Bar(TargetComparison(portion[nutrient], nutrient, amount)),
                  AppText(
                    nutrient == Nutrient.protein
                        ? texts.eatenOfTarget(
                            texts.proteinIn(portion),
                            texts.gramsOf(amount),
                          )
                        : texts.eatenOfTarget(
                            texts.shownServing(portion, nutrient),
                            texts.kcal(amount),
                          ),
                    AppTextStyle.rowText,
                    color: context.colors.muted,
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
