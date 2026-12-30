// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/daily_comparison.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/daily_amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/daily_words.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/nutrient_names.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/day_bar.dart';
import '../widgets/navigation.dart';
import 'finished_page.dart';
import 'nutrient_day_page.dart';

/// Everything that is in one portion of the open meal or of a recipe, and how
/// much of a day that is, unless the user has switched that off.
class NutrientsPage extends StatelessWidget {
  const NutrientsPage({super.key, required Cooking this.cooking})
    : recipe = null;

  /// Only to look at.
  const NutrientsPage.ofRecipe(OpenMeal this.recipe, {super.key})
    : cooking = null;

  final Cooking? cooking;
  final OpenMeal? recipe;

  /// In the order of a food label, as far as it goes.
  static const _main = [
    Nutrient.calories,
    Nutrient.carbohydrates,
    Nutrient.sugar,
    Nutrient.fat,
    Nutrient.saturatedFat,
    Nutrient.protein,
    Nutrient.fibre,
    Nutrient.salt,
  ];

  /// What stands below a row because it is a part of it.
  static final _partOf = {
    Nutrient.carbohydrates: Nutrient.sugar,
    Nutrient.fat: Nutrient.saturatedFat,
  };

  static const _vitamins = [
    Nutrient.vitaminA, Nutrient.vitaminB1, Nutrient.vitaminB2, //
    Nutrient.niacin, Nutrient.pantothenicAcid, Nutrient.vitaminB6,
    Nutrient.biotin, Nutrient.folate, Nutrient.vitaminB12, Nutrient.vitaminC,
    Nutrient.vitaminD, Nutrient.vitaminE, Nutrient.vitaminK,
  ];

  static const _minerals = [
    Nutrient.calcium, Nutrient.iodine, Nutrient.iron, //
    Nutrient.magnesium, Nutrient.phosphorus, Nutrient.potassium, Nutrient.zinc,
  ];

  @override
  Widget build(BuildContext context) => switch (cooking) {
    final cooking? => ListenableBuilder(
      listenable: cooking,
      builder: (context, _) => _page(context, cooking.meal!),
    ),
    null => _page(context, recipe!),
  };

  Widget _page(BuildContext context, OpenMeal meal) {
    final texts = AppTexts.of(context);
    final portion = meal.portion;
    final alcohol = _shown(portion, Nutrient.alcohol);
    final hasLittleAlcohol = switch (alcohol) {
      ShownTraces() || ShownNumber(roundedToZero: true) => true,
      _ => false,
    };
    final main = [
      ..._main,
      // Only where there is enough to matter, or nobody knows.
      if (!hasLittleAlcohol && portion[Nutrient.alcohol] != Amount.known(0))
        Nutrient.alcohol,
    ];
    final shown = [
      for (final nutrient in [...main, ..._vitamins, ..._minerals])
        _shown(portion, nutrient),
    ];
    final hasGaps = shown.any(
      (it) => it is ShownUnknown || it is ShownNumber && it.atLeast,
    );
    final compares = DailyComparison.of(context);
    final hasTraces = shown.any((it) => it is ShownTraces);
    return AppPage(
      title: texts.inOnePortion,
      subtitle: texts.portionHas(meal.portions),
      onBack: () => closePage(context),
      foot: [
        if (cooking case final cooking?)
          AppButton(
            texts.weighFinished,
            kind: ButtonKind.secondary,
            onTap: () => openPage(context, FinishedPage(cooking: cooking)),
          ),
      ],
      children: [
        if (compares && meal.portions == 1) AppNote(texts.dayWholePot),
        if (compares && !DaySummary.of(portion).isEmpty)
          _Summary(DaySummary.of(portion)),
        for (final (heading, nutrients) in [
          (null, main),
          (texts.vitamins, _vitamins),
          (texts.minerals, _minerals),
        ])
          _group(context, heading, nutrients, meal, compares: compares),
        if (compares) _explanation(context, texts.dayAdvice),
        if (hasGaps || hasTraces || hasLittleAlcohol)
          AppBox(
            children: [
              if (hasGaps) ...[
                AppHeading(
                  texts.whyUnknownTitle,
                  style: AppTextStyle.sectionTitle,
                ),
                _explanation(context, texts.whyUnknownText),
              ],
              if (hasTraces) _explanation(context, texts.whyTraces),
              if (hasLittleAlcohol) _explanation(context, texts.whyNoAlcohol),
            ],
          ),
        if (compares) const _Sources(),
      ],
    );
  }

