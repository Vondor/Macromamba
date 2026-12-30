// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'compare_page.dart';
import 'count_stepper.dart';
import 'saving.dart';

/// Asks for how many days the pot is cooked and how many meals of it there are
/// a day. The meal gets the number of portions only with the button.
class DaysPage extends StatefulWidget {
  const DaysPage({super.key, required this.cooking, required this.title});

  final Cooking cooking;

  /// What the meal is called.
  final String title;

  @override
  State<DaysPage> createState() => _DaysPageState();
}

class _DaysPageState extends State<DaysPage> with Saving {
  final _daysField = GlobalKey<CountStepperState>();
  final _mealsField = GlobalKey<CountStepperState>();
  late int _days;
  late int _mealsPerDay;

  @override
  void initState() {
    super.initState();
    final meal = widget.cooking.meal!;
    if (meal.mealsPerDay case final meals?) {
      _days = meal.portions ~/ meals;
      _mealsPerDay = meals;
    } else {
      // The portions the meal has, one a day, and no guess such as 7 and 3. They
      // can just as well be for four people, so the page says what it counts.
      _days = meal.portions < 2 ? 2 : meal.portions;
      _mealsPerDay = 1;
    }
  }

  /// Leads to a number that can't be one, instead of going on with the one from
  /// before without a word.
  bool _showsWrong() {
    for (final field in [_daysField, _mealsField]) {
      if (field.currentState case final it? when it.isWrong) {
        it.show();
        return true;
      }
    }
    return false;
  }

  Future<void> _take() async {
    if (isSaving || _showsWrong()) return;
    final isTaken = await save(
      () => widget.cooking.setDivision((
        portions: _days * _mealsPerDay,
        mealsPerDay: _mealsPerDay,
      )),
    );
    if (isTaken && mounted) closePage(context);
  }

  /// The number of portions stays.
  Future<void> _end() async {
    if (isSaving) return;
    final meal = widget.cooking.meal!;
    if (meal.mealsPerDay != null) {
      final isEnded = await save(
        () => widget.cooking.setDivision((
          portions: meal.portions,
          mealsPerDay: null,
        )),
      );
      if (!isEnded || !mounted) return;
    }
    closePage(context);
  }

  void _compare() {
    if (isSaving || _showsWrong()) return;
    openPage(
      context,
      ComparePage(
        cooking: widget.cooking,
        title: widget.title,
        days: _days,
        mealsPerDay: _mealsPerDay,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final meal = widget.cooking.meal!;
    final portions = _days * _mealsPerDay;
    final mostDays = mostPortions ~/ _mealsPerDay;
    final mostMeals = mostPortions ~/ _days;
    return stayWhileSaving(
      AppPage(
        title: texts.forSeveralDays,
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.takePortions(portions),
            onTap: () => unawaited(_take()),
          ),
          AppButton(
            texts.notForDays,
            kind: ButtonKind.quiet,
            onTap: () => unawaited(_end()),
          ),
        ],
        children: [
          AppText(
            texts.forOnePerson,
            AppTextStyle.note,
            color: context.colors.muted,
          ),
          // The numbers below make other portions than the pot has.
          if (meal.mealsPerDay case final meals?
              when meal.days == null && portions != meal.portions)
            AppNote(
              texts.unevenPot(
                texts.portions(meal.portions),
                texts.mealsEachDay(meals),
                texts.takePortions(portions),
              ),
            ),
          CountStepper(
            texts.daysName,
            key: _daysField,
            value: _days,
            most: mostDays,
            onChanged: (days) => setState(() => _days = days),
          ),
          CountStepper(
            texts.mealsPerDayName,
            key: _mealsField,
            value: _mealsPerDay,
            most: mostMeals,
            onChanged: (meals) => setState(() => _mealsPerDay = meals),
          ),
          // Why a plus does nothing.
          if (_days == mostDays || _mealsPerDay == mostMeals)
            AppNote(texts.mostPortionsNote(mostPortions)),
          Semantics(
            container: true,
            liveRegion: true,
            child: AppText(
              texts.makesPortions(portions),
              AppTextStyle.macroNumber,
              color: context.colors.accent,
              align: TextAlign.center,
            ),
          ),
          AppBox(
            children: [
              _Values(texts.onePortion, meal.portionIf(portions)),
              ColoredBox(
                color: context.colors.line,
                child: const SizedBox(
                  width: double.infinity,
                  height: AppSizes.line,
                ),
              ),
              // All meals of a day are one of so many equal parts of the pot.
              _Values(texts.perDay, meal.portionIf(_days)),
            ],
          ),
          AppText(
            texts.perDayCounts,
            AppTextStyle.note,
            color: context.colors.muted,
          ),
          AppButton(texts.compareMeals, kind: ButtonKind.link, onTap: _compare),
        ],
      ),
    );
  }
}

/// Calories and protein in one line, or below each other.
class _Values extends StatelessWidget {
  const _Values(this.label, this.values);

  final String label;
  final Nutrients values;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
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
