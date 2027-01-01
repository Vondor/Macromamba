// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../domain/typed_number.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import 'app_icon.dart';
import 'app_rows.dart';
import 'app_text.dart';
import 'typed_text.dart';

/// A field for text. [label] stands above it, or is only spoken if [icon] is
/// set, as in a search field.
class AppField extends StatelessWidget {
  const AppField(
    this.label, {
    super.key,
    required this.controller,
    this.hint,
    this.icon,
    this.error,
    this.onChanged,
    this.keyboard,
    this.inputFormatters,
    this.hasFocusAtFirst = false,
    this.action,
    this.focus,
    this.onDone,
    this.roomBelow = 20,
    this.lines,
    this.isLocked = false,
    this.isSecret = false,
  }) : assert(!isSecret || lines == null, 'hidden letters have no lines');

  final String label;
  final TextEditingController controller;
  final String? hint;
  final AppIcons? icon;

  /// What is wrong and what to do.
  final String? error;
  final ValueChanged<String>? onChanged;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? inputFormatters;

  /// The keyboard is there as soon as the page is.
  final bool hasFocusAtFirst;

  /// What the key at the lower right of the keyboard looks like.
  final TextInputAction? action;
  final FocusNode? focus;

  /// What that key does.
  final VoidCallback? onDone;

  /// As much below the typed text stays in sight above the keyboard.
  final double roomBelow;

  /// For a text with line breaks: as high as so many lines at first, and higher
  /// with a longer text.
  final int? lines;

  /// Takes no letters for the moment.
  final bool isLocked;

  /// For a password: its letters are hidden, and neither the keyboard nor
  /// Android learns or keeps them.
  final bool isSecret;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = AppTextStyle.body.style;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: const BorderRadius.all(AppSizes.fieldRadius),
      borderSide: BorderSide(color: color, width: AppSizes.border),
    );
    final field = TextField(
      controller: controller,
      focusNode: focus,
      onChanged: onChanged,
      onSubmitted: onDone == null ? null : (_) => onDone!(),
      keyboardType: lines == null ? keyboard : TextInputType.multiline,
      minLines: lines,
      maxLines: lines == null ? 1 : null,
      textCapitalization: lines == null
          ? TextCapitalization.none
          : TextCapitalization.sentences,
      inputFormatters: inputFormatters,
      autofocus: hasFocusAtFirst,
      readOnly: isLocked,
      obscureText: isSecret,
      autocorrect: isSecret ? false : null,
      enableSuggestions: !isSecret,
      enableIMEPersonalizedLearning: !isSecret,
      autofillHints: isSecret ? null : const [],
      scrollPadding: const EdgeInsets.all(20).copyWith(bottom: roomBelow),
      textInputAction: action,
      style: text.copyWith(color: colors.ink),
      cursorColor: colors.accent,
      contextMenuBuilder: (context, field) => TextMenu(field),
      decoration: InputDecoration(
        isDense: true,
        hintText: hint,
        hintStyle: text.copyWith(color: colors.muted),
        hintMaxLines: 3,
        // A long hint in large text takes several lines. Once it is gone, the
        // field is as high as the typed word, level with the icon.
        maintainHintSize: false,
        contentPadding: const EdgeInsets.all(14),
        constraints: const BoxConstraints(minHeight: AppSizes.field),
        prefixIcon: icon == null
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(start: 14, end: 12),
                child: AppIcon(icon!, color: colors.muted),
              ),
        prefixIconConstraints: const BoxConstraints(),
        enabledBorder: border(error == null ? colors.line : colors.warning),
        focusedBorder: border(error == null ? colors.accent : colors.warning),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        // One thing for the screen reader: the field with its name.
        MergeSemantics(
          child: icon != null
              ? Semantics(label: label, child: field)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [AppText(label, AppTextStyle.label), field],
                ),
        ),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: AppNote(error!, icon: AppIcons.warning, isWarning: true),
          ),
      ],
    );
  }
}

