// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/food.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/recipe_store.dart';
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
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'saving.dart';

/// Somebody has cooked [recipe]: how many portions it made, when, and what was
/// different this time. Nothing is stored before the button, and nothing here
/// changes the recipe.
class CookedPage extends StatefulWidget {
  const CookedPage({super.key, required this.recipe, required this.pages});

  final SavedRecipe recipe;
  final MealPages pages;

  @override
  State<CookedPage> createState() => _CookedPageState();
}

class _CookedPageState extends State<CookedPage> with Saving {
  final _daysField = GlobalKey<CountStepperState>();
  final _mealsField = GlobalKey<CountStepperState>();
  final _portionsField = GlobalKey<CountStepperState>();

  /// The recipe as it is in this pot.
  late final _cooking = Cooking.loose(widget.recipe.meal);

  /// Null for today, also if midnight passes.
  DateTime? _day;

  /// Whether the pot did not make the portions that its days need.
  var _hasOtherNumber = false;

  @override
  void initState() {
    super.initState();
    widget.pages.ownFoods.foods.addFollower(_onFoodChanged);
  }

  @override
  void dispose() {
    widget.pages.ownFoods.foods.removeFollower(_onFoodChanged);
    _cooking.dispose();
    super.dispose();
  }

  Future<void> _onFoodChanged(OwnFood food, {Food? before}) =>
      _cooking.foodChanged(food, before: before);

  void _divide(int portions, int? mealsPerDay) => unawaited(
    _cooking.setDivision((portions: portions, mealsPerDay: mealsPerDay)),
  );

  Future<void> _cook() async {
    if (isSaving || isHasty) return;
    for (final field in [_daysField, _mealsField, _portionsField]) {
      if (field.currentState case final it? when it.isWrong) return it.show();
    }
    final meal = _cooking.meal!;
    final isCooked = await save(
      () => widget.pages.pots.cook((
        recipeId: widget.recipe.meal.id,
        name: widget.recipe.name,
        meal: meal,
        division: (portions: meal.portions, mealsPerDay: meal.mealsPerDay),
        cookedOn: _day ?? DateTime.now(),
      )),
    );
    if (isCooked && mounted) widget.pages.showPots(context);
  }

  void _askDay() {
    if (isSaving || isHasty) return;
    openPage(
      context,
      CookedDayPage(day: _day, onPick: (day) => setState(() => _day = day)),
    );
  }

  void _changeAmounts() {
    if (isSaving || isHasty) return;
    openPage(
      context,
      MealPage(
        title: widget.recipe.name,
        note: AppTexts.of(context).onlyThisPot,
        done: AppTexts.of(context).done,
        hasNote: false,
        cooking: _cooking,
        openFoods: widget.pages.openFoods,
        ownFoods: widget.pages.ownFoods,
        targets: widget.pages.targets,
        onAdd: (from, foods) => widget.pages.addFood(from, foods, _cooking),
        onSave: closePage,
      ),
      name: MealPage.name,
    );
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: _cooking,
      builder: (context, _) => _page(context, _cooking.meal!),
    ),
  );

  Widget _page(BuildContext context, OpenMeal meal) {
    final texts = AppTexts.of(context);
    final isEmpty = meal.ingredients.isEmpty;
    return AppPage(
      title: widget.recipe.name,
      onBack: goBack,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        // An empty pot has nothing to count; the row above leads to the foods.
        if (!isEmpty)
          AppButton(texts.countWhatsLeft, onTap: () => unawaited(_cook())),
      ],
      children: [
        ..._portions(texts, meal),
        if (isEmpty)
          AppNote(texts.potEmpty, icon: AppIcons.warning, isWarning: true)
        else
          ServingValues(texts.onePortion, meal.portion),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(
              texts.cookedOn,
              text: texts.recentDay(
                _day ?? DateTime.now(),
                today: DateTime.now(),
              ),
              changeLabel: texts.change,
              onTap: _askDay,
            ),
            AppRow(
              texts.anythingDifferent,
              text: meal.pot == widget.recipe.meal.pot
                  ? texts.amountsForPot
                  : texts.changedForPot,
              isLast: true,
              onTap: _changeAmounts,
            ),
          ],
        ),
      ],
    );
  }

  /// Days and meals a day if the pot was cooked for them, otherwise only the
  /// portions.
  List<Widget> _portions(AppTexts texts, OpenMeal meal) {
    if ((meal.mealsPerDay, meal.days) case (final meals?, final days?)
        when !_hasOtherNumber) {
      return [
        CountStepper(
          texts.daysName,
          key: _daysField,
          value: days,
          most: mostPortions ~/ meals,
          onChanged: (days) => _divide(days * meals, meals),
        ),
        CountStepper(
          texts.mealsPerDayName,
          key: _mealsField,
          value: meals,
          most: mostPortions ~/ days,
          onChanged: (meals) => _divide(days * meals, meals),
        ),
        Semantics(
          liveRegion: true,
          child: AppText(
            texts.portions(meal.portions),
            AppTextStyle.pageTitle,
            align: TextAlign.center,
          ),
        ),
        AppButton(
          texts.otherNumber,
          kind: ButtonKind.link,
          onTap: () => setState(() => _hasOtherNumber = true),
        ),
      ];
    }
    return [
      CountStepper(
        texts.howManyGot,
        key: _portionsField,
        name: texts.portionsName,
        value: meal.portions,
        onChanged: (portions) => _divide(
          portions,
          // More meals a day than there are portions would be no day.
          switch (meal.mealsPerDay ?? widget.recipe.meal.mealsPerDay) {
            final meals? when meals <= portions => meals,
            _ => null,
          },
        ),
      ),
    ];
  }
}

/// Asks for the day on which something was cooked: one of the last two weeks,
/// as nobody counts portions that are older.
class CookedDayPage extends StatelessWidget {
  const CookedDayPage({super.key, required this.day, required this.onPick});

  /// Null for today.
  final DateTime? day;

  /// Gets null for today.
  final ValueChanged<DateTime?> onPick;

  static const _days = 14;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final today = DateTime.now();
    bool isSame(DateTime a, DateTime b) =>
        a.year == b.year && a.month == b.month && a.day == b.day;
    return AppPage(
      title: texts.whenCooked,
      onBack: () => closePage(context),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < _days; i++)
              if (DateTime(today.year, today.month, today.day - i)
                  case final it)
                ChoiceRow(
                  texts.recentDay(it, today: today),
                  isSelected: isSame(it, day ?? today),
                  onTap: () {
                    onPick(i == 0 ? null : it);
                    closePage(context);
                  },
                ),
          ],
        ),
      ],
    );
  }
}
