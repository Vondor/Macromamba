// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/basic_foods.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/food_names.dart';
import '../widgets/grams_input.dart';
import 'food_info_page.dart';
import 'foods_gate.dart';
import 'saving.dart';

/// Asks how much of a food goes into the pot, in grams. Step M3.2 of
/// docs/BUILD_PLAN.md adds pieces and spoons.
class AmountPage extends StatefulWidget {
  const AmountPage({
    super.key,
    required this.food,
    required this.openFoods,
    required this.onPut,
    required this.onDone,
  });

  final BasicFood food;
  final OpenFoods openFoods;

  /// Stores it. The page stays open if that fails.
  final Future<void> Function(NewIngredient ingredient) onPut;

  /// Leads on once it is stored.
  final void Function(BuildContext context) onDone;

  @override
  State<AmountPage> createState() => _AmountPageState();
}

class _AmountPageState extends State<AmountPage> with Saving {
  final _focus = FocusNode();
  TypedNumber _typed = const NothingTyped();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _put(FoodCatalogue foods) async {
    final grams = gramsOf(_typed);
    if (grams == null) return focusField(_focus);
    final isPut = await save(
      () => widget.onPut((
        foodSource: 'basic',
        foodKey: widget.food.code,
        foodName: foods.nameOf(widget.food),
        per100Grams: widget.food.per100Grams,
        grams: grams,
      )),
    );
    if (isPut && mounted) widget.onDone(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      FoodsGate(
        openFoods: widget.openFoods,
        title: texts.howMuch,
        onBack: goBack,
        builder: (context, foods) => AppPage(
          title: foods.nameOf(widget.food),
          subtitle: exactNames(texts, foods, widget.food),
          onBack: goBack,
          action: foodInfoAction(
            context,
            name: foods.nameOf(widget.food),
            translation: foods.translationOf(widget.food),
            food: widget.food,
            per100Grams: widget.food.per100Grams,
            isSaving: () => isSaving,
          ),
          foot: [
            if (saveProblem case final problem?) NotSavedNote(problem),
            AppButton(
              gramsButton(texts, _typed, texts.putInPot),
              onTap: () => unawaited(_put(foods)),
            ),
          ],
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppHeading(texts.howMuch),
                AppText(
                  texts.forWholePot,
                  AppTextStyle.note,
                  color: context.colors.muted,
                ),
              ],
            ),
            GramsInput(
              texts.inGrams,
              focus: _focus,
              hasFocusAtFirst: true,
              onChanged: (typed) => setState(() => _typed = typed),
              onDone: () => unawaited(_put(foods)),
            ),
            _calories(texts),
          ],
        ),
      ),
    );
  }

  Widget _calories(AppTexts texts) {
    final grams = gramsOf(_typed);
    final per100Grams = widget.food.per100Grams;
    if (grams == null) {
      return AppBox(
        children: [
          AppText(
            texts.caloriesPer100Grams(per100Grams),
            AppTextStyle.unit,
            color: context.colors.muted,
          ),
        ],
      );
    }
    final added = Ingredient(per100Grams: per100Grams, grams: grams).nutrients;
    return MergeSemantics(
      child: AppBox(
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSizes.gap,
            children: [
              AppText(
                texts.thatAdds,
                AppTextStyle.unit,
                color: context.colors.muted,
              ),
              AppText(
                texts.shownServing(added, Nutrient.calories),
                AppTextStyle.smallStepperNumber,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