/// A field for a number, with comma or point. It explains itself if the number
/// can't be read or could be meant in two ways; [onChanged] gets the case, so
/// that no page can take such a number.
class NumberField extends StatefulWidget {
  const NumberField(
    this.label, {
    super.key,
    this.initialValue,
    this.hint,
    this.unit,
    this.isWeight = false,
    this.most = double.infinity,
    this.focus,
    this.hasFocusAtFirst = false,
    this.onDone,
    this.roomBelow = 20,
    required this.onChanged,
  });

  final String label;

  /// What the field shows at first, in grams if it [isWeight]. A later change of
  /// it has no effect.
  final double? initialValue;
  final String? hint;

  /// May be typed behind the number, such as "kcal". Not for a [isWeight],
  /// which has its own.
  final String? unit;

  /// Then the field is in the chosen units, and [onChanged] gets the grams.
  final bool isWeight;

  /// A larger number is too long.
  final double most;
  final FocusNode? focus;
  final bool hasFocusAtFirst;
  final VoidCallback? onDone;

  /// See [AppField.roomBelow].
  final double roomBelow;
  final ValueChanged<TypedNumber> onChanged;

  @override
  State<NumberField> createState() => _NumberFieldState();
}

class _NumberFieldState extends State<NumberField> {
  TextEditingController? _controller;

  final _text = TypedText();
  WeightUnit? _unit;

  TypedNumber get _typed => switch (_unit) {
    final unit? => _text.readWeight(
      _controller!.text,
      unit,
      sign: AppTexts.of(context).weightSign(unit),
      most: widget.most,
    ),
    null => _text.read(
      _controller!.text,
      (text, written) => TypedNumber.read(
        text,
        unit: widget.unit,
        written: written,
      ).upTo(widget.most),
    ),
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final texts = AppTexts.of(context);
    final unit = widget.isWeight ? texts.units.weight : null;
    if (_controller != null && unit == _unit) return;
    _unit = unit;
    final text = unit == null
        ? _text.show(widget.initialValue, texts.fieldNumber)
        : _text.showWeight(texts, unit, widget.initialValue);
    (_controller ??= TextEditingController()).text = text;
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppField(
      widget.label,
      controller: _controller!,
      hint: widget.hint,
      focus: widget.focus,
      hasFocusAtFirst: widget.hasFocusAtFirst,
      onDone: widget.onDone,
      roomBelow: widget.roomBelow,
      action: widget.onDone == null ? null : TextInputAction.done,
      // Far more than makes sense, but a pasted page is no number.
      inputFormatters: [LengthLimitingTextInputFormatter(40)],
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      error: texts.numberProblem(_typed),
      onChanged: (_) {
        final typed = _typed;
        _text.type(_controller!.text, typed);
        setState(() {});
        widget.onChanged(typed);
      },
    );
  }
}

/// Copy, paste and so on. Flutter's own menu hides what doesn't fit behind an
/// icon of its icon font, which the app doesn't have; here it goes into
/// another line.
class TextMenu extends StatelessWidget {
  const TextMenu(this.field, {super.key});

  final EditableTextState field;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final anchors = field.contextMenuAnchors;
    final items = field.contextMenuButtonItems;
    if (items.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      minimum: const EdgeInsets.all(8),
      child: CustomSingleChildLayout(
        delegate: TextSelectionToolbarLayoutDelegate(
          anchorAbove: anchors.primaryAnchor - const Offset(8, 16),
          anchorBelow:
              (anchors.secondaryAnchor ?? anchors.primaryAnchor) +
              const Offset(-8, 28),
        ),
        child: Material(
          color: colors.soft,
          elevation: 3,
          borderRadius: const BorderRadius.all(AppSizes.fieldRadius),
          clipBehavior: Clip.antiAlias,
          child: Wrap(
            children: [
              for (final item in items)
                TextButton(
                  onPressed: item.onPressed,
                  child: Text(
                    AdaptiveTextSelectionToolbar.getButtonLabel(context, item),
                    style: AppTextStyle.label.style.copyWith(color: colors.ink),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