  /// A whole with a gap is at least as much as its part in the row below.
  /// Otherwise the page would say "at least 2 g, of which sugar 3 g".
  static ShownAmount _shown(Nutrients of, Nutrient nutrient) {
    ShownAmount rounded(Nutrient nutrient) =>
        roundForDisplay(of[nutrient], nutrient, ShownFor.serving);
    final whole = rounded(nutrient);
    final known = switch (whole) {
      ShownUnknown() => 0.0,
      ShownNumber(atLeast: true, :final value) => value,
      _ => null,
    };
    if (known == null) return whole;
    return switch (_partOf[nutrient]) {
      final part? => switch (rounded(part)) {
        ShownNumber(:final value, :final decimals) when value > known =>
          ShownNumber(value, decimals: decimals, atLeast: true),
        _ => whole,
      },
      null => whole,
    };
  }

  Widget _explanation(BuildContext context, String text) =>
      AppText(text, AppTextStyle.note, color: context.colors.muted);

  Widget _group(
    BuildContext context,
    String? heading,
    List<Nutrient> nutrients,
    OpenMeal meal, {
    required bool compares,
  }) {
    final texts = AppTexts.of(context);
    final portion = meal.portion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading != null)
          AppHeading(heading, style: AppTextStyle.sectionTitle),
        for (final nutrient in nutrients)
          _NutrientRow(
            texts.nutrientName(nutrient),
            texts.shownAmount(_shown(portion, nutrient), nutrient.unit),
            isPart: _partOf.containsValue(nutrient),
            isIncomplete: switch (_shown(portion, nutrient)) {
              ShownUnknown() || ShownNumber(atLeast: true) => true,
              _ => false,
            },
            hasArrows: compares,
            comparison: compares
                ? DayComparison.of(nutrient, portion[nutrient])
                : null,
            onTap: switch (DailyAmount.of(nutrient)) {
              final day? when compares => () => openPage(
                context,
                NutrientDayPage(meal, day),
              ),
              _ => null,
            },
          ),
      ],
    );
  }
}

/// Every warning, and first of all. What else there is to say comes only up to
/// two statements, so that it stays a glance.
class _Summary extends StatelessWidget {
  const _Summary(this.summary);

