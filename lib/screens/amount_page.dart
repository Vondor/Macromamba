// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/gym_view.dart';
import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/open_food_facts.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/food_names.dart';
import '../widgets/navigation.dart';
import 'amount_entry.dart';
import 'eaten_at.dart';
import 'foods_gate.dart';
import 'own_food_pages.dart';
import 'own_food_questions.dart';
import 'saving.dart';

/// Asks how much of a food goes into the pot, or with [at] how much of it was
/// eaten: in pieces and spoons, or in grams.
class AmountPage extends StatefulWidget {
  const AmountPage({
    super.key,
    required this.food,
    required this.openFoods,
    this.ownFoods,
    required this.onPut,
    required this.onDone,
    this.at,
    this.last,
  });

  final Food food;
  final OpenFoods openFoods;

  /// Leads to where the values come from, and to changing them.
  final OwnFoodPages? ownFoods;

  /// Stores it. The page stays open if that fails.
  final Future<void> Function(NewIngredient ingredient, {Entered? entered})
  onPut;

  /// Leads on once it is stored.
  final void Function(BuildContext context) onDone;

  /// When it was eaten, which the page asks for too. Null for a pot.
  final EatenAt? at;

  /// The amount that the page begins with.
  final ({double grams, Entered? entered})? last;

  @override
  State<AmountPage> createState() => _AmountPageState();
}

class _AmountPageState extends State<AmountPage> with Saving {
  final _focus = FocusNode();
  final _weightFocus = FocusNode();

  /// Null until the foods are open: they say in which units it can be.
  AmountEntry? _entry;

  /// Another one once the user has made a copy.
  late Food _picked = widget.food;

  /// An own food as it is now, for it can be changed from here.
  Food get _food => widget.ownFoods?.foods.withCode(_picked.code) ?? _picked;

  void _use(OwnFood food) => setState(() => _picked = food);

  UnitWeights? get _weights => widget.ownFoods?.foods.weights;

  @override
  void initState() {
    super.initState();
    final weights = _weights;
    if (weights?.problem != null) unawaited(weights!.load());
  }

  @override
  void dispose() {
    _focus.dispose();
    _weightFocus.dispose();
    widget.at?.dispose();
    super.dispose();
  }

  Future<void> _put(FoodCatalogue foods) async {
    final entry = _entry!;
    final grams = entry.wholeGrams;
    if (grams == null) {
      return focusField(
        entry.missingField(focus: _focus, weightFocus: _weightFocus),
      );
    }
    final food = _food;
    final entered = entry.enteredByButton;
    final newWeight = entry.newWeight;
    final isPut = await save(() async {
      if (newWeight.isNotEmpty) await _weights?.set(food, newWeight);
      await widget.onPut((
        foodSource: food.source,
        foodKey: food.key,
        foodName: foodName(foods, food),
        per100Grams: food.per100Grams,
        grams: grams,
      ), entered: entered);
    });
    if (isPut && mounted) widget.onDone(context);
  }

  bool get _hasNewWeight => _entry?.hasNewWeight ?? false;

  /// Nothing goes into the pot. A weight that was typed in for later is not
  /// thrown away without a word.
  void _back() {
    if (isSaving || !_hasNewWeight) return goBack();
    openPage(context, LeaveFormPage(onLeave: () => closePage(context)));
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return PopScope(
      canPop: !isSaving && !_hasNewWeight,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: FoodsGate(
        openFoods: widget.openFoods,
        title: texts.howMuch,
        onBack: _back,
        builder: (context, foods) => ListenableBuilder(
          listenable: Listenable.merge([_weights]),
          builder: (context, _) => _page(context, foods),
        ),
      ),
    );
  }

  Widget _page(BuildContext context, FoodCatalogue foods) {
    final texts = AppTexts.of(context);
    final food = _food;
    final weights =
        _weights?.of(foods, food.code) ?? const <KitchenUnit, UnitWeight>{};
    final entry = _entry ??= AmountEntry(
      // What was in grams last time is so again.
      unit: widget.last == null ? _weights?.firstUnit(foods, food.code) : null,
      grams: widget.last?.grams,
      entered: widget.last?.entered,
      isGramsFirst: GymView.of(context),
      isNew: true,
    );
    entry.use(
      weights,
      ours: _weights?.of(foods, food.code, ours: true) ?? const {},
      units: texts.units,
    );
    final isUnread = _weights?.problem != null;
    return AppPage(
      title: foodName(foods, food),
      subtitle: switch (food) {
        BasicFood() => exactNames(texts, foods, food),
        Product() => openFoodFactsName,
        _ => texts.yourOwnFood,
      },
      onBack: _back,
      action: widget.ownFoods?.infoAction(
        context,
        foods,
        food: food,
        per100Grams: food.per100Grams,
        name: foodName(foods, food),
        isSaving: () => isSaving,
        onOther: _use,
      ),
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        AppButton(
          entry.button(texts, switch (widget.at) {
            final at? => addButton(texts, at),
            null => texts.putInPot,
          }),
          onTap: () {
            if (!isHasty) unawaited(_put(foods));
          },
        ),
      ],
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppHeading(texts.howMuch),
            if (widget.at == null)
              AppText(
                texts.forWholePot,
                AppTextStyle.note,
                color: context.colors.muted,
              ),
          ],
        ),
        AmountInput(
          entry,
          foodName: foodName(foods, food),
          gramsLabel: null,
          focus: _focus,
          weightFocus: _weightFocus,
          isHasty: () => isHasty || isSaving,
          canChangeWeight: !isUnread,
          onChanged: () => setState(() {}),
          onDone: () => unawaited(_put(foods)),
        ),
        if (weights.isNotEmpty && isUnread) const OwnWeightsUnread(),
        _calories(texts, entry),
        if (widget.at case final at?)
          WhenRow(at, isSaving: () => isSaving || isHasty),
        if (weights.isEmpty)
          ?widget.ownFoods?.usePieces(
            context,
            foods,
            food: food,
            name: foodName(foods, food),
            isSaving: () => isSaving || isHasty,
          ),
        ?widget.ownFoods?.missingCalories(
          context,
          food: food,
          isSaving: () => isSaving,
          onOther: _use,
        ),
      ],
    );
  }

  Widget _calories(AppTexts texts, AmountEntry entry) {
    final grams = entry.wholeGrams;
    final per100Grams = _food.per100Grams;
    final isGym = GymView.of(context);
    if (grams == null) {
      return AppBox(
        children: [
          AppText(
            texts.valuesPer100Grams(
              per100Grams,
              isGym: isGym,
              isPer100Millilitres: _food.isPer100Millilitres,
            ),
            AppTextStyle.unit,
            color: context.colors.muted,
          ),
        ],
      );
    }
    final added = Ingredient(per100Grams: per100Grams, grams: grams).nutrients;
    // Typed grams stand in the field already.
    final head = [texts.thatAdds, ?entry.inGrams(texts)].join('\n');
    if (isGym) return GymBox(added, head: head);
    return MergeSemantics(
      child: AppBox(
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppSizes.gap,
              children: [
                AppText(head, AppTextStyle.unit, color: context.colors.muted),
                AppText(
                  texts.shownServing(added, Nutrient.calories),
                  AppTextStyle.smallStepperNumber,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
