// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/daily_amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/daily_words.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/nutrient_names.dart';
import '../widgets/app_box.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/day_bar.dart';
import '../widgets/navigation.dart';

/// One nutrient of a portion beside its amount for a day: the exact share, for
/// whom the amount is, which foods lack a value, and who says so.
class NutrientDayPage extends StatelessWidget {
  const NutrientDayPage(this.meal, this.day, {super.key});

  final OpenMeal meal;
  final DailyAmount day;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final nutrient = day.nutrient;
    final amount = meal.portion[nutrient];
    final shown = roundForDisplay(amount, nutrient, ShownFor.serving);
    final comparison = DayComparison.of(nutrient, amount);
    final isUnknown = shown is ShownUnknown;
    final isIncomplete = isUnknown || amount is AtLeastAmount;
    final written = texts.shownAmount(shown, nutrient.unit);
    final daily = texts.dailyNumber(day);
    final isLimit = day.kind == DailyKind.limit;
    final foods = {
      for (final it in meal.ingredients)
        if (it.ingredient.per100Grams[nutrient]
            case UnknownAmount() || AtLeastAmount())
          it.foodName,
    };

    Widget note(String text) =>
        AppText(text, AppTextStyle.note, color: colors.muted);

    return AppPage(
      title: nutrient == Nutrient.saturatedFat
          ? texts.saturatedFat
          : texts.nutrientName(nutrient),
      subtitle: texts.inOnePortion,
      onBack: () => closePage(context),
      children: [
        AppText(
          isUnknown ? written : texts.dayInPortion(written),
          AppTextStyle.boxTitle,
          color: isIncomplete ? colors.warning : null,
        ),
        if (comparison != null) DayBar(comparison, height: 16),
        AppText(switch (comparison) {
          null => isLimit ? texts.dayLimitIs(daily) : texts.dayGoalIs(daily),
          final it => switch (day.kind) {
            DailyKind.goal => texts.dayOfGoal(texts.dayPercent(it), daily),
            DailyKind.limit => texts.dayOfLimit(texts.dayPercent(it), daily),
            DailyKind.reference => texts.dayPercentOf(
              texts.dayPercent(it),
              daily,
            ),
          },
        }, AppTextStyle.label),
        if (comparison != null && comparison.isAboveUpperLevel)
          AppNote(
            texts.dayWord(comparison),
            icon: AppIcons.warning,
            isWarning: true,
          ),
        if (texts.dayNote(day) case final text?) note(text),
        if (day.upperLevel case final level?)
          note(texts.dayUpperIs(texts.dayNumber(nutrient, level))),
        if (isIncomplete && foods.isNotEmpty)
          AppBox(
            children: [
              AppHeading(
                isUnknown ? texts.whyOnlyUnknownTitle : texts.whyAtLeastTitle,
                style: AppTextStyle.sectionTitle,
              ),
              note(texts.valueMissingFor(foods.join(', '))),
            ],
          ),
        if (shown is ShownTraces) note(texts.whyTraces),
        for (final source in {
          day.source,
          // Its note names what EFSA says.
          if (nutrient == Nutrient.protein) DailySource.efsa,
        })
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppText(texts.sourceName(source), AppTextStyle.label),
              note(source.document),
              if (day.upperLevel != null)
                if (source.upperLevels case final document?) note(document),
            ],
          ),
        note(texts.dayAdvice),
      ],
    );
  }
}
