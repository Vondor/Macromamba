// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/open_meal.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';

/// A whole number from [least] to [most], with the buttons or typed. What can't
/// be one is explained and changes nothing.
class CountStepper extends StatefulWidget {
  const CountStepper(
    this.label, {
    super.key,
    this.name,
    required this.value,
    this.least = leastPortions,
    this.most = mostPortions,
    required this.onChanged,
  });

  final String label;

  /// The spoken name, if [label] is a whole question.
  final String? name;
  final int value;
  final int least;
  final int most;
  final ValueChanged<int> onChanged;

  @override
  State<CountStepper> createState() => CountStepperState();
}

class CountStepperState extends State<CountStepper> {
  late final _controller = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();

  /// The number in the field, or null if it is not one.
  int? get _typed => switch (TypedNumber.read(_controller.text)) {
    NumberTyped(:final value)
        when value == value.roundToDouble() &&
            value >= widget.least &&
            value <= widget.most =>
      value.round(),
    _ => null,
  };

  /// Whether the page says that the number in the field is none.
  bool get isWrong => _typed == null && _controller.text.trim().isNotEmpty;

  /// Leads back to the field and what is wrong with it.
  void show() {
    focusField(_focus);
    unawaited(Scrollable.ensureVisible(context, alignment: 0.5));
  }

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(CountStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // What was typed can become possible when the limits change. It did not
    // count before, so it must not stand there as if it did.
    final isOther =
        widget.value != oldWidget.value || widget.most != oldWidget.most;
    if (isOther && !isWrong && widget.value != _typed) _reset();
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _reset() {
    final text = '${widget.value}';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Whoever leaves the field sees the number that counts.
  void _onFocus() {
    if (!_focus.hasFocus) setState(_reset);
  }

  void _onTyped(String _) {
    setState(() {});
    if (_typed case final value?) widget.onChanged(value);
  }

  void _step(int by) {
    final value = (widget.value + by).clamp(widget.least, widget.most);
    setState(_reset);
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        AppStepper.small(
          widget.label,
          name: widget.name,
          value: '${widget.value}',
          field: StepperField(
            name: widget.name ?? widget.label,
            controller: _controller,
            focus: _focus,
            style: AppTextStyle.smallStepperNumber,
            onChanged: _onTyped,
            onDone: _focus.unfocus,
          ),
          onLess: () => _step(-1),
          onMore: () => _step(1),
        ),
        if (isWrong)
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.portionsWrong(widget.least, widget.most),
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }
}
