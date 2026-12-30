// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../domain/kitchen_unit.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/grams_input.dart';

/// What a page that asks for an amount knows of it: the unit that is chosen and
/// what was typed. [AmountInput] shows it and changes it.
final class AmountEntry {
  /// Begins with [unit], null for grams, or with what is stored: [grams], and
  /// how they were [entered].
  AmountEntry({KitchenUnit? unit, this.grams, this.entered})
    : _unit = entered?.unit ?? unit {
    use(const {});
  }

  /// Null for a new amount.
  final double? grams;
  final Entered? entered;

  KitchenUnit? _unit;

  /// What was typed instead of the number that stood there: how many, or the
  /// grams of "some" or of all.
  TypedNumber? _typed;

  /// What was typed for the weight of one.
  TypedNumber? _typedWeight;
  var _isWeightOpen = false;

  /// Those of the food now, together with what the amount was stored with.
  Map<KitchenUnit, UnitWeight> _weights = const {};

  /// Null for grams, also if the food no longer has the chosen unit.
  KitchenUnit? get unit => _weights.containsKey(_unit) ? _unit : null;

  bool get isTouched => _typed != null || _typedWeight != null;

  /// To be called before anything else, whenever they may have changed.
  void use(Map<KitchenUnit, UnitWeight> weights) {
    final stored = _stored;
    final same = weights[stored?.$1];
    _weights = {
      for (final unit in KitchenUnit.values)
        if (stored != null && unit == stored.$1)
          unit: same?.grams == stored.$2
              ? same!
              : (grams: stored.$2, origin: WeightOrigin.asPutIn)
        else
          unit: ?weights[unit],
    };
  }

  /// The stored unit, and what one of it weighed then.
  (KitchenUnit, double)? get _stored => switch ((entered, grams)) {
    (Entered(:final unit, :final count?), final grams?) => (
      unit,
      gramsOfOne(count, grams),
    ),
    (Entered(:final unit), final grams?) => (unit, grams),
    _ => null,
  };

  void _choose(KitchenUnit? unit) {
    _unit = unit;
    _typed = _typedWeight = null;
    _isWeightOpen = false;
  }

  bool get _isAsStored => entered?.unit == unit;

  KitchenCount get _firstCount =>
      _isAsStored ? entered?.count ?? KitchenCount.one : KitchenCount.one;

  KitchenCount? get _count => switch (_typed) {
    null => _firstCount,
    NumberTyped(:final value) => KitchenCount.of(value),
    _ => null,
  };

  double? get _weight => switch (_typedWeight) {
    null => _weights[unit]?.grams,
    final typed => gramsOf(typed),
  };

  /// The grams of the whole amount, or null as long as they can't go into a
  /// meal.
  double? get wholeGrams {
    final typed = _typed;
    final weight = _weight;
    return switch (unit) {
      null => typed == null ? grams : gramsOf(typed),
      KitchenUnit.some => typed == null ? weight : gramsOf(typed),
      _ when weight == null => null,
      // Untouched it is what is stored, to the last thousandth.
      _ when _isAsStored && !isTouched => grams,
      _ => switch (_count) {
        final count? => switch (gramsOfCount(count, weight)) {
          final all when all > 0 => all,
          _ => null,
        },
        null => null,
      },
    };
  }

  /// How it was entered. Only if there are [wholeGrams].
  Entered? get enteredNow => switch (unit) {
    null => null,
    KitchenUnit.some => const Entered.some(),
    final unit => Entered(unit, _count!),
  };

  /// Whether it is another amount than the stored one, or the same entered
  /// otherwise.
  bool get isChanged =>
      wholeGrams != null && (wholeGrams != grams || enteredNow != entered);

  /// A weight of one that the user has typed in, to be used from now on. That
  /// of "some" is only for this pot.
  Map<KitchenUnit, double> get newWeight => switch ((unit, _weight)) {
    (final unit?, final weight?)
        when _typedWeight != null && weight != _weights[unit]!.grams =>
      {unit: weight},
    _ => const {},
  };

  /// Where the button leads as long as something is missing.
  FocusNode missingField({
    required FocusNode focus,
    required FocusNode weightFocus,
  }) => switch (_typedWeight) {
    final typed? when gramsOf(typed) == null => weightFocus,
    _ => focus,
  };

  /// What the button says: [ready], or what is missing.
  String button(AppTexts texts, String ready) {
    if (_typedWeight case final typed? when gramsOf(typed) == null) {
      return gramsButton(texts, typed, ready);
    }
    final typed = _typed;
    if (unit == null || unit == KitchenUnit.some) {
      return typed == null && wholeGrams != null
          ? ready
          : gramsButton(texts, typed ?? const NothingTyped(), ready);
    }
    return switch (typed) {
      _ when wholeGrams != null => ready,
      NothingTyped() => texts.howManyMissing,
      null || NumberTyped() => texts.tooLittle,
      _ => texts.checkNumbers,
    };
  }
}

