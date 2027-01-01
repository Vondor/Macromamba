// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/grams.dart';
import '../domain/kitchen_unit.dart';
import '../domain/typed_number.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_rows.dart';
import 'app_stepper.dart';
import 'typed_text.dart';

export 'typed_text.dart';

/// The weight of some food, typed or with the buttons. The field is in the
/// chosen units, but the page gets and gives grams. It explains itself if the
/// number can't be read.
class GramsInput extends StatelessWidget {
  const GramsInput(
    this.label, {
    super.key,
    this.initialGrams,
    this.typed,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.hasFocusAtFirst = false,
    this.isIgnoring,
    this.most = double.infinity,
    this.unit,
    this.hasAdds = false,
  });

  final String label;

  /// Null leaves the field empty; it never begins with a 0.
  final double? initialGrams;

  /// Stands there instead if it has a text, and follows what is typed.
  final TypedText? typed;
  final FocusNode focus;
  final ValueChanged<TypedNumber> onChanged;
  final VoidCallback onDone;
  final bool hasFocusAtFirst;

  /// Whether the two buttons do nothing now.
  final ValueGetter<bool>? isIgnoring;

  /// A larger number is too long.
  final double most;

  /// Another one than the chosen units have for a weight.
  final WeightUnit? unit;

  /// Whether there are buttons below for a good deal more at once.
  final bool hasAdds;

  static List<double> _adds(WeightUnit unit) => switch (unit) {
    WeightUnit.gram => const [10, 100, 500],
    WeightUnit.ounce => const [1, 4, 16],
    WeightUnit.pound => const [0.25, 0.5, 1],
  };

  @override
  Widget build(BuildContext context) {
    final unit = this.unit ?? AppTexts.of(context).units.weight;
    return _NumberInput(
      label,
      weight: unit,
      most: most,
      typed: typed,
      initial: initialGrams,
      less: (grams) => grams == 0 ? null : unit.less(grams),
      more: unit.more,
      focus: focus,
      onChanged: onChanged,
      onDone: onDone,
      hasFocusAtFirst: hasFocusAtFirst,
      isIgnoring: isIgnoring,
      adds: [
        if (hasAdds)
          for (final it in _adds(unit))
            (
              text: (texts) => '+\u00a0${texts.shortNumber(it)}',
              label: (texts) => texts.gramsMore(texts.weightIn(unit, it)),
              next: (grams) => unit.plus(grams, it),
            ),
      ],
    );
  }
}

/// How many pieces or spoons, also half of one.
class CountInput extends StatelessWidget {
  const CountInput(
    this.label, {
    super.key,
    required this.initialCount,
    this.typed,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.isIgnoring,
  });

  final String label;
  final KitchenCount initialCount;

  /// As in [GramsInput].
  final TypedText? typed;
  final FocusNode focus;
  final ValueChanged<TypedNumber> onChanged;
  final VoidCallback onDone;
  final ValueGetter<bool>? isIgnoring;

  static double? _step(
    double value,
    KitchenCount Function(KitchenCount count) next,
  ) => switch (KitchenCount.of(value)) {
    final count? => next(count).number.toDouble(),
    null => null,
  };

  @override
  Widget build(BuildContext context) => _NumberInput(
    label,
    typed: typed,
    initial: initialCount.number.toDouble(),
    format: (texts, value) => texts.fieldCount(KitchenCount.of(value)!),
    read: (text, written) => KitchenCount.read(text, written: written),
    less: (value) => _step(value, (count) => count.less),
    more: (value) => value == 0 ? 1 : _step(value, (count) => count.more),
    focus: focus,
    onChanged: onChanged,
    onDone: onDone,
    isIgnoring: isIgnoring,
  );
}

/// About how many calories something had. It never begins with a number that
/// nobody gave.
class CaloriesInput extends StatelessWidget {
  const CaloriesInput(
    this.label, {
    super.key,
    this.initialCalories,
    this.typed,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.isIgnoring,
  });

  final String label;
  final double? initialCalories;

  /// As in [GramsInput].
  final TypedText? typed;
  final FocusNode focus;
  final ValueChanged<TypedNumber> onChanged;
  final VoidCallback onDone;
  final ValueGetter<bool>? isIgnoring;

  /// More than anybody eats at once.
  static const most = 99999;

  /// As exact as a guess is.
  static const _step = 50;

  @override
  Widget build(BuildContext context) => _NumberInput(
    label,
    unit: 'kcal',
    typed: typed,
    initial: initialCalories,
    read: (text, written) =>
        TypedNumber.read(text, unit: 'kcal', written: written).upTo(most),
    less: (value) =>
        value == 0 ? null : (value / _step).ceil() * _step.toDouble() - _step,
    more: (value) => math.min(
      (value / _step).floor() * _step.toDouble() + _step,
      most.toDouble(),
    ),
    focus: focus,
    onChanged: onChanged,
    onDone: onDone,
    isIgnoring: isIgnoring,
  );
}

