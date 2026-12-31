// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'count_stepper.dart';
import 'meal_page.dart';
import 'saving.dart';

/// The same pot in 1, 2 or 3 meals a day, and in any other number of portions.
/// Looking changes nothing; the meal gets a number only with the button.
class ComparePage extends StatefulWidget {
  const ComparePage({
    super.key,
    required this.cooking,
    required this.title,
    required this.days,
    required this.mealsPerDay,
  });

  final Cooking cooking;

  /// What the meal is called.
  final String title;

  /// What was chosen on the page before.
  final int days;
  final int mealsPerDay;

  @override
  State<ComparePage> createState() => _ComparePageState();
}

class _ComparePageState extends State<ComparePage> with Saving {
  late int _days = widget.days;

  /// The number of portions that is marked.
  late int _chosen = widget.days * widget.mealsPerDay;

  /// Meals a day that are compared for any number of days.
  late final _meals = {1, 2, 3, widget.mealsPerDay};

  /// Numbers of portions that were asked for.
  final _added = <int>{};

  /// Each number once, the fewest first.
  List<int> get _all => {
    for (final meals in _meals)
      if (_days * meals <= mostPortions) _days * meals,
    ..._added,
  }.toList()..sort();

  /// Null if there would not be the same number every day.
  int? _mealsPerDay(int portions) =>
      portions % _days == 0 ? portions ~/ _days : null;

  void _setDays(int days) => setState(() {
    final meals = _mealsPerDay(_chosen);
    _days = days;
    if (meals != null && !_added.contains(_chosen)) _chosen = days * meals;
    // Too many for these days, or none of them.
    if (!_all.contains(_chosen)) _chosen = days;
  });

  void _add(int portions) => setState(() {
    _added.add(portions);
    _chosen = portions;
  });

  void _other() {
    if (isSaving) return;
    openPage(
      context,
      OtherCountPage(
        days: _days,
        listed: _all.toSet(),
        onDays: _setDays,
        onPortions: _add,
      ),
    );
  }

  Future<void> _take() async {
    final isTaken = await save(
      () => widget.cooking.setDivision((
        portions: _chosen,
        mealsPerDay: _mealsPerDay(_chosen),
      )),
    );
    if (isTaken && mounted) closeUntil(context, MealPage.name);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final meal = widget.cooking.meal!;
    final isGym = GymView.of(context);
    final day = meal.portionIf(_days);
    // The unit stays on the line of its number.
    final perDay = texts
        .values(day, isGym: isGym, isInside: true)
        .replaceFirst(RegExp(r' (?=kcal$)'), '\u00a0');
    return stayWhileSaving(
      AppPage(
        title: widget.title,
        subtitle: texts.hasValues(meal.total, isGym: isGym)
            ? texts.inWholePot(texts.values(meal.total, isGym: isGym))
            : texts.values(meal.total, isGym: isGym),
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.takePortions(_chosen),
            onTap: () => unawaited(_take()),
          ),
        ],
        children: [
          AppHeading(
            '${texts.forDays(_days)}, ${texts.hasValues(day, isGym: isGym) ? texts.caloriesPerDay(perDay) : perDay}',
            style: AppTextStyle.boxTitle,
          ),
          for (final portions in _all)
            _Option(
              key: ValueKey(portions),
              meal,
              portions: portions,
              mealsPerDay: _mealsPerDay(portions),
              isSelected: portions == _chosen,
              onTap: () => setState(() => _chosen = portions),
            ),
          AppButton(
            texts.otherDaysOrPortions,
            kind: ButtonKind.secondary,
            onTap: _other,
          ),
        ],
      ),
    );
  }
}

/// What one portion has if the pot is divided into [portions].
class _Option extends StatelessWidget {
  const _Option(
    this.meal, {
    super.key,
    required this.portions,
    required this.mealsPerDay,
    required this.isSelected,
    required this.onTap,
  });