/// Asks for an amount: in one of the units that the food has, or in grams. A
/// food without any has only the field for the grams.
class AmountInput extends StatelessWidget {
  const AmountInput(
    this.entry, {
    super.key,
    required this.foodName,
    required this.gramsLabel,
    required this.focus,
    required this.weightFocus,
    required this.isHasty,
    required this.onChanged,
    required this.onDone,
  });

  final AmountEntry entry;
  final String foodName;

  /// Above the field for the grams.
  final String gramsLabel;

  /// Of the one large number.
  final FocusNode focus;

  /// Of the weight of one, if that is changed.
  final FocusNode weightFocus;

  /// Whether a tap now was most likely meant for the page before.
  final ValueGetter<bool> isHasty;

  /// Rebuilds the page.
  final VoidCallback onChanged;
  final VoidCallback onDone;

  void _choose(KitchenUnit? unit) {
    if (isHasty() || unit == entry.unit) return;
    entry._choose(unit);
    focus.unfocus();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final units = entry._weights.keys;
    final unit = entry.unit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        if (units.isNotEmpty)
          Wrap(
            spacing: AppSizes.smallGap,
            runSpacing: AppSizes.smallGap,
            children: [
              if (units.contains(KitchenUnit.some))
                _chip(KitchenUnit.some, texts.chooseSome),
              for (final unit in units)
                if (unit != KitchenUnit.some)
                  _chip(unit, texts.counted(KitchenCount.one, unit)),
              _chip(null, texts.chooseGrams),
            ],
          ),
        switch (unit) {
          null => GramsInput(
            gramsLabel,
            key: const ValueKey('grams'),
            initialGrams: entry.grams,
            focus: focus,
            // Whoever has chosen grams for a new amount wants to type them.
            hasFocusAtFirst: entry.grams == null,
            isIgnoring: isHasty,
            onChanged: _typed,
            onDone: onDone,
          ),
          KitchenUnit.some => GramsInput(
            texts.someIs,
            key: const ValueKey('some'),
            initialGrams: entry._weights[unit]!.grams,
            focus: focus,
            isIgnoring: isHasty,
            onChanged: _typed,
            onDone: onDone,
          ),
          _ => CountInput(
            texts.headOf(unit),
            key: ValueKey(unit),
            initialCount: entry._firstCount,
            focus: focus,
            isIgnoring: isHasty,
            onChanged: _typed,
            onDone: onDone,
          ),
        },
        if (unit == KitchenUnit.some)
          AppText(
            texts.justChange,
            AppTextStyle.note,
            color: context.colors.muted,
            align: TextAlign.center,
          )
        else if (unit != null)
          ..._weightOfOne(context, texts, unit),
      ],
    );
  }

  void _typed(TypedNumber typed) {
    entry._typed = typed;
    onChanged();
  }

  Widget _chip(KitchenUnit? unit, String text) =>
      AppChip(text, isSelected: entry.unit == unit, onTap: () => _choose(unit));

  List<Widget> _weightOfOne(
    BuildContext context,
    AppTexts texts,
    KitchenUnit unit,
  ) {
    final weight = entry._weights[unit]!;
    final one = texts.counted(KitchenCount.one, unit);
    if (!entry._isWeightOpen) {
      return [
        AppRow(
          texts.oneWeighs(one, texts.enteredGrams(weight.grams)),
          text: texts.aboutWeight(unit, weight.origin),
          changeLabel: texts.change,
          isLast: true,
          onTap: () {
            if (isHasty()) return;
            entry._isWeightOpen = true;
            onChanged();
            // Also if the number of them has the keyboard at the moment.
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => focusField(weightFocus),
            );
          },
        ),
      ];
    }
    return [
      GramsInput(
        texts.oneWeighsField(one),
        key: ValueKey((unit, 'weight')),
        initialGrams: weight.grams,
        focus: weightFocus,
        isIgnoring: isHasty,
        most: mostUnitGrams,
        onChanged: (typed) {
          entry._typedWeight = typed;
          onChanged();
        },
        onDone: onDone,
      ),
      AppNote(texts.weightCounts(foodName)),
    ];
  }
}

/// The weights of our list stand there although the user may have others.
class OwnWeightsUnread extends StatelessWidget {
  const OwnWeightsUnread({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: AppNote(
      AppTexts.of(context).ownWeightsUnread,
      icon: AppIcons.warning,
      isWarning: true,
    ),
  );
}

extension WeightTexts on AppTexts {
  /// Where a weight comes from, and how a spoon or cup is meant.
  String aboutWeight(KitchenUnit unit, WeightOrigin origin) => [
    ?switch (unit) {
      KitchenUnit.teaspoon => levelSpoon('5'),
      KitchenUnit.tablespoon => levelSpoon('15'),
      KitchenUnit.cup => cupHolds('250'),
      _ => null,
    },
    switch (origin) {
      WeightOrigin.source => weightFromSource,
      WeightOrigin.estimate => weightEstimate,
      WeightOrigin.own => weightYours,
      WeightOrigin.asPutIn => weightAsPutIn,
    },
  ].join('\n');
}
