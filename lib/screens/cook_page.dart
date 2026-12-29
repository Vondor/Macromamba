// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/app_database.dart';
import '../data/basic_foods.dart';
import '../data/food_catalogue.dart';
import '../data/food_uses.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/often_used.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'amount_page.dart';
import 'foods_gate.dart';
import 'meal_page.dart';
import 'saving.dart';
import 'search_page.dart';

/// The first tab: begins a meal, or goes on with the unfinished one.
class CookPage extends StatefulWidget {
  const CookPage({super.key, required this.store, required this.openFoods});

  final AppDatabase store;
  final OpenFoods openFoods;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> with Saving {
  late final _cooking = Cooking(widget.store);
  var _uses = const <FoodUse>[];
  var _usesAsked = 0;

  @override
  void initState() {
    super.initState();
    _cooking.addListener(_onMeal);
    unawaited(_cooking.load());
  }

  @override
  void dispose() {
    _cooking.dispose();
    super.dispose();
  }

  void _onMeal() {
    setState(() {});
    unawaited(_readUses());
  }

  Future<void> _readUses() async {
    final asked = ++_usesAsked;
    try {
      final uses = await readFoodUses(widget.store);
      // Not if a later change has been read already.
      if (mounted && asked == _usesAsked) setState(() => _uses = uses);
    } catch (_) {
      // The list from before is good enough to go on with.
    }
  }

  /// Without the foods that are [inPot] already.
  List<String> _oftenUsed(FoodCatalogue foods, {OpenMeal? inPot}) {
    final codes = {
      for (final it in inPot?.ingredients ?? const <OpenIngredient>[])
        if (it.foodSource == 'basic') it.foodKey,
    };
    return oftenUsed(
      _uses,
      exists: (code) => foods.foods[code] != null && !codes.contains(code),
    );
  }

  bool get _hasMeal => _cooking.meal?.ingredients.isNotEmpty ?? false;

  Future<void> _goToEarlier() async {
    final isThere = await save(_cooking.goToEarlier);
    if (isThere && mounted) openPage(context, _mealPage(), name: MealPage.name);
  }

  /// Each step is opened from the page before it, [from].
  void _search(
    BuildContext from,
    FoodCatalogue foods, {
    required bool isNewMeal,
  }) => openPage(
    from,
    SearchPage(
      openFoods: widget.openFoods,
      isNewMeal: isNewMeal && _hasMeal,
      oftenUsed: _oftenUsed(foods, inPot: isNewMeal ? null : _cooking.meal),
      onPick: (from, food) => _askAmount(from, food, isNewMeal: isNewMeal),
    ),
  );

  void _askAmount(
    BuildContext from,
    BasicFood food, {
    required bool isNewMeal,
  }) => openPage(
    from,
    AmountPage(
      food: food,
      openFoods: widget.openFoods,
      onPut: isNewMeal ? _cooking.start : _cooking.add,
      onDone: (from) => isNewMeal
          ? openPageAfterFirst(from, _mealPage(), name: MealPage.name)
          : closeUntil(from, MealPage.name),
    ),
  );

  Widget _mealPage() => MealPage(
    cooking: _cooking,
    openFoods: widget.openFoods,
    onAdd: (from, foods) => _search(from, foods, isNewMeal: false),
  );

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return FoodsGate(
      openFoods: widget.openFoods,
      title: texts.cookTitle,
      builder: (context, foods) {
        // Nobody begins a new meal before it is known that there is one.
        if (!_cooking.isLoaded) return WaitingPage(title: texts.cookTitle);
        final meal = _cooking.meal;
        final hasMeal = _hasMeal;
        final problem = _cooking.readProblem;
        return AppPage(
          title: texts.cookTitle,
          children: [
            if (problem != null) AppNote(texts.mealUnread),
            if (meal != null && hasMeal)
              _GoOnBox(
                meal,
                onTap: () =>
                    openPage(context, _mealPage(), name: MealPage.name),
              ),
            if (_cooking.earlier case final earlier?)
              AppButton(
                texts.earlierMeal(
                  texts.foodsInMeal(earlier.ingredients.length),
                ),
                kind: ButtonKind.secondary,
                onTap: () => unawaited(_goToEarlier()),
              ),
            if (saveProblem case final problem?) NotSavedNote(problem),
            _SearchButton(
              hint: hasMeal ? texts.startNew : texts.searchHint,
              onTap: () => _search(context, foods, isNewMeal: true),
            ),
            if (!hasMeal) ...[
              OftenUsed(
                foods: foods,
                codes: _oftenUsed(foods),
                onPick: (food) => _askAmount(context, food, isNewMeal: true),
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSizes.page),
                child: AppText(
                  texts.pickFoods,
                  AppTextStyle.body,
                  color: context.colors.muted,
                  align: TextAlign.center,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Leads back to the unfinished meal.
class _GoOnBox extends StatelessWidget {
  const _GoOnBox(this.meal, {required this.onTap});

  final OpenMeal meal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    final foods = texts.foodsInMeal(meal.ingredients.length);
    final calories = roundForDisplay(
      meal.total[Nutrient.calories],
      Nutrient.calories,
      ShownFor.serving,
    );
    return AppBox(
      onTap: onTap,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(texts.goOnWithMeal, AppTextStyle.switchTitle),
                  AppText(
                    calories is ShownUnknown
                        ? '$foods\n${texts.caloriesUnknown}'
                        : texts.soFar(
                            foods,
                            texts.shownAmount(calories, Nutrient.calories.unit),
                          ),
                    AppTextStyle.note,
                    color: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSizes.gap),
            AppIcon(AppIcons.next, color: muted),
          ],
        ),
      ],
    );
  }
}

/// Looks like the search field of the page it opens.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = AppTexts.of(context);
    return Tappable(
      onTap: onTap,
      label: texts.searchLabel,
      hint: hint,
      border: colors.line,
      radius: AppSizes.fieldRadius,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          child: Row(
            children: [
              AppIcon(AppIcons.search, color: colors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: AppText(hint, AppTextStyle.body, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
