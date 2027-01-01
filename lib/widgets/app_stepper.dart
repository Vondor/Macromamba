// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/weights.dart';
import 'app_buttons.dart';
import 'app_field.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// A number with a button for less and one for more. Whoever uses it decides
/// what one step is and where it ends.
class AppStepper extends StatelessWidget {
  /// Large, with the number between the buttons.
  const AppStepper(
    this.label, {
    super.key,
    required this.value,
    this.unit,
    this.name,
    this.field,
    required this.onLess,
    required this.onMore,
  }) : isSmall = false,
       text = null,
       showsText = false;

  /// One row: the label, then the buttons with the number between them.
  const AppStepper.small(
    this.label, {
    super.key,
    required this.value,
    this.name,
    this.text,
    this.showsText = true,
    this.field,
    required this.onLess,
    required this.onMore,
  }) : unit = null,
       isSmall = true;

  final String label;

  /// In the format of the language.
  final String value;
  final String? unit;

  /// The spoken name, if [label] is a whole question.
  final String? name;

  /// A second, smaller line below the [label] of a row. It has its room also
  /// while it is not shown, so that the buttons stay under the finger.
  final String? text;
  final bool showsText;

  /// Stands in the place of [value] if the number can be typed as well.
  final StepperField? field;
  final VoidCallback onLess;
  final VoidCallback onMore;
  final bool isSmall;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final less = StepButton(
      AppIcons.minus,
      label: texts.less(name ?? label),
      onTap: onLess,
      isSmall: isSmall,
    );
    final more = StepButton(
      AppIcons.plus,
      label: texts.more(name ?? label),
      onTap: onMore,
      isSmall: isSmall,
    );
    // Label, number and unit are read as one; a change is read out.
    // A field speaks for itself.
    Widget spoken(Widget child) => field != null
        ? child
        : Semantics(
            container: true,
            liveRegion: true,
            label: '$label: $value${unit == null ? '' : ' $unit'}',
            child: ExcludeSemantics(child: child),
          );

    if (isSmall) {
      final name = ExcludeSemantics(
        child: AppText(label, AppTextStyle.rowTitle),
      );
      final title = text == null
          ? name
          : IndexedStack(
              index: showsText ? 1 : 0,
              alignment: AlignmentDirectional.centerStart,
              children: [
                name,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    name,
                    AppText(text!, AppTextStyle.rowText, color: colors.muted),
                  ],
                ),
              ],
            );
      final number = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child:
            field ??
            AppText(
              value,
              AppTextStyle.smallStepperNumber,
              align: TextAlign.center,
            ),
      );
      if (context.hasLargeText) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            title,
            Row(
              children: [
                less,
                Expanded(child: spoken(number)),
                more,
              ],
            ),
          ],
        );
      }
      return Row(
        children: [
          Expanded(child: title),
          const SizedBox(width: 8),
          less,
          SizedBox(width: 62, child: spoken(number)),
          more,
        ],
      );
    }

    final title = ExcludeSemantics(
      child: AppText(
        label,
        AppTextStyle.label,
        color: colors.muted,
        align: TextAlign.center,
      ),
    );
    final number = spoken(
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        spacing: 6,
        children: [
          Flexible(child: field ?? AppText(value, AppTextStyle.stepperNumber)),
          if (unit != null)
            AppText(unit!, AppTextStyle.unit, color: colors.muted),
        ],
      ),
    );
    return Column(
      spacing: 4,
      children: context.hasLargeText
          ? [
              title,
              number,
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 24,
                children: [less, more],
              ),
            ]
          : [
              title,
              Row(
                spacing: 8,
                children: [
                  less,
                  Expanded(child: number),
                  more,
                ],
              ),
            ],
    );
  }
}

/// The number of an [AppStepper], for typing. It gets smaller instead of being
/// cut off, and touching it selects the whole number, so that typing replaces
/// it.
class StepperField extends StatefulWidget {
  const StepperField({
    super.key,
    required this.name,
    required this.controller,
    required this.focus,
    required this.onChanged,
    required this.onDone,
    this.style = AppTextStyle.stepperNumber,
    this.hasDecimals = false,
    this.hasFocusAtFirst = false,
  });

  /// What the screen reader calls it.
  final String name;
  final TextEditingController controller;
  final FocusNode focus;
  final ValueChanged<String> onChanged;

  /// The key at the lower right of the keyboard.
  final VoidCallback onDone;
  final AppTextStyle style;
  final bool hasDecimals;
  final bool hasFocusAtFirst;

  @override
  State<StepperField> createState() => _StepperFieldState();
}

class _StepperFieldState extends State<StepperField> {
  var _isNewlyTouched = true;

  @override
  void initState() {
    super.initState();
    widget.focus.addListener(_onFocus);
  }

  @override
  void dispose() {
    widget.focus.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    if (!widget.focus.hasFocus) _isNewlyTouched = true;
  }

