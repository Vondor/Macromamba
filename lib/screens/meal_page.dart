// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/energy_shares.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/meal_bar.dart';
import '../widgets/navigation.dart';
import 'finished_page.dart';
import 'foods_gate.dart';
import 'ingredient_page.dart';
import 'nutrients_page.dart';
import 'saving.dart';

/// The meal that is being cooked: what one portion has, how many portions, and
/// what is in the pot.
class MealPage extends StatefulWidget {
  const MealPage({
    super.key,
    required this.cooking,
    required this.openFoods,
    required this.onAdd,
  });

  /// The name of its route, for the way back to it.
  static const name = 'meal';

  final Cooking cooking;
  final OpenFoods openFoods;

  /// Gets the context of this page, to open the search from it.
  final void Function(BuildContext context, FoodCatalogue foods) onAdd;

  @override
  State<MealPage> createState() => _MealPageState();
}

class _MealPageState extends State<MealPage> with Saving {
  /// The row or button that [saveProblem] is about.
  Object? _tried;
  static const _outdatedWeight = 'outdated weight';

  Cooking get _cooking => widget.cooking;

  @override
  void dispose() {
    _cooking.forgetTakenOut();
    super.dispose();
  }

  Future<void> _change(Object what, Future<void> Function() change) {
    _tried = what;
    return save(change);
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    FoodsGate(
      openFoods: widget.openFoods,
      title: AppTexts.of(context).myMeal,
      onBack: goBack,
      builder: (context, foods) => ListenableBuilder(
        listenable: _cooking,
        builder: (context, _) => _page(context, foods),
      ),
    ),
  );

  /// Nothing is opened for a meal that is just being changed or replaced.
  void _add(FoodCatalogue foods) {
    if (!isSaving) widget.onAdd(context, foods);
  }

  void _open(Widget page) {
    if (!isSaving) openPage(context, page);
  }

  void _weigh() => _open(FinishedPage(cooking: _cooking));

  /// What the pot weighed before it was changed. It may still be right, which
  /// only the user can know.
  List<Widget> _outdated(AppTexts texts, double grams) {
    final weight = texts.enteredGrams(grams);
    return [
      Semantics(
        liveRegion: true,
        child: AppNote(texts.weightOutdated(weight), icon: AppIcons.warning),
      ),
      ButtonPair(
        AppButton(texts.weighAgain, kind: ButtonKind.secondary, onTap: _weigh),
        AppButton(
          texts.stillWeighs(weight),
          kind: ButtonKind.secondary,
          onTap: () => unawaited(
            _change(_outdatedWeight, () => _cooking.setFinishedGrams(grams)),
          ),
        ),
      ),
      ?_problemOf(_outdatedWeight),
    ];
  }

  Widget _page(BuildContext context, FoodCatalogue foods) {
    final texts = AppTexts.of(context);
    final meal = _cooking.meal!;
    final isEmpty = meal.ingredients.isEmpty;
    return AppPage(
      title: texts.myMeal,
      onBack: goBack,
      action: IconAction(
        AppIcons.plus,
        label: texts.addAnotherFood,
        onTap: () => _add(foods),
      ),
      foot: [
        AppButton(
          texts.addFood,
          kind: ButtonKind.secondary,
          onTap: () => _add(foods),
        ),
      ],
      children: [
        if (isEmpty)
          AppHeading(texts.potEmpty, style: AppTextStyle.pageTitle)
        else ...[
          _PortionBox(meal),
          _Portions(
            key: ValueKey(meal.id),
            meal.portions,
            onChanged: (portions) => unawaited(_cooking.setPortions(portions)),
          ),
          if (_cooking.portionsProblem case final problem?)
            NotSavedNote(problem, stillCounts: true),
          AppButton(
            texts.seeAllValues,
            kind: ButtonKind.link,
            onTap: () => _open(NutrientsPage(cooking: _cooking)),
          ),
          if (meal.finishedGrams case final grams?) ...[
            AppRow(
              texts.finishedWeight,
              text: [
                texts.enteredGrams(grams),
                // From an impossible weight this number would be wrong too.
                if (meal.canWeigh(grams))
                  texts.caloriesPer100Grams(
                    meal.per100GramsIf(grams),
                    isInside: true,
                  ),
              ].join(', '),
              isLast: true,
              onTap: _weigh,
            ),
            if (!meal.canWeigh(grams)) const ImpossibleWeight(),
          ] else if (_cooking.outdatedGrams case final grams?)
            ..._outdated(texts, grams)
          else
            AppRow(
              texts.finishedWeight,
              text: texts.weighFinished,
              isLast: true,
              onTap: _weigh,
            ),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isEmpty)
              _PotTotal(texts.shownServing(meal.total, Nutrient.calories)),
            ..._rows(context, texts, foods, meal),
          ],
        ),
        if (_cooking.earlier case final earlier?) ...[
          AppButton(
            texts.earlierMeal(texts.foodsInMeal(earlier.ingredients.length)),
            kind: ButtonKind.quiet,
            onTap: () => unawaited(_change(earlier.id, _cooking.goToEarlier)),
          ),
          ?_problemOf(earlier.id),
        ],
      ],
    );
  }

  /// The ingredients, and in their old places those that were taken out.
  List<Widget> _rows(
    BuildContext context,
    AppTexts texts,
    FoodCatalogue foods,
    OpenMeal meal,
  ) {
    final out = _cooking.takenOut;
    final all = [...meal.ingredients, ...out]
      ..sort((a, b) => a.position.compareTo(b.position));
    return [
      for (final (index, it) in all.indexed)
        if (out.contains(it)) ...[
          // One node, so that it is read out together with its text.
          MergeSemantics(
            key: ValueKey('${it.id} out'),
            child: Semantics(
              liveRegion: true,
              child: AppRow(
                texts.takenOut(ingredientName(foods, it)),
                isLast: index == all.length - 1,
                trailing: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: context.hasLargeText ? 1000 : 150,
                  ),
                  child: AppText(
                    texts.putBack,
                    AppTextStyle.label,
                    color: context.colors.accent,
                  ),
                ),
                onTap: () =>
                    unawaited(_change(it.id, () => _cooking.putBack(it))),
              ),
            ),
          ),
          ?_problemOf(it.id),
        ] else
          AppRow(
            key: ValueKey(it.id),
            ingredientName(foods, it),
            isLast: index == all.length - 1,
            hasArrow: true,
            trailing: _AmountAndCalories(
              grams: texts.enteredGrams(it.grams),
              calories: texts.shownServing(
                it.ingredient.nutrients,
                Nutrient.calories,
              ),
            ),
            onTap: () => _open(
              IngredientPage(
                cooking: _cooking,
                ingredient: it,
                openFoods: widget.openFoods,
              ),
            ),
          ),
    ];
  }

  Widget? _problemOf(Object what) => switch (saveProblem) {
    final problem? when _tried == what => NotSavedNote(problem),
    _ => null,
  };
}

