// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../data/store_exception.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/navigation.dart';
import 'amount_entry.dart';
import 'foods_gate.dart';
import 'own_food_pages.dart';
import 'own_food_questions.dart';
import 'saving.dart';

/// Changes the amount of an ingredient or takes it out.
class IngredientPage extends StatefulWidget {
  const IngredientPage({
    super.key,
    required this.cooking,
    required this.ingredient,
    required this.openFoods,
    this.ownFoods,
  });

  final Cooking cooking;
  final OpenIngredient ingredient;
  final OpenFoods openFoods;

  /// Leads to where the values come from, and to changing them.
  final OwnFoodPages? ownFoods;

  @override
  State<IngredientPage> createState() => _IngredientPageState();
}

class _IngredientPageState extends State<IngredientPage> with Saving {
  final _focus = FocusNode();
  final _weightFocus = FocusNode();

  /// Begins with what is stored, and is that as long as nobody touches it.
  late final _entry = AmountEntry(
    grams: widget.ingredient.grams,
    entered: widget.ingredient.entered,
    portions: widget.cooking.meal?.portions ?? 1,
    isGramsFirst: GymView.of(context),
  );

  /// The amount that could not be stored.
  (double, Entered?)? _notSaved;

  /// A food the user has made of this one, which is stored but could not take
  /// its place in the pot yet.
  OwnFood? _waiting;

