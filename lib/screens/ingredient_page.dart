// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/theme.dart';
import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../data/own_food_store.dart';
import '../data/store_exception.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/grams_input.dart';
import '../widgets/navigation.dart';
import 'foods_gate.dart';
import 'own_food_pages.dart';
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

  /// Null until the amount is touched.
  TypedNumber? _typed;
  double? _notSaved;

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

  double? get _grams => switch (_typed) {
    null => _ingredient.grams,
    final typed => gramsOf(typed),
  };

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final grams = _grams;
    if (grams == null) return focusField(_focus);
    // Looking at an ingredient is no change of the meal.
    final isSaved = await save(() async {
      await _putWaiting();
      if (grams != _ingredient.grams) {
        await widget.cooking.setGrams(_ingredient, grams);
      }
    });
    if (!mounted) return;
    if (isSaved) return closePage(context);
    if (saveProblem != null) setState(() => _notSaved = grams);
  }

  /// A new number that can go into the meal and is not stored yet. One that
  /// could not be stored, which the page has said, holds nobody back.
  bool get _hasNewNumber =>
      _grams != null && _grams != _ingredient.grams && _grams != _notSaved;

  /// Keeps the new number, as the button does.
  void _back() {
    if (!isSaving && _hasNewNumber) {
      unawaited(_save());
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
    // It may have been changed since.
    final food = widget.ownFoods?.foods.withCode(waiting.code) ?? waiting;
    await widget.cooking.setFood(_ingredient, food, food.name);
    _waiting = null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.cooking,
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final grams = _grams;
    final typed = _typed;
    return PopScope(
      canPop: !isSaving && !_hasNewNumber,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: FoodsGate(
        openFoods: widget.openFoods,
        title: texts.howMuch,
        onBack: _back,
        builder: (context, foods) {
          final food = _waiting ?? _foodOf(foods, _ingredient);
          return AppPage(
            title: ingredientName(foods, _ingredient),
            onBack: _back,
            action: switch (food) {
              final food? => widget.ownFoods?.infoAction(
                context,
                foods,
                food: food,
                per100Grams:
                    _waiting?.per100Grams ?? _ingredient.ingredient.per100Grams,
                name: _waiting?.name ?? ingredientName(foods, _ingredient),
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
                typed == null
                    ? texts.save
                    : gramsButton(texts, typed, texts.save),
                onTap: () => unawaited(_save()),
              ),
            ],
            children: [
              const SizedBox(height: AppSizes.gap),
              GramsInput(
                texts.inThePot,
                initialGrams: _ingredient.grams,
                focus: _focus,
                onChanged: (typed) => setState(() => _typed = typed),
                onDone: () => unawaited(_save()),
              ),
              if (grams != null)
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: AppText(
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
                onTap: () => unawaited(_takeOut()),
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

/// The food that [ingredient] was made of, for the page about it. One of the
/// user's own is there also after it was deleted, with the ingredient's copy.
Food? _foodOf(FoodCatalogue foods, OpenIngredient ingredient) =>
    switch (ingredient.foodSource) {
      OwnFood.sourceName => _UsedFood(ingredient),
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
}
