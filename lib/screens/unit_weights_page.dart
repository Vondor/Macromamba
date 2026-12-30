// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/own_foods.dart';
import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/kitchen_weights.dart';
import '../domain/kitchen_unit.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/grams_input.dart';
import '../widgets/navigation.dart';
import 'amount_entry.dart';
import 'foods_gate.dart';
import 'saving.dart';

/// Asks what one piece or spoon of a food weighs. Only the user's own weights
/// stand in the fields; one of our list shows behind an empty field.
class UnitWeightsPage extends StatelessWidget {
  const UnitWeightsPage({
    super.key,
    required this.foods,
    required this.openFoods,
    required this.food,
    required this.name,
  });

  final OwnFoods foods;
  final OpenFoods openFoods;
  final Food food;
  final String name;

  @override
  Widget build(BuildContext context) => FoodsGate(
    openFoods: openFoods,
    title: name,
    onBack: () => closePage(context),
    builder: (context, basic) =>
        _WeightFields(foods: foods, basic: basic, food: food, name: name),
  );
}

class _WeightFields extends StatefulWidget {
  const _WeightFields({
    required this.foods,
    required this.basic,
    required this.food,
    required this.name,
  });

  final OwnFoods foods;
  final FoodCatalogue basic;
  final Food food;
  final String name;

  @override
  State<_WeightFields> createState() => _WeightFieldsState();
}

class _WeightFieldsState extends State<_WeightFields> with Saving {
  /// Those that nearly every food can have. The others show if the food has
  /// them, or if somebody asks.
  static const _usual = {
    KitchenUnit.teaspoon,
    KitchenUnit.tablespoon,
    KitchenUnit.piece,
    KitchenUnit.pack,
  };

  UnitWeights get _weights => widget.foods.weights;

  late final _own = {..._weights.ownOf(widget.food.code)};

  /// What counts for an empty field.
  late final _others = {
    for (final MapEntry(key: unit, value: it)
        in _weights.of(widget.basic, widget.food.code).entries)
      if (!_own.containsKey(unit)) unit: it,
  };
  final _typed = <KitchenUnit, TypedNumber>{};
  final _focus = {for (final unit in KitchenUnit.counted) unit: FocusNode()};
  var _showsAll = false;

  @override
  void dispose() {
    for (final it in _focus.values) {
      it.dispose();
    }
    super.dispose();
  }

  bool _isShown(KitchenUnit unit) =>
      _showsAll ||
      _usual.contains(unit) ||
      _own.containsKey(unit) ||
      _others.containsKey(unit);

  bool _isWrong(TypedNumber typed) =>
      typed is! NothingTyped && gramsOf(typed) == null;

  Future<void> _save() async {
    for (final unit in KitchenUnit.counted) {
      if (_typed[unit] case final typed? when _isWrong(typed)) {
        return focusField(_focus[unit]!);
      }
    }
    final changed = {
      for (final MapEntry(key: unit, value: typed) in _typed.entries)
        if (gramsOf(typed) != _own[unit]) unit: gramsOf(typed),
    };
    final isSaved = await save(() async {
      if (changed.isNotEmpty) await _weights.set(widget.food, changed);
    });
    if (isSaved && mounted) closePage(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    final shown = KitchenUnit.counted.where(_isShown).toList();
    final hidden = KitchenUnit.counted.where((it) => !_isShown(it));
    final wrong = _typed.values.where(_isWrong);
    return stayWhileSaving(
      AppPage(
        title: widget.name,
        subtitle: texts.unitWeights,
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            wrong.isEmpty
                ? texts.save
                : wrong.first is NumberTyped
                ? texts.gramsTooLittle
                : texts.checkNumbers,
            onTap: () {
              if (!isHasty) unawaited(_save());
            },
          ),
        ],
        children: [
          AppText(texts.unitWeightsText, AppTextStyle.lead, color: muted),
          if (context.hasLargeText)
            for (final unit in shown) _field(texts, unit)
          else
            for (var i = 0; i < shown.length; i += 2)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final j in [i, i + 1])
                    Expanded(
                      child: j < shown.length
                          ? _field(texts, shown[j])
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          AppText(texts.unitWeightsEmpty, AppTextStyle.body, color: muted),
          AppText(texts.spoonsAreLevel, AppTextStyle.body, color: muted),
          if (hidden.isNotEmpty)
            AppRow(
              texts.moreUnits,
              text: [
                for (final it in hidden) texts.counted(KitchenCount.one, it),
              ].join(', '),
              icon: AppIcons.plus,
              hasArrow: false,
              isLast: true,
              onTap: () => setState(() => _showsAll = true),
            ),
        ],
      ),
    );
  }

  Widget _field(AppTexts texts, KitchenUnit unit) => NumberField(
    texts.weightOfUnit(texts.counted(KitchenCount.one, unit)),
    key: ValueKey(unit),
    initialValue: _own[unit],
    unit: 'g',
    most: mostUnitGrams,
    hint: switch (_others[unit]) {
      final it? => texts.fieldNumber(it.grams),
      null => texts.unknown,
    },
    focus: _focus[unit],
    onChanged: (typed) => setState(() => _typed[unit] = typed),
  );
}

/// The rows of a page about a food that say what a piece or a spoon of it
/// weighs and who says so. They lead to changing it.
class FoodWeights extends StatelessWidget {
  const FoodWeights(this.foods, this.basic, this.food, this.name, {super.key});

  final OwnFoods foods;
  final FoodCatalogue basic;
  final Food food;
  final String name;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: foods.weights,
    builder: (context, _) {
      final texts = AppTexts.of(context);
      final weights = foods.weights.of(basic, food.code);
      void change() => openPage(
        context,
        UnitWeightsPage(
          foods: foods,
          openFoods: (_) => basic,
          food: food,
          name: name,
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (weights.keys.every((unit) => unit == KitchenUnit.some))
            AppRow(texts.unitWeights, text: texts.noWeightsYet, onTap: change),
          for (final MapEntry(key: unit, value: it) in weights.entries)
            AppRow(
              unit == KitchenUnit.some
                  ? texts.chooseSome
                  : texts.counted(KitchenCount.one, unit),
              text:
                  '${texts.enteredGrams(it.grams)}\n'
                  '${texts.aboutWeight(unit, it.origin)}',
              changeLabel: unit == KitchenUnit.some ? null : texts.change,
              onTap: unit == KitchenUnit.some ? null : change,
            ),
          // Only where one of them is shown: none of ours comes from there.
          if (weights.values.any((it) => it.origin == WeightOrigin.source))
            AppRow(texts.weightsCitation, text: kitchenWeightsCredit),
        ],
      );
    },
  );
}
