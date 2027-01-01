// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../l10n/weights.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// What everything that can be tapped is made of: the reaction to a finger, a
/// keyboard and the screen reader, which reads all texts inside as one name.
class Tappable extends StatelessWidget {
  const Tappable({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.hint,
    this.color,
    this.border,
    this.radius = Radius.zero,
    this.isButton = true,
    this.isSelected,
    this.isOneOfSeveral = false,
    this.isTicked,
    this.isOn,
  });

  final VoidCallback onTap;
  final Widget child;

  /// The spoken name if the texts inside don't say it. They are then not read.
  final String? label;

  /// Read after the name.
  final String? hint;
  final Color? color;
  final Color? border;
  final Radius radius;
  final bool isButton;

  /// Read as "selected" or "not selected".
  final bool? isSelected;

  /// Read as one of several choices, of which exactly one is [isSelected].
  final bool isOneOfSeveral;

  /// Read as a box that is ticked or not.
  final bool? isTicked;

  /// Read as a switch.
  final bool? isOn;

  @override
  Widget build(BuildContext context) {
    final ink = context.colors.ink;
    return MergeSemantics(
      child: Semantics(
        button: isButton,
        label: switch (label) {
          final label? => spokenIn(context, label) ?? label,
          null => null,
        },
        hint: hint,
        selected: isOneOfSeveral ? null : isSelected,
        checked: isOneOfSeveral ? isSelected : isTicked,
        inMutuallyExclusiveGroup: isOneOfSeveral ? true : null,
        toggled: isOn,
        child: Material(
          type: color == null ? MaterialType.transparency : MaterialType.canvas,
          color: color,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(radius),
            side: border == null
                ? BorderSide.none
                : BorderSide(color: border!, width: AppSizes.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            highlightColor: ink.withValues(alpha: 0.06),
            splashColor: ink.withValues(alpha: 0.08),
            focusColor: ink.withValues(alpha: 0.2),
            child: label == null ? child : ExcludeSemantics(child: child),
          ),
        ),
      ),
    );
  }
}

enum ButtonKind {
  /// The one thing most people do next.
  primary,

  /// Something else that is useful here.
  secondary,

  /// The quiet way out.
  quiet,

  /// Leads to more about what stands above it.
  link,
}

/// A button over the whole width. There is no greyed-out one: a button that
/// can't work yet says on tapping what is missing.
class AppButton extends StatelessWidget {
  const AppButton(
    this.text, {
    super.key,
    required this.onTap,
    this.label,
    this.kind = ButtonKind.primary,
    this.icon,
    this.isWarning = false,
    this.isAccent = false,
  });

  final String text;

  /// The spoken name, if several buttons of a page have the same [text].
  final String? label;
  final VoidCallback onTap;
  final ButtonKind kind;
  final AppIcons? icon;

  /// It takes something away. Not for a [ButtonKind.primary].
  final bool isWarning;

  /// It leads on from what stands above it. Only for a [ButtonKind.secondary].
  final bool isAccent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (background, foreground, border) = switch (kind) {
      ButtonKind.primary => (colors.button, colors.onButton, null),
      ButtonKind.secondary => (colors.background, colors.ink, colors.line),
      ButtonKind.quiet => (null, colors.muted, null),
      ButtonKind.link => (null, colors.accent, null),
    };
    final color = isWarning && kind != ButtonKind.primary
        ? colors.warning
        : isAccent
        ? colors.accent
        : foreground;
    final isQuiet = kind == ButtonKind.quiet || kind == ButtonKind.link;
    return Tappable(
      onTap: onTap,
      label: label,
      color: background,
      border: border,
      radius: AppSizes.buttonRadius,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: isQuiet ? AppSizes.touch : AppSizes.button,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (icon != null) ...[
                AppIcon(icon!, color: color),
                const SizedBox(width: 10),
              ],
              Flexible(
                child: AppText(
                  text,
                  isQuiet ? AppTextStyle.label : AppTextStyle.button,
                  color: color,
                  align: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two buttons side by side, or one below the other with large text.
class ButtonPair extends StatelessWidget {
  const ButtonPair(this.first, this.second, {super.key});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => context.hasLargeText
      ? Column(children: [first, const SizedBox(height: 10), second])
      : Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 12),
            Expanded(child: second),
          ],
        );
}

/// An icon that can be tapped. [label] is its spoken name.
class IconAction extends StatelessWidget {
  const IconAction(
    this.icon, {
    super.key,
    required this.label,
    required this.onTap,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    label: label,
    radius: AppSizes.chipRadius,
    child: SizedBox.square(
      dimension: AppSizes.touch,
      child: Center(child: AppIcon(icon, size: AppSizes.rowIcon)),
    ),
  );
}

/// A short choice, several in a `Wrap`.
class AppChip extends StatelessWidget {
  const AppChip(
    this.text, {
    super.key,
    this.label,
    required this.onTap,
    this.isSelected = false,
  });

  final String text;

  /// What a screen reader says instead of the [text].
  final String? label;
  final VoidCallback onTap;

  /// Null if tapping does something at once instead of selecting it.
  final bool? isSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isFilled = isSelected ?? false;
    return Tappable(
      onTap: onTap,
      label: label,
      isSelected: isSelected,
      color: isFilled ? colors.button : colors.background,
      border: isFilled ? colors.button : colors.line,
      radius: AppSizes.chipRadius,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: AppSizes.touch,
          minWidth: AppSizes.touch,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 17),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: AppText(
                  text,
                  AppTextStyle.label,
                  color: isFilled ? colors.onButton : colors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
