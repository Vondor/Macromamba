// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/targets.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/recipe_note.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/target_box.dart';
import 'compare_page.dart';
import 'count_stepper.dart';
import 'days_page.dart';
import 'finished_page.dart';
import 'foods_gate.dart';
import 'ingredient_page.dart';
import 'meal_parts.dart';
import 'note_page.dart';
import 'nutrients_page.dart';
import 'own_food_pages.dart';
import 'saving.dart';

/// The meal that is being cooked, or the recipe that is being changed: what one
/// portion has, how many portions, and what is in the pot.
class MealPage extends StatefulWidget {
  const MealPage({
    super.key,
    required this.cooking,
    required this.openFoods,
    this.ownFoods,
    required this.onAdd,
    this.store,
    required this.onSave,
    this.title,
    this.note,
    this.done,
    this.onLeave,
    this.isRecipe = false,
    this.hasNote = true,
    this.targets,
  });

  /// The name of its route, for the way back to it.
  static const name = 'meal';

  final Cooking cooking;
  final OpenFoods openFoods;
  final OwnFoodPages? ownFoods;

  /// Gets the context of this page, to open the search from it.
  final void Function(BuildContext context, FoodCatalogue foods) onAdd;

  /// What "Save" stores before [onSave], if there is nothing to ask. The
  /// button is not there for an empty pot.
  final Future<void> Function()? store;

  /// What comes then. Gets the context of this page.
  final void Function(BuildContext context) onSave;

  /// "My meal" if there is none.
  final String? title;

  /// Says what the changes count for, above everything else.
  final String? note;

  /// The text of the button for [onSave], "Save" if there is none.
  final String? done;

  /// Takes the place of going back, and closes the page itself.
  final void Function(BuildContext context)? onLeave;

  /// Whether a saved recipe is being changed, not a pot on the stove.
  final bool isRecipe;

  /// Not for a single pot: the note is one of the recipe.
  final bool hasNote;

  /// What one portion is compared with, if somebody wants that.
  final Targets? targets;

  @override
  State<MealPage> createState() => _MealPageState();
}

class _MealPageState extends State<MealPage> with Saving {
  /// The row or button that [saveProblem] is about.
  Object? _tried;
  static const _outdatedWeight = 'outdated weight';
  static const _saveButton = 'save';

  /// Stays on the page while it closes after the meal was handed over.
  OpenMeal? _last;

  /// One for each meal, whose number of portions begins anew.
  final _portions = <String, GlobalKey<CountStepperState>>{};

  Cooking get _cooking => widget.cooking;

  @override
  void dispose() {
    _cooking.forgetTakenOut();
    super.dispose();
  }

  Future<bool> _change(Object what, Future<void> Function() change) async {
    if (isHasty) return false;
    _tried = what;
    return save(change);
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isSaving && widget.onLeave == null,
    onPopInvokedWithResult: (isClosed, _) {
      if (!isClosed) _back();
    },
    child: FoodsGate(
      openFoods: widget.openFoods,
      title: _title,
      onBack: _back,
      builder: (context, foods) => ListenableBuilder(
        listenable: _cooking,
        builder: (context, _) => _page(context, foods),
      ),
    ),
  );

  String get _title => widget.title ?? AppTexts.of(context).myMeal;

  void _back() {
    if (widget.onLeave case final onLeave?) {
      if (!isSaving) onLeave(context);
    } else {
      goBack();
    }
  }

  Future<void> _save() async {
    if (isSaving || isHasty) return;
    final portions = _portions[_cooking.meal?.id]?.currentState;
    // Otherwise the number from before would be saved without a word.
    if (portions != null && portions.isWrong) return portions.show();
    if (widget.store case final store?) {
      final isStored = await _change(_saveButton, store);
      if (!isStored || !mounted) return;
    }
    widget.onSave(context);
  }

  /// Nothing is opened for a meal that is just being changed or replaced.
  void _add(FoodCatalogue foods) {
    if (!isSaving) widget.onAdd(context, foods);
  }