class _NumberInput extends StatefulWidget {
  const _NumberInput(
    this.label, {
    this.unit,
    this.weight,
    this.most = double.infinity,
    this.typed,
    required this.initial,
    this.format = _plainly,
    this.read = _read,
    required this.less,
    required this.more,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.hasFocusAtFirst = false,
    this.isIgnoring,
    this.adds = const [],
  });

  final String label;
  final String? unit;

  /// If it is a weight, in which unit it stands there. All values here are in
  /// grams then, and [unit], [format] and [read] are not asked.
  final WeightUnit? weight;

  /// Of a [weight].
  final double most;
  final TypedText? typed;
  final double? initial;
  final String Function(AppTexts texts, double value) format;
  final TypedNumber Function(String text, String? written) read;

  static TypedNumber _read(String text, String? written) =>
      TypedNumber.read(text, written: written);

  static String _plainly(AppTexts texts, double value) =>
      texts.fieldNumber(value);

  /// The number one step from another one, 0 for an empty field. Null if there
  /// is none.
  final double? Function(double value) less;
  final double? Function(double value) more;
  final FocusNode focus;
  final ValueChanged<TypedNumber> onChanged;
  final VoidCallback onDone;
  final bool hasFocusAtFirst;
  final ValueGetter<bool>? isIgnoring;

  /// More buttons, below the field: what each says and does.
  final List<
    ({
      String Function(AppTexts texts) text,
      String Function(AppTexts texts) label,
      double? Function(double value) next,
    })
  >
  adds;

  @override
  State<_NumberInput> createState() => _NumberInputState();
}

class _NumberInputState extends State<_NumberInput> {
  TextEditingController? _controller;
  late final _text = widget.typed ?? TypedText();

  /// In which the field is now.
  WeightUnit? _weight;

  TypedNumber get _typed => switch (_weight) {
    final weight? => _text.readWeight(
      _controller!.text,
      weight,
      sign: AppTexts.of(context).weightSign(weight),
      most: widget.most,
    ),
    null => _text.read(_controller!.text, widget.read),
  };

  String _format(double value) => switch (_weight) {
    final weight? => AppTexts.of(context).fieldNumber(weight.inField(value)),
    null => widget.format(AppTexts.of(context), value),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _show();
  }

  @override
  void didUpdateWidget(_NumberInput old) {
    super.didUpdateWidget(old);
    _show();
  }

  /// At first, and again if the unit is another one.
  void _show() {
    final weight = widget.weight;
    if (_controller != null && weight == _weight) return;
    _weight = weight;
    final text = weight == null
        ? _text.show(widget.initial, _format)
        : _text.showWeight(AppTexts.of(context), weight, widget.initial);
    (_controller ??= TextEditingController()).text = text;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _changed() {
    final typed = _typed;
    _text.type(_controller!.text, typed);
    setState(() {});
    widget.onChanged(typed);
  }

  void _step(double? Function(double value) step) {
    if (widget.isIgnoring?.call() ?? false) return;
    final value = switch (_typed) {
      NumberTyped(:final value) => value,
      NothingTyped() => 0.0,
      // What was typed is not thrown away; the page says what is wrong with it.
      _ => null,
    };
    final next = value == null ? null : step(value);
    if (next == null) return;
    final text = _format(next);
    _text.writeValue(text, next);
    _controller!.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final unit = switch (_weight) {
      final weight? => texts.weightSign(weight),
      null => widget.unit,
    };
    // "In ounces" says it already.
    final isNamed =
        unit == null ||
        _weight != WeightUnit.gram &&
            _weight != null &&
            widget.label == texts.inWeight(_weight!);
    final problem = texts.numberProblem(_typed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        AppStepper(
          widget.label,
          value: _controller!.text,
          unit: unit,
          field: StepperField(
            name: isNamed ? widget.label : '${widget.label}, $unit',
            controller: _controller!,
            focus: widget.focus,
            hasDecimals: true,
            hasFocusAtFirst: widget.hasFocusAtFirst,
            onChanged: (_) => _changed(),
            onDone: widget.onDone,
          ),
          onLess: () => _step(widget.less),
          onMore: () => _step(widget.more),
        ),
        if (widget.adds.isNotEmpty)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: AppSizes.smallGap,
            runSpacing: AppSizes.smallGap,
            children: [
              for (final it in widget.adds)
                AppChip(
                  it.text(texts),
                  label: it.label(texts),
                  isSelected: null,
                  onTap: () => _step(it.next),
                ),
            ],
          ),
        if (problem != null)
          Semantics(
            liveRegion: true,
            child: AppNote(problem, icon: AppIcons.warning, isWarning: true),
          ),
      ],
    );
  }
}

/// The grams of [typed], or null as long as they can't go into a meal.
double? gramsOf(TypedNumber typed) => switch (typed) {
  NumberTyped(:final value) when value >= leastGrams => value,
  _ => null,
};

/// What a button that needs the grams says: [ready], or what is missing.
String gramsButton(AppTexts texts, TypedNumber typed, String ready) =>
    switch (typed) {
      NothingTyped() => texts.missingWeight,
      _ when gramsOf(typed) != null => ready,
      NumberTyped() => texts.tooLittleWeight,
      _ => texts.unclearWeight,
    };
