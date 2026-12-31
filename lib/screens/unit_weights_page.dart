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
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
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
import 'own_food_questions.dart';
import 'saving.dart';

/// Asks what one piece or spoon of a food weighs. Only the user's own weights
/// stand in the fields; one of our list shows behind an empty field. Without
/// having read them, the page asks for nothing.
class UnitWeightsPage extends StatefulWidget {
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
  State<UnitWeightsPage> createState() => _UnitWeightsPageState();
}

class _UnitWeightsPageState extends State<UnitWeightsPage> {
  /// Stays so if they can't be read once more later: what is typed by then is
  /// not taken away.
  var _isRead = false;

  UnitWeights get _weights => widget.foods.weights;

  @override
  void initState() {
    super.initState();
    if (_weights.problem != null) unawaited(_weights.load());
  }

  @override
  Widget build(BuildContext context) => FoodsGate(
    openFoods: widget.openFoods,
    title: widget.name,
    onBack: () => closePage(context),
    builder: (context, basic) => ListenableBuilder(
      listenable: _weights,
      builder: (context, _) => (_isRead |= _weights.problem == null)
          ? _WeightFields(
              foods: widget.foods,
              basic: basic,
              food: widget.food,
              name: widget.name,
            )
          : AppPage(
              title: widget.name,
              subtitle: AppTexts.of(context).unitWeights,
              onBack: () => closePage(context),
              children: [_OwnWeightsGone(_weights)],
            ),
    ),
  );
}

/// The user's own weights can't be read, and a page about them has nothing to
/// show or to change.
class _OwnWeightsGone extends StatelessWidget {
  const _OwnWeightsGone(this.weights);

  final UnitWeights weights;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        Semantics(
          liveRegion: true,
          child: AppNote(
            texts.ownWeightsGone,
            icon: AppIcons.warning,
            isWarning: true,
          ),
        ),
        AppButton(
          texts.tryAgain,
          kind: ButtonKind.secondary,
          onTap: () => unawaited(weights.load()),
        ),
      ],
    );
  }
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
  late final _others = _weights.of(widget.basic, widget.food.code, ours: true);

  /// For a spoon or a cup of the size that it has in [_units].
  final _typed = <KitchenUnit, TypedNumber>{};
  Units? _unitsOrNull;
  Units get _units => _unitsOrNull!;

  /// How often the button below a field has emptied it.
  final _emptied = <KitchenUnit, int>{};
  final _focus = {for (final unit in KitchenUnit.values) unit: FocusNode()};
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

  double? _shownOwn(KitchenUnit unit) => switch (_own[unit]) {
    final grams? => _units.gramsOfOne(unit, grams),
    null => null,
  };

  Map<KitchenUnit, double?> get _changed => {
    for (final MapEntry(key: unit, value: typed) in _typed.entries)
      if (gramsOf(typed) != _shownOwn(unit))
        unit: switch (gramsOf(typed)) {
          final grams? => _units.metricGramsOfOne(unit, grams),
          null => null,
        },
  };

  /// In other units a spoon is another one: what was typed becomes its weight,
  /// and what can't be read is asked for again.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final units = AppTexts.of(context).units;
    if (_unitsOrNull case final before? when before != units) {
      _typed.removeWhere((_, typed) => _isWrong(typed));
      _typed.updateAll(
        (unit, typed) => typed.converted(
          (grams) =>
              units.gramsOfOne(unit, before.metricGramsOfOne(unit, grams)),
        ),
      );
    }
    _unitsOrNull = units;
  }

  bool get _isTouched => _changed.isNotEmpty || _typed.values.any(_isWrong);

  void _back() {
    if (isSaving || !_isTouched) return goBack();
    openPage(context, LeaveFormPage(onLeave: () => closePage(context)));
  }

  Future<void> _save() async {
    for (final unit in KitchenUnit.values) {
      if (_typed[unit] case final typed? when _isWrong(typed)) {
        return focusField(_focus[unit]!);
      }
    }
    final changed = _changed;
    final isSaved = await save(() async {
      if (changed.isNotEmpty) await _weights.set(widget.food, changed);
    });
    if (isSaved && mounted) closePage(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    final shown = KitchenUnit.values.where(_isShown).toList();
    final hidden = KitchenUnit.values.where((it) => !_isShown(it));
    final wrong = _typed.values.where(_isWrong);
    return PopScope(
      canPop: !isSaving && !_isTouched,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: AppPage(
        title: widget.name,
        subtitle: texts.unitWeights,
        onBack: _back,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            wrong.isEmpty
                ? texts.save
                : wrong.first is NumberTyped
                ? texts.tooLittleWeight
                : texts.checkNumbers,
            onTap: () {
              if (!isHasty) unawaited(_save());
            },
          ),
        ],
        children: [
          AppText(texts.aboutUnitWeights, AppTextStyle.lead, color: muted),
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
          AppText(texts.aboutSpoons, AppTextStyle.body, color: muted),
          for (final unit in shown)
            if (_others[unit]?.size ?? const [] case final size
                when size.isNotEmpty)
              AppText(
                '${texts.counted(KitchenCount.one, unit)}: '
                '${texts.sizeOf(unit, size)}',
                AppTextStyle.body,
                color: muted,
              ),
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

  Widget _field(AppTexts texts, KitchenUnit unit) {
    final ours = _others[unit]?.grams;
    final own = _own[unit];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _input(texts, unit),
        if (own != null &&
            ours != null &&
            own != ours &&
            _typed[unit] is! NothingTyped)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AppButton(
              texts.backToWeight(texts.weightOfOne(unit, ours)),
              kind: ButtonKind.link,
              onTap: () {
                if (isHasty || isSaving) return;
                setState(() {
                  _emptied[unit] = (_emptied[unit] ?? 0) + 1;
                  _typed[unit] = const NothingTyped();
                });
              },
            ),
          ),
      ],
    );
  }

  Widget _input(AppTexts texts, KitchenUnit unit) => NumberField(
    texts.weightFieldOf(unit),
    key: ValueKey((unit, _emptied[unit], _units)),
    initialValue: switch (_typed[unit]) {
      final typed? => gramsOf(typed),
      null => _shownOwn(unit),
    },
    isWeight: true,
    most: _units.mostGramsOfOne(unit),
    hint: switch (_others[unit]) {
      final it? => texts.fieldWeight(_units.gramsOfOne(unit, it.grams)),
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
      // Nothing is changed, or said to be missing, that can't be seen.
      final isUnread = foods.weights.problem != null;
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
          if (isUnread)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSizes.gap),
              child: _OwnWeightsGone(foods.weights),
            )
          else if (weights.isEmpty)
            AppRow(texts.unitWeights, text: texts.noWeightsYet, onTap: change),
          for (final MapEntry(key: unit, value: it) in weights.entries)
            AppRow(
              texts.counted(KitchenCount.one, unit),
              text:
                  '${texts.weightOfOne(unit, it.grams)}\n'
                  '${texts.aboutWeight(unit, it)}',
              changeLabel: isUnread ? null : texts.change,
              onTap: isUnread ? null : change,
            ),
          // Only where one of them is shown: none of ours comes from there.
          if (weights.values.any((it) => it.origin == WeightOrigin.source))
            AppRow(texts.weightsCitation, text: kitchenWeightsCredit),
        ],
      );
    },
  );
}