/// What one portion has.
class _PortionBox extends StatelessWidget {
  const _PortionBox(this.meal);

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
        MealBar(
          EnergyShares.of(
            carbs: portion[Nutrient.carbohydrates],
            fat: portion[Nutrient.fat],
            protein: portion[Nutrient.protein],
          ),
          onHero: true,
        ),
        MacroNumbers(
          carbs: shown(Nutrient.carbohydrates),
          fat: shown(Nutrient.fat),
          protein: shown(Nutrient.protein),
          onHero: true,
        ),
      ],
    );
  }
}

/// The number of portions, with the buttons or typed. What can't be a number of
/// portions is explained and changes nothing.
class _Portions extends StatefulWidget {
  const _Portions(this.portions, {super.key, required this.onChanged});

  final int portions;
  final ValueChanged<int> onChanged;

  @override
  State<_Portions> createState() => _PortionsState();
}

class _PortionsState extends State<_Portions> {
  late final _controller = TextEditingController(text: '${widget.portions}');
  final _focus = FocusNode();

  /// The number in the field, or null if it is not one.
  int? get _typed => switch (TypedNumber.read(_controller.text)) {
    NumberTyped(:final value)
        when value == value.roundToDouble() &&
            value >= leastPortions &&
            value <= mostPortions =>
      value.round(),
    _ => null,
  };

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(_Portions old) {
    super.didUpdateWidget(old);
    if (widget.portions != old.portions && widget.portions != _typed) _reset();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reset() {
    final text = '${widget.portions}';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Whoever leaves the field sees the number that counts.
  void _onFocus() {
    if (!_focus.hasFocus) setState(_reset);
  }

  void _onTyped(String _) {
    setState(() {});
    if (_typed case final portions?) widget.onChanged(portions);
  }

  void _step(int by) {
    final portions = (widget.portions + by).clamp(leastPortions, mostPortions);
    setState(_reset);
    widget.onChanged(portions);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isWrong = _typed == null && _controller.text.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        AppStepper.small(
          texts.howManyPortions,
          name: texts.portionsName,
          value: '${widget.portions}',
          field: StepperField(
            name: texts.portionsName,
            controller: _controller,
            focus: _focus,
            style: AppTextStyle.smallStepperNumber,
            onChanged: _onTyped,
            onDone: _focus.unfocus,
          ),
          onLess: () => _step(-1),
          onMore: () => _step(1),
        ),
        if (isWrong)
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.portionsWrong(leastPortions, mostPortions),
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }
}

/// Stands above the ingredients. They are the whole pot, unlike the big number
/// above, and this is what their calories add up to.
class _PotTotal extends StatelessWidget {
  const _PotTotal(this.calories);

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

/// The right end of an ingredient's row.
class _AmountAndCalories extends StatelessWidget {
  const _AmountAndCalories({required this.grams, required this.calories});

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
