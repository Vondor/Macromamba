// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/nutrient_names.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'finished_page.dart';

/// Everything that is in one portion of the open meal or of a recipe.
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
        _group(texts, null, main, portion),
        _group(texts, texts.vitamins, _vitamins, portion),
        _group(texts, texts.minerals, _minerals, portion),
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
    AppTexts texts,
    String? heading,
    List<Nutrient> nutrients,
    Nutrients portion,
  ) => Column(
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
        ),
    ],
  );
}

class _NutrientRow extends StatelessWidget {
  const _NutrientRow(
    this.name,
    this.amount, {
    required this.isPart,
    required this.isIncomplete,
  });

  final String name;
  final String amount;

  /// It is counted in the row above already.
  final bool isPart;

  /// [amount] says so in words; the colour only helps to find it.
  final bool isIncomplete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        alignment: AlignmentDirectional.centerStart,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: colors.line, width: AppSizes.line),
          ),
        ),
        // Below each other if there is no room for both.
        child: SizedBox(
          width: double.infinity,
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSizes.gap,
            children: [
              Padding(
                padding: EdgeInsetsDirectional.only(start: isPart ? 16 : 0),
                child: AppText(
                  name,
                  isPart ? AppTextStyle.note : AppTextStyle.rowTitle,
                  color: isPart ? colors.muted : null,
                ),
              ),
              AppText(
                amount,
                AppTextStyle.rowTitle,
                color: isIncomplete ? colors.warning : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