  final DaySummary summary;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final lines = [
      for (final it in [
        (AppIcons.warning, texts.daySummaryAbove, summary.above),
        (AppIcons.warning, texts.daySummaryOverLimit, summary.overLimit),
        (AppIcons.warning, texts.daySummaryMaybeAbove, summary.maybeAbove),
      ])
        if (it.$3.isNotEmpty) it,
    ];
    final rest = [
      (AppIcons.check, texts.daySummaryWhole, summary.wholeDay),
      (AppIcons.minus, texts.daySummaryLittle, summary.little),
    ].where((it) => it.$3.isNotEmpty);
    final warnings = lines.length;
    lines.addAll(rest.take(math.max(0, 2 - warnings)));
    return AppBox(
      children: [
        for (final (i, (icon, title, nutrients)) in lines.indexed)
          MergeSemantics(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppIcon(
                  icon,
                  size: AppSizes.chevron,
                  color: icon == AppIcons.warning
                      ? colors.warning
                      : icon == AppIcons.check
                      ? colors.accent
                      : colors.muted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(title, AppTextStyle.rowText, color: colors.muted),
                      AppText(texts.someNames(nutrients), AppTextStyle.label),
                      if (nutrients == summary.maybeAbove)
                        AppText(
                          texts.dayMaybeAboveText,
                          AppTextStyle.note,
                          color: colors.muted,
                        ),
                      if (i == warnings - 1)
                        AppText(
                          texts.dayLongTime,
                          AppTextStyle.note,
                          color: colors.muted,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Who says how much a day needs, each with what the app uses it for.
class _Sources extends StatelessWidget {
  const _Sources();

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    String step(DayWord word) =>
        texts.percent(texts.number((word.from * 100).round()));
    return AppBox(
      children: [
        AppHeading(texts.daySourcesTitle, style: AppTextStyle.sectionTitle),
        for (final source in DailySource.values)
          MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(texts.sourceName(source), AppTextStyle.label),
                AppText(
                  texts.sourceUse(source),
                  AppTextStyle.note,
                  color: muted,
                ),
                AppText(
                  [
                    source.document,
                    ?source.upperLevels,
                    source.address,
                  ].join('\n'),
                  AppTextStyle.rowText,
                  color: muted,
                ),
              ],
            ),
          ),
        AppText(
          texts.dayStepsAreOurs(step(DayWord.some), step(DayWord.goodPart)),
          AppTextStyle.note,
          color: muted,
        ),
      ],
    );
  }
}

class _NutrientRow extends StatelessWidget {
  const _NutrientRow(
    this.name,
    this.amount, {
    required this.isPart,
    required this.isIncomplete,
    required this.hasArrows,
    required this.comparison,
    required this.onTap,
  });

  final String name;
  final String amount;

  /// It is counted in the row above already.
  final bool isPart;

  /// [amount] says so in words; the colour only helps to find it.
  final bool isIncomplete;

  /// Rows of this list have an arrow, so one without keeps its place free.
  final bool hasArrows;

  /// Null if there is nothing to compare the amount with.
  final DayComparison? comparison;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final word = comparison == null ? null : texts.dayWord(comparison!);
    final content = Container(
      constraints: BoxConstraints(minHeight: onTap == null ? 44 : 48),
      alignment: AlignmentDirectional.centerStart,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.line, width: AppSizes.line),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: isPart ? 16 : 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Below each other if there is no room for both.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSizes.gap,
                    children: [
                      AppText(
                        name,
                        isPart ? AppTextStyle.note : AppTextStyle.rowTitle,
                        color: isPart ? colors.muted : null,
                      ),
                      AppText(
                        amount,
                        AppTextStyle.rowTitle,
                        color: isIncomplete ? colors.warning : null,
                      ),
                    ],
                  ),
                  if (comparison case final comparison?)
                    _DayLine(comparison, word!),
                ],
              ),
            ),
          ),
          if (hasArrows) ...[
            const SizedBox(width: AppSizes.smallGap),
            SizedBox(
              width: AppSizes.chevron,
              child: onTap == null
                  ? null
                  : AppIcon(
                      AppIcons.next,
                      size: AppSizes.chevron,
                      color: colors.muted,
                    ),
            ),
          ],
        ],
      ),
    );
    // One sentence, not several pieces.
    final spoken = [name, amount, ?word].join(', ');
    return switch (onTap) {
      final onTap? => Tappable(onTap: onTap, label: spoken, child: content),
      null => Semantics(
        container: true,
        label: spoken,
        child: ExcludeSemantics(child: content),
      ),
    };
  }
}

/// The bar with its word: beside it, or below it with large text.
class _DayLine extends StatelessWidget {
  const _DayLine(this.comparison, this.word);

  final DayComparison comparison;
  final String word;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = AppText(
      word,
      AppTextStyle.rowText,
      color: comparison.hasWarning
          ? colors.warning
          : comparison.day.kind == DailyKind.goal &&
                comparison.word == DayWord.wholeDay
          ? colors.ink
          : colors.muted,
    );
    final words = comparison.hasWarning
        ? Row(
            children: [
              AppIcon(
                AppIcons.warning,
                size: AppSizes.chevron,
                color: colors.warning,
              ),
              const SizedBox(width: 6),
              Expanded(child: text),
            ],
          )
        : text;
    if (context.hasLargeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [DayBar(comparison), words],
      );
    }
    return Row(
      spacing: 10,
      children: [
        Expanded(flex: 2, child: DayBar(comparison)),
        Expanded(flex: 3, child: words),
      ],
    );
  }
}