  final OpenMeal meal;
  final int portions;
  final int? mealsPerDay;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final portion = meal.portionIf(portions);
    final count = texts.portions(portions);
    // The unit stays on the line of its number.
    String shown(Nutrient nutrient) => texts
        .shownServing(portion, nutrient)
        .replaceFirst(RegExp(r' (?=\S+$)'), '\u00a0');
    final isGym = GymView.of(context);
    final (title, text) = switch (mealsPerDay) {
      final meals? => (texts.mealsEachDay(meals), count),
      null => (count, texts.unevenDays),
    };
    return Tappable(
      onTap: onTap,
      isButton: false,
      isOneOfSeveral: true,
      isSelected: isSelected,
      color: colors.soft,
      border: isSelected ? colors.accent : null,
      radius: AppSizes.boxRadius,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.smallGap,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSizes.gap,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(title, AppTextStyle.boxTitle),
                    AppText(text, AppTextStyle.rowText, color: colors.muted),
                  ],
                ),
                AppText(
                  isGym
                      ? toBeginningOfSentenceCase(texts.proteinIn(portion))
                      : texts.shownServing(portion, Nutrient.calories),
                  AppTextStyle.pageTitle,
                  color: colors.accent,
                ),
              ],
            ),
            Wrap(
              spacing: AppSizes.gap,
              children: [
                if (isGym)
                  AppText(
                    texts.values(portion, isGym: false),
                    AppTextStyle.label,
                  ),
                for (final (name, nutrient) in [
                  if (!isGym) (texts.protein, Nutrient.protein),
                  (texts.carbs, Nutrient.carbohydrates),
                  (texts.fat, Nutrient.fat),
                ])
                  AppText(
                    '$name ${shown(nutrient)}',
                    AppTextStyle.rowText,
                    color: colors.muted,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for one other number to compare. One that is compared already is not
/// taken again: it would come back later, for other days.
class OtherCountPage extends StatefulWidget {
  const OtherCountPage({
    super.key,
    required this.days,
    required this.listed,
    required this.onDays,
    required this.onPortions,
  });

  /// What is compared already.
  final int days;
  final Set<int> listed;
  final ValueChanged<int> onDays;
  final ValueChanged<int> onPortions;

  @override
  State<OtherCountPage> createState() => _OtherCountPageState();
}

class _OtherCountPageState extends State<OtherCountPage> {
  final _field = GlobalKey<CountStepperState>();
  var _isDays = false;
  late int _days = widget.days;

  /// One a day, to begin with.
  late int _portions = widget.days;

  /// Whether the page says that the number is there already.
  var _isListed = false;

  void _choose({required bool isDays}) => setState(() {
    _isDays = isDays;
    _isListed = false;
  });

  void _change(int count) => setState(() {
    _isDays ? _days = count : _portions = count;
    _isListed = false;
  });

  void _done() {
    if (_field.currentState case final field? when field.isWrong) {
      return field.show();
    }
    if (_isDays ? _days == widget.days : widget.listed.contains(_portions)) {
      return setState(() => _isListed = true);
    }
    _isDays ? widget.onDays(_days) : widget.onPortions(_portions);
    closePage(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.otherDaysOrPortions,
      onBack: () => closePage(context),
      foot: [
        AppButton(
          _isDays
              ? texts.compareForDays(_days)
              : texts.comparePortions(_portions),
          onTap: _done,
        ),
      ],
      children: [
        Wrap(
          spacing: AppSizes.smallGap,
          runSpacing: AppSizes.smallGap,
          children: [
            AppChip(
              texts.portionsName,
              isSelected: !_isDays,
              onTap: () => _choose(isDays: false),
            ),
            AppChip(
              texts.daysName,
              isSelected: _isDays,
              onTap: () => _choose(isDays: true),
            ),
          ],
        ),
        // Built anew for the other one, or a wrong number would go with it.
        KeyedSubtree(
          key: ValueKey(_isDays),
          child: CountStepper(
            _isDays ? texts.daysName : texts.portionsName,
            key: _field,
            value: _isDays ? _days : _portions,
            onChanged: _change,
          ),
        ),
        if (_isListed)
          Semantics(
            liveRegion: true,
            child: AppNote(
              _isDays
                  ? texts.daysListed(_days)
                  : texts.portionsListed(_portions),
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }
}
