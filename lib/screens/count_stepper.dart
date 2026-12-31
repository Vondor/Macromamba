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
import 'saving.dart';

/// Why a typed number can't be one.
enum _Wrong { noCount, tooMany }

/// A whole number from [least] to [most], with the buttons or typed. What can't
/// be one is explained and changes nothing, also after the field was left.
class CountStepper extends StatefulWidget {
  const CountStepper(
    this.label, {
    super.key,
    this.name,
    this.text,
    this.showsText = true,
    required this.value,
    this.least = leastPortions,
    this.most = mostPortions,
    required this.onChanged,
  });

  final String label;

  /// The spoken name, if [label] is a whole question.
  final String? name;

  /// As in [AppStepper.small].
  final String? text;
  final bool showsText;
  final int value;
  final int least;

  /// Less than [mostPortions] if more would make too many portions together
  /// with another number.
  final int most;
  final ValueChanged<int> onChanged;

  @override
  State<CountStepper> createState() => CountStepperState();
}

class CountStepperState extends State<CountStepper> {
  late final _controller = TextEditingController(text: '${widget.value}');
  final _focus = FocusNode();
  final _haste = Haste();

  /// What was typed last and did not count when the field was left. Without a
  /// reason if it would be possible by now.
  ({String typed, _Wrong? why})? _notTaken;

  /// Any number of portions in the field, also one above the most.
  int? get _count => switch (TypedNumber.read(_controller.text)) {
    NumberTyped(:final value)
        when value == value.roundToDouble() &&
            value >= widget.least &&
            value <= mostPortions =>
      value.round(),
    _ => null,
  };

  /// The number in the field, or null if it is not one.
  int? get _typed => switch (_count) {
    final count? when count <= widget.most => count,
    _ => null,
  };

  _Wrong? get _why => !isWrong
      ? null
      : _count == null
      ? _Wrong.noCount
      : _Wrong.tooMany;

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
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
  }

  @override
  void didUpdateWidget(CountStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // What was typed can become possible when the limits change. It did not
    // count before, so it must not stand there as if it did.
    final isOther =
        widget.value != oldWidget.value || widget.most != oldWidget.most;
    if (!isOther) return;
    _notTaken = null;
    if (_typed case final typed? when typed != widget.value) {
      if (widget.value == oldWidget.value) _refuse();
      _reset();
    } else if (!isWrong) {
      _reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    _haste.dispose();
    super.dispose();
  }

  void _refuse() => _notTaken = (typed: _controller.text.trim(), why: _why);

  void _reset() {
    final text = '${widget.value}';
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Whoever leaves the field sees the number that counts, and why it is not
  /// what was typed.
  void _onFocus() {
    if (_focus.hasFocus) return;
    setState(() {
      if (isWrong) _refuse();
      _reset();
    });
  }

  void _onTyped(String _) {
    setState(() => _notTaken = null);
    if (_typed case final value?) widget.onChanged(value);
  }

  void _step(int by) {
    if (_haste.isActive) return;
    final value = (widget.value + by).clamp(widget.least, widget.most);
    setState(() {
      _notTaken = null;
      _reset();
    });
    widget.onChanged(value);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final wrong = [
      if (_notTaken case final it?)
        texts.numberNotTaken(it.typed, widget.value),
      ...switch (_notTaken?.why ?? _why) {
        _Wrong.noCount => [texts.portionsWrong(widget.least, mostPortions)],
        _Wrong.tooMany => [texts.tooManyPortions(mostPortions)],
        null => const <String>[],
      },
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        AppStepper.small(
          widget.label,
          name: widget.name,
          text: widget.text,
          showsText: widget.showsText,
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
        if (wrong.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: AppNote(
              wrong.join('\n'),
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }
}
