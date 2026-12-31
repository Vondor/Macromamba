// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/grams.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/typed_number.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/grams_input.dart';
import '../widgets/navigation.dart';
import 'meal_page.dart';
import 'saving.dart';

/// Asks what the whole pot weighs after cooking and shows what 100 g of it
/// have. Step M5.3 of docs/BUILD_PLAN.md lets people log a weighed plate.
class FinishedPage extends StatefulWidget {
  const FinishedPage({super.key, required this.cooking});

  final Cooking cooking;

  @override
  State<FinishedPage> createState() => _FinishedPageState();
}

/// The food weighs more than that even without any water. It can be saved
/// nevertheless, and the page of the meal says so too.
class ImpossibleWeight extends StatelessWidget {
  const ImpossibleWeight({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: AppNote(
      AppTexts.of(context).weightImpossible,
      icon: AppIcons.warning,
      isWarning: true,
    ),
  );
}

class _FinishedPageState extends State<FinishedPage> with Saving {
  /// An example, as in the approved picture. In US units a round number too.
  static double _plateGrams(Units units) => switch (units) {
    Units.metric => 400,
    Units.us => WeightUnit.ounce.gramsOf(14),
  };

  final _focus = FocusNode();
  late final double? _stored = widget.cooking.meal!.finishedGrams;

  /// Null until the weight is touched.
  TypedNumber? _typed;
  double? _notSaved;

  double? get _grams => switch (_typed) {
    null => _stored,
    final typed => gramsOf(typed),
  };

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _save(void Function(BuildContext context) leave) async {
    final grams = _grams;
    if (grams == null) return focusField(_focus);
    final isSaved = await save(() async {
      if (grams != _stored) await widget.cooking.setFinishedGrams(grams);
    });
    if (!mounted) return;
    if (isSaved) return leave(context);
    if (saveProblem != null) setState(() => _notSaved = grams);
  }

  static void _toMeal(BuildContext context) =>
      closeUntil(context, MealPage.name);

  void _done() => unawaited(_save(_toMeal));

  /// As on the page of an ingredient: a new number is kept, unless it could
  /// not be stored, which the page has said.
  bool get _hasNewNumber =>
      _grams != null && _grams != _stored && _grams != _notSaved;

  void _back() {
    if (!isSaving && _hasNewNumber) {
      unawaited(_save(closePage));
    } else {
      goBack();
    }
  }

  Future<void> _remove() async {
    final isRemoved = await save(() => widget.cooking.setFinishedGrams(null));
    if (isRemoved && mounted) _toMeal(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final meal = widget.cooking.meal!;
    final grams = _grams;
    final typed = _typed ?? const NothingTyped();
    final screen = MediaQuery.of(context);
    final aboveKeyboard = screen.size.height - screen.viewInsets.bottom;
    return PopScope(
      canPop: !isSaving && !_hasNewNumber,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: AppPage(
        title: texts.finishedMeal,
        onBack: _back,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            grams != null ? texts.done : gramsButton(texts, typed, texts.done),
            onTap: _done,
          ),
        ],
        children: [
          AppText(
            texts.finishedMealHint,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
          NumberField(
            texts.finishedWeightField,
            initialValue: _stored,
            isWeight: true,
            focus: _focus,
            hasFocusAtFirst: _stored == null,
            onChanged: (typed) => setState(() => _typed = typed),
            onDone: _done,
            // For the warning, also in large text. The field itself has to
            // stay in sight on a phone that lies on its side.
            roomBelow: math.min(200, aboveKeyboard / 2),
          ),
          if (grams == null)
            AppNote(texts.whyWeigh)
          else if (meal.canWeigh(grams)) ...[
            ..._result(texts, meal, grams),
            AppNote(_explanation(texts, meal, grams)),
          ] else
            // Instead of numbers that are wrong too, and where the keyboard
            // does not cover it.
            const ImpossibleWeight(),
          if (_stored != null)
            AppButton(
              texts.removeWeight,
              kind: ButtonKind.secondary,
              icon: AppIcons.bin,
              isWarning: true,
              onTap: () => unawaited(_remove()),
            ),
        ],
      ),
    );
  }

  List<Widget> _result(AppTexts texts, OpenMeal meal, double grams) {
    final plateGrams = _plateGrams(texts.units);
    final plate = meal.plateIf(grams, grams: plateGrams);
    final isGym = GymView.of(context);
    final hasNumber = [Nutrient.calories, if (isGym) Nutrient.protein].any(
      (it) => roundForDisplay(plate[it], it, ShownFor.serving) is ShownNumber,
    );
    return [
      AppBox(
        children: [
          Per100GramsNumbers(
            meal.per100GramsIf(grams),
            label: texts.withOunces(texts.hundredGramsOfIt),
          ),
        ],
      ),
      // Nobody can take more than there is. Without a number the box above has
      // said it all.
      if (grams >= plateGrams && hasNumber)
        MergeSemantics(
          child: AppBox(
            children: [
              AppText(
                texts.plateQuestion(texts.enteredGrams(plateGrams)),
                AppTextStyle.note,
                color: context.colors.muted,
              ),
              AppText(
                texts.plateAnswer(
                  texts.values(plate, isGym: isGym, isInside: true),
                ),
                AppTextStyle.pageTitle,
              ),
            ],
          ),
        ),
    ];
  }

  /// Why the finished meal weighs something else than what went into it.
  static String _explanation(AppTexts texts, OpenMeal meal, double grams) {
    final ingredients = meal.ingredientGrams;
    final gained = gainedGrams(finished: grams, ingredients: ingredients);
    final all = texts.enteredGrams(ingredients);
    final difference = texts.enteredGrams(gained.abs());
    return switch (gained) {
      > 0 => texts.potHeavier(all, difference),
      < 0 => texts.potLighter(all, difference),
      _ => texts.potSameWeight,
    };
  }
}
