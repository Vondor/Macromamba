// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/grams.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import 'app_icon.dart';
import 'app_rows.dart';
import 'app_stepper.dart';

/// The amount of a food in grams, typed or with the buttons. It explains itself
/// if the number can't be read.
class GramsInput extends StatefulWidget {
  const GramsInput(
    this.label, {
    super.key,
    this.initialGrams,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.hasFocusAtFirst = false,
  });

  final String label;

  /// Null leaves the field empty; it never begins with a 0.
  final double? initialGrams;
  final FocusNode focus;
  final ValueChanged<TypedNumber> onChanged;
  final VoidCallback onDone;
  final bool hasFocusAtFirst;

  @override
  State<GramsInput> createState() => _GramsInputState();
}

class _GramsInputState extends State<GramsInput> {
  TextEditingController? _controller;

  TypedNumber get _typed => TypedNumber.read(_controller!.text, unit: 'g');

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final grams = widget.initialGrams;
    _controller ??= TextEditingController(
      text: grams == null ? '' : AppTexts.of(context).fieldNumber(grams),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _changed() {
    setState(() {});
    widget.onChanged(_typed);
  }

  void _step(double Function(double grams) next) {
    final grams = switch (_typed) {
      NumberTyped(:final value) => value,
      NothingTyped() => 0.0,
      // What was typed is not thrown away; the page says what is wrong with it.
      _ => null,
    };
    // Below nothing there is nothing.
    if (grams == null || (grams == 0 && next == lessGrams)) return;
    final text = AppTexts.of(context).fieldNumber(next(grams));
    _controller!.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final problem = texts.numberProblem(_typed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        AppStepper(
          widget.label,
          value: _controller!.text,
          unit: 'g',
          field: StepperField(
            name: '${widget.label}, g',
            controller: _controller!,
            focus: widget.focus,
            hasDecimals: true,
            hasFocusAtFirst: widget.hasFocusAtFirst,
            onChanged: (_) => _changed(),
            onDone: widget.onDone,
          ),
          onLess: () => _step(lessGrams),
          onMore: () => _step(moreGrams),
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