  void _onTap() {
    if (!_isNewlyTouched) return;
    _isNewlyTouched = false;
    final controller = widget.controller;
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final style = widget.style.style.copyWith(color: colors.ink);
    UnderlineInputBorder border(Color color) => UnderlineInputBorder(
      borderSide: BorderSide(color: color, width: AppSizes.border),
    );
    return MergeSemantics(
      child: Semantics(
        label: spokenIn(context, widget.name) ?? widget.name,
        child: LayoutBuilder(
          builder: (context, place) => ValueListenableBuilder(
            valueListenable: widget.controller,
            builder: (context, typed, _) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: AppText.fitting(
                  context,
                  // Spaces would count as an end of the word.
                  typed.text.replaceAll(' ', '0'),
                  style,
                  // Room for the cursor.
                  place.maxWidth - 6,
                ),
              ),
              child: TextField(
                controller: widget.controller,
                focusNode: widget.focus,
                autofocus: widget.hasFocusAtFirst,
                onTap: _onTap,
                onChanged: widget.onChanged,
                onSubmitted: (_) => widget.onDone(),
                keyboardType: TextInputType.numberWithOptions(
                  decimal: widget.hasDecimals,
                ),
                textInputAction: TextInputAction.done,
                // Far more than makes sense, but a pasted page is no number.
                inputFormatters: [LengthLimitingTextInputFormatter(40)],
                textAlign: TextAlign.center,
                style: style,
                cursorColor: colors.accent,
                contextMenuBuilder: (_, field) => TextMenu(field),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  constraints: const BoxConstraints(minHeight: AppSizes.touch),
                  enabledBorder: border(colors.muted),
                  focusedBorder: border(colors.accent),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Puts the cursor into a field and opens the keyboard, also if the cursor is
/// there already and only the keyboard was closed.
void focusField(FocusNode focus) {
  focus.requestFocus();
  focus.context
      ?.findAncestorStateOfType<EditableTextState>()
      ?.requestKeyboard();
}

/// One line of a [SwitchStepper].
typedef SwitchLine = (String text, AppTextStyle style, {bool isMuted});

/// Goes through things one after the other, such as days: which one it is stands
/// between the buttons, or above them with large text. The [lines] are always
/// so high, and get smaller instead of longer, so that the buttons stay under
/// the finger.
class SwitchStepper extends StatelessWidget {
  const SwitchStepper(
    this.lines, {
    super.key,
    this.icons = (AppIcons.back, AppIcons.next),
    required this.lessLabel,
    required this.moreLabel,
    required this.onLess,
    required this.onMore,
  });

  final List<SwitchLine> lines;
  final (AppIcons, AppIcons) icons;

  /// The spoken names of the buttons.
  final String lessLabel;
  final String moreLabel;

  /// Null where it ends. The arrow stays in its place, so that nothing moves.
  final VoidCallback? onLess;
  final VoidCallback? onMore;

  @override
  Widget build(BuildContext context) {
    final isLarge = context.hasLargeText;
    final less = StepButton(icons.$1, label: lessLabel, onTap: onLess);
    final more = StepButton(icons.$2, label: moreLabel, onTap: onMore);
    final words = Semantics(
      container: true,
      liveRegion: true,
      label: lines.map((it) => it.$1).join(': '),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: isLarge
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.center,
          children: [
            for (final (text, style, :isMuted) in lines)
              SizedBox(
                height:
                    MediaQuery.textScalerOf(context).scale(style.size) *
                    style.style.height!,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: AppText(
                    text,
                    style,
                    color: isMuted ? context.colors.muted : null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (!isLarge) {
      return Row(
        spacing: AppSizes.smallGap,
        children: [
          less,
          Expanded(child: words),
          more,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        words,
        Row(
          spacing: AppSizes.smallGap,
          children: [
            Expanded(child: less),
            Expanded(child: more),
          ],
        ),
      ],
    );
  }
}

/// The button for less or more, or for the one before or after it.
class StepButton extends StatelessWidget {
  const StepButton(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
    this.isSmall = true,
  });

  final AppIcons icon;
  final String label;

  /// Null where there is nothing further. Only a pale arrow is left then.
  final VoidCallback? onTap;
  final bool isSmall;

  @override
  Widget build(BuildContext context) {
    final picture = SizedBox(
      width: isSmall ? 52 : 68,
      height: isSmall ? AppSizes.touch : 68,
      child: Center(child: AppIcon(icon, size: isSmall ? AppSizes.icon : 30)),
    );
    final onTap = this.onTap;
    if (onTap == null) {
      return Semantics(
        container: true,
        button: true,
        enabled: false,
        label: label,
        child: Opacity(opacity: 0.25, child: picture),
      );
    }
    return Tappable(
      onTap: onTap,
      label: label,
      color: context.colors.soft,
      radius: isSmall ? AppSizes.fieldRadius : const Radius.circular(20),
      child: picture,
    );
  }
}
