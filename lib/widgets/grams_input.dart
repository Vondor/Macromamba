// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/grams.dart';
import '../domain/kitchen_unit.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_rows.dart';
import 'app_stepper.dart';

/// What stands in a field, for a page that takes the field away and brings it
/// back as it was, also if that is no number.
final class TypedText {
  /// Null as long as nobody has typed.
  String? text;

  /// What the app itself has last put there.
  String? written;

  /// Puts [text] there for the user.
  void write(String text) => this.text = written = text;
}

/// The amount of a food in grams, typed or with the buttons. It explains itself
/// if the number can't be read.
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
    this.adds = const [],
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

  /// So many grams more, each with a button below.
  final List<double> adds;

  @override
  Widget build(BuildContext context) => _NumberInput(
    label,
    unit: 'g',
    typed: typed,
    initial: (texts) => switch (initialGrams) {
      null => '',
      final grams => texts.fieldNumber(grams),
    },
    read: (text, written) =>
        TypedNumber.read(text, unit: 'g', written: written).upTo(most),
    less: (texts, grams) =>
        grams == 0 ? null : texts.fieldNumber(lessGrams(grams)),
    more: (texts, grams) => texts.fieldNumber(moreGrams(grams)),
    focus: focus,
    onChanged: onChanged,
    onDone: onDone,
    hasFocusAtFirst: hasFocusAtFirst,
    isIgnoring: isIgnoring,
    adds: [
      for (final it in adds)
        (
          text: (texts) => '+\u00a0${texts.number(it)}',
          label: (texts) => texts.gramsMore(texts.enteredGrams(it)),
          next: (texts, grams) => texts.fieldNumber(sumOfGrams([grams, it])),
        ),
    ],
  );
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

  static String? _step(
    AppTexts texts,
    double value,
    KitchenCount Function(KitchenCount count) next,
  ) => switch (KitchenCount.of(value)) {
    final count? => texts.fieldCount(next(count)),
    null => null,
  };

  @override
  Widget build(BuildContext context) => _NumberInput(
    label,
    typed: typed,
    initial: (texts) => texts.fieldCount(initialCount),
    read: (text, written) => KitchenCount.read(text, written: written),
    less: (texts, value) => _step(texts, value, (count) => count.less),
    more: (texts, value) => value == 0
        ? texts.fieldCount(KitchenCount.one)
        : _step(texts, value, (count) => count.more),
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
    initial: (texts) => switch (initialCalories) {
      null => '',
      final calories => texts.fieldNumber(calories),
    },
    read: (text, written) =>
        TypedNumber.read(text, unit: 'kcal', written: written).upTo(most),
    less: (texts, value) => value == 0
        ? null
        : texts.fieldNumber((value / _step).ceil() * _step.toDouble() - _step),
    more: (texts, value) => texts.fieldNumber(
      math.min(
        (value / _step).floor() * _step.toDouble() + _step,
        most.toDouble(),
      ),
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
    this.typed,
    required this.initial,
    required this.read,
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
  final TypedText? typed;
  final String Function(AppTexts texts) initial;
  final TypedNumber Function(String text, String? written) read;

  /// The text one step from a number, 0 for an empty field. Null if there is
  /// none.
  final String? Function(AppTexts texts, double value) less;
  final String? Function(AppTexts texts, double value) more;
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
      String? Function(AppTexts texts, double value) next,
    })
  >
  adds;

  @override
  State<_NumberInput> createState() => _NumberInputState();
}

class _NumberInputState extends State<_NumberInput> {
  TextEditingController? _controller;
  late final _text = widget.typed ?? TypedText();

  TypedNumber get _typed => widget.read(_controller!.text, _text.written);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller ??= TextEditingController(
      text:
          _text.text ?? (_text.written = widget.initial(AppTexts.of(context))),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    _text.text = _controller!.text;
    widget.onChanged(_typed);
  }

  void _step(String? Function(AppTexts texts, double value) next) {
    if (widget.isIgnoring?.call() ?? false) return;
    final value = switch (_typed) {
      NumberTyped(:final value) => value,
      NothingTyped() => 0.0,
      // What was typed is not thrown away; the page says what is wrong with it.
      _ => null,
    };
    final text = value == null ? null : next(AppTexts.of(context), value);
    if (text == null) return;
    _text.written = text;
    _controller!.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final unit = widget.unit;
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
            name: unit == null ? widget.label : '${widget.label}, $unit',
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
      NothingTyped() => texts.gramsMissing,
      _ when gramsOf(typed) != null => ready,
      NumberTyped() => texts.gramsTooLittle,
      _ => texts.gramsUnclear,
    };