  /// As it is now: its food can be changed from here. On its way out of the pot
  /// it is still what it was.
  OpenIngredient get _ingredient => _last =
      widget.cooking.meal?.ingredients
          .where((it) => it.id == widget.ingredient.id)
          .firstOrNull ??
      _last;
  late OpenIngredient _last = widget.ingredient;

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
    super.dispose();
  }

  /// [isByButton] says yes to what stands there, also to its unit.
  Future<void> _save({bool isByButton = true}) async {
    final grams = _entry.wholeGrams;
    if (grams == null) {
      return focusField(
        _entry.missingField(focus: _focus, weightFocus: _weightFocus),
      );
    }
    final entered = isByButton ? _entry.enteredByButton : _entry.enteredNow;
    final newWeight = _entry.newWeight;
    // Looking at an ingredient is no change of the meal.
    final isSaved = await save(() async {
      await _putWaiting();
      if (newWeight.isNotEmpty) {
        await _weights?.set(_UsedFood(_ingredient), newWeight);
      }
      if (grams != _entry.grams || entered != _entry.entered) {
        await widget.cooking.setGrams(_ingredient, grams, entered: entered);
      }
    });
    if (!mounted) return;
    if (isSaved) return closePage(context);
    if (saveProblem != null) setState(() => _notSaved = (grams, entered));
  }

  /// A new amount that can go into the meal and is not stored yet. One that
  /// could not be stored, which the page has said, holds nobody back.
  bool get _hasNewNumber =>
      _entry.isChanged && (_entry.wholeGrams, _entry.enteredNow) != _notSaved;

  /// Keeps the new number of this pot, as the button does. A weight counts for
  /// later meals too: only the button stores it, and the page asks before one
  /// that was typed is thrown away.
  void _back() {
    if (isSaving) return;
    if (_entry.hasNewWeight) {
      openPage(context, LeaveFormPage(onLeave: () => closePage(context)));
    } else if (_hasNewNumber) {
      unawaited(_save(isByButton: false));
    } else {
      goBack();
    }
  }

  Future<void> _takeOut() async {
    final isOut = await save(() => widget.cooking.takeOut(_ingredient));
    if (isOut && mounted) closePage(context);
  }

  /// The copy that the user has made of its food takes its place in the pot:
  /// that is why somebody makes one from here.
  Future<void> _useCopy(OwnFood food) {
    _waiting = food;
    return save(_putWaiting);
  }

  /// If that fails, the next "Save" tries it again with the same copy.
  Future<void> _putWaiting() async {
    final waiting = _waiting;
    if (waiting == null) return;
    // A corrected product: its ingredients were given the new food already.
    if (_ingredient.foodSource == waiting.source &&
        _ingredient.foodKey == waiting.key) {
      _waiting = null;
      return;
    }
    // It may have been changed since.
    final food = widget.ownFoods?.foods.withCode(waiting.code) ?? waiting;
    await widget.cooking.setFood(_ingredient, food, food.name);
    _waiting = null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.cooking, _weights]),
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    return PopScope(
      canPop: !isSaving && !_hasNewNumber && !_entry.hasNewWeight,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: FoodsGate(
        openFoods: widget.openFoods,
        title: texts.howMuch,
        onBack: _back,
        builder: (context, foods) {
          final food = _waiting ?? _foodOf(foods, _ingredient);
          final name = ingredientName(foods, _ingredient);
          final code = foodCode(_ingredient.foodSource, _ingredient.foodKey);
          final weights =
              _weights?.of(foods, code) ?? const <KitchenUnit, UnitWeight>{};
          _entry.use(
            weights,
            ours: _weights?.of(foods, code, ours: true) ?? const {},
            units: texts.units,
          );
          final isUnread = _weights?.problem != null;
          final grams = _entry.wholeGrams;
          return AppPage(
            title: name,
            onBack: _back,
            action: switch (food) {
              final food? => widget.ownFoods?.infoAction(
                context,
                foods,
                food: food,
                per100Grams:
                    _waiting?.per100Grams ?? _ingredient.ingredient.per100Grams,
                name: _waiting?.name ?? name,
                isSaving: () => isSaving,
                onOther: (food) => unawaited(_useCopy(food)),
              ),
              null => null,
            },
            foot: [
              if (saveProblem case final problem?)
                if (_waiting case final food?)
                  Semantics(
                    liveRegion: true,
                    child: AppNote(
                      problem == StoreProblem.diskFull
                          ? texts.copyNotInPotFull(food.name)
                          : texts.copyNotInPot(food.name),
                      icon: AppIcons.warning,
                      isWarning: true,
                    ),
                  )
                else
                  NotSavedNote(problem),
              AppButton(
                _entry.button(texts, texts.save),
                onTap: () {
                  if (!isHasty) unawaited(_save());
                },
              ),
            ],
            children: [
              const SizedBox(height: AppSizes.gap),
              AmountInput(
                _entry,
                foodName: name,
                gramsLabel: texts.inThePot,
                focus: _focus,
                weightFocus: _weightFocus,
                isHasty: () => isHasty || isSaving,
                canChangeWeight: !isUnread,
                onChanged: () => setState(() {}),
                onDone: () => unawaited(_save()),
              ),
              if (weights.isNotEmpty && isUnread) const OwnWeightsUnread(),
              if (grams != null && GymView.of(context))
                GymBox(
                  Ingredient(
                    per100Grams: _ingredient.ingredient.per100Grams,
                    grams: grams,
                  ).nutrients,
                  head: _entry.inGrams(texts),
                )
              else if (grams != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppText(
                        texts.shownServing(
                          Ingredient(
                            per100Grams: _ingredient.ingredient.per100Grams,
                            grams: grams,
                          ).nutrients,
                          Nutrient.calories,
                        ),
                        AppTextStyle.smallStepperNumber,
                        align: TextAlign.center,
                      ),
                      if (_entry.inGrams(texts) case final amount?)
                        AppText(
                          amount,
                          AppTextStyle.unit,
                          color: context.colors.muted,
                          align: TextAlign.center,
                        ),
                    ],
                  ),
                ),
              if (weights.isEmpty && food != null)
                ?widget.ownFoods?.usePieces(
                  context,
                  foods,
                  food: food,
                  name: name,
                  isSaving: () => isSaving || isHasty,
                ),
              if (food != null)
                ?widget.ownFoods?.missingCalories(
                  context,
                  food: food,
                  isSaving: () => isSaving,
                  onOther: (food) => unawaited(_useCopy(food)),
                ),
              const SizedBox(height: AppSizes.gap),
              AppButton(
                texts.takeItOut,
                kind: ButtonKind.secondary,
                icon: AppIcons.bin,
                isWarning: true,
                onTap: () {
                  if (!isHasty) unawaited(_takeOut());
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

/// What to call [ingredient] in the app's language: a basic food as in the
/// search, anything else by the name it was put in with.
String ingredientName(FoodCatalogue foods, OpenIngredient ingredient) {
  final food = _basicFood(foods, ingredient);
  return food == null ? ingredient.foodName : foods.nameOf(food);
}

/// The food in the app's list that [ingredient] was made of, if it is there.
BasicFood? _basicFood(FoodCatalogue foods, OpenIngredient ingredient) =>
    ingredient.foodSource == 'basic' ? foods.foods[ingredient.foodKey] : null;

/// The food that [ingredient] was made of, for the page about it. A product, or
/// one of the user's own, is there also after it was deleted, with the ingredient's copy.
Food? _foodOf(FoodCatalogue foods, OpenIngredient ingredient) =>
    switch (ingredient.foodSource) {
      OwnFood.sourceName || Product.sourceName => _UsedFood(ingredient),
      _ => _basicFood(foods, ingredient),
    };

final class _UsedFood implements Food {
  const _UsedFood(this._ingredient);

  final OpenIngredient _ingredient;

  @override
  String get source => _ingredient.foodSource;

  @override
  String get key => _ingredient.foodKey;

  @override
  String get code => foodCode(source, key);

  @override
  Nutrients get per100Grams => _ingredient.ingredient.per100Grams;

  /// A meal has no copy of it.
  @override
  bool? get isPer100Millilitres => null;
}