  void _open(Widget page) {
    if (!isSaving) openPage(context, page);
  }

  void _askDays() => _open(
    DaysPage(cooking: _cooking, title: _title, isRecipe: widget.isRecipe),
  );

  /// Without the page for the days in between. With the same numbers as there.
  void _compare(OpenMeal meal) {
    final (:days, :mealsPerDay) = firstDivision(meal);
    _open(
      ComparePage(
        cooking: _cooking,
        title: _title,
        days: days,
        mealsPerDay: mealsPerDay,
      ),
    );
  }

  void _writeNote() => _open(WriteNotePage(cooking: _cooking, title: _title));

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
    final meal = _last = _cooking.meal ?? _last!;
    final isEmpty = meal.ingredients.isEmpty;
    final isGym = GymView.of(context);
    final add = AppButton(
      texts.addFood,
      kind: ButtonKind.secondary,
      onTap: () => _add(foods),
    );
    return AppPage(
      title: _title,
      onBack: _back,
      action: IconAction(
        AppIcons.plus,
        label: texts.addAnotherFood,
        onTap: () => _add(foods),
      ),
      foot: [
        ?_problemOf(_saveButton),
        if (isEmpty)
          add
        else
          ButtonPair(
            add,
            AppButton(
              widget.done ?? texts.save,
              onTap: () => unawaited(_save()),
            ),
          ),
      ],
      children: [
        if (widget.note case final note?) AppNote(note),
        if (isEmpty)
          AppHeading(texts.potEmpty, style: AppTextStyle.pageTitle)
        else ...[
          PortionBox(meal),
          if (widget.targets?.current case final target? when target.hasMeal)
            MealTargetBox(meal.portion, target: target),
          if (meal.mealsPerDay == null)
            CountStepper(
              key: _portions[meal.id] ??= GlobalKey(),
              texts.howManyPortions,
              name: texts.portionsName,
              value: meal.portions,
              onChanged: (portions) =>
                  unawaited(_cooking.setPortions(portions)),
            )
          else
            DaysRow(meal, onTap: _askDays),
          if (_cooking.portionsProblem case final problem?)
            NotSavedNote(problem, stillCounts: true),
          if (meal.mealsPerDay == null)
            AppButton(
              texts.cookingForDays,
              kind: ButtonKind.secondary,
              icon: AppIcons.day,
              isAccent: true,
              onTap: _askDays,
            ),
          if (isGym)
            AppButton(
              texts.compareMeals,
              kind: ButtonKind.link,
              onTap: () => _compare(meal),
            ),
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
                  texts.valuesPer100Grams(
                    meal.per100GramsIf(grams),
                    isGym: isGym,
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
              text: texts.whenToWeigh,
              isLast: true,
              onTap: _weigh,
            ),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!isEmpty) PotTotal(meal),
            ..._rows(context, texts, foods, meal),
          ],
        ),
        if (widget.hasNote)
          if (meal.note case final note?)
            AppRow(
              texts.note,
              text: shortened(startOfNote(note), most: 100),
              isLast: true,
              onTap: _writeNote,
            )
          else if (!isEmpty)
            AppButton(texts.addNote, kind: ButtonKind.link, onTap: _writeNote),
        if (_cooking.earlier case final earlier?) ...[
          AppButton(
            texts.earlierMeal(contentOf(texts, earlier)),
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
    final isGym = GymView.of(context);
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
            text: isGym
                ? texts.values(it.ingredient.nutrients, isGym: true)
                : null,
            trailing: AmountAndCalories(
              grams: texts.shownAmountOf(it.grams, it.entered, isGym: isGym),
              calories: isGym
                  ? null
                  : texts.shownServing(
                      it.ingredient.nutrients,
                      Nutrient.calories,
                    ),
            ),
            onTap: () => _open(
              IngredientPage(
                cooking: _cooking,
                ingredient: it,
                openFoods: widget.openFoods,
                ownFoods: widget.ownFoods,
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
