// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// A row of a list. With [onTap] it leads somewhere and has an arrow.
class AppRow extends StatelessWidget {
  const AppRow(
    this.title, {
    super.key,
    this.text,
    this.value,
    this.icon,
    this.trailing,
    this.hasArrow,
    this.changeLabel,
    this.onTap,
    this.isLast = false,
  });

  final String title;

  /// A second, smaller line.
  final String? text;

  /// A short text at the right end, such as "500 g".
  final String? value;
  final AppIcons? icon;

  /// Stands at the right end instead of the arrow, for example an [AppTag].
  final Widget? trailing;

  /// Whether it has the arrow. If null, it has one if it leads somewhere and
  /// has no [trailing].
  final bool? hasArrow;

  /// If what the row says is changed by tapping it: the spoken name of the
  /// pencil it has instead of the arrow.
  final String? changeLabel;
  final VoidCallback? onTap;

  /// The last row has no line below it.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final isLarge = context.hasLargeText;
    final valueText = value == null
        ? null
        : AppText(value!, AppTextStyle.label, color: colors.muted);
    final row = _RowFrame(
      isLast: isLast,
      child: Row(
        children: [
          if (icon != null) ...[
            AppIcon(icon!, size: AppSizes.rowIcon, color: colors.accent),
            const SizedBox(width: AppSizes.gap),
          ],
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(shortened(title, most: 200), AppTextStyle.rowTitle),
                if (text != null) ...[
                  const SizedBox(height: 2),
                  AppText(text!, AppTextStyle.rowText, color: colors.muted),
                ],
                if (isLarge) ?valueText,
                if (isLarge && trailing != null) ...[
                  const SizedBox(height: 4),
                  trailing!,
                ],
              ],
            ),
          ),
          if (!isLarge && valueText != null) ...[
            const SizedBox(width: AppSizes.gap),
            Flexible(
              flex: 2,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: valueText,
              ),
            ),
          ],
          if (!isLarge && trailing != null) ...[
            const SizedBox(width: AppSizes.gap),
            trailing!,
          ],
          if (hasArrow ?? (onTap != null && trailing == null)) ...[
            const SizedBox(width: AppSizes.gap),
            AppIcon(
              changeLabel == null ? AppIcons.next : AppIcons.edit,
              size: AppSizes.chevron,
              color: colors.muted,
              label: changeLabel,
            ),
          ],
        ],
      ),
    );
    return onTap == null
        ? MergeSemantics(child: row)
        : Tappable(onTap: onTap!, child: row);
  }
}

/// One of several choices below each other, of which one is selected.
class ChoiceRow extends StatelessWidget {
  const ChoiceRow(
    this.title, {
    super.key,
    this.text,
    this.preview,
    required this.isSelected,
    required this.onTap,
  });

  final String title;

  /// A smaller text below the title.
  final String? text;

  /// Shows what is chosen, below the title. The screen reader leaves it out.
  final Widget? preview;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    isButton: false,
    isOneOfSeveral: true,
    isSelected: isSelected,
    child: _RowFrame(
      minHeight: 66,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            // The mark takes no room of its own, so nothing moves.
            constraints: const BoxConstraints(minHeight: 28),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      AppText(shortened(title, most: 200), AppTextStyle.choice),
                      if (text case final text?)
                        AppText(
                          text,
                          AppTextStyle.rowText,
                          color: context.colors.muted,
                        ),
                    ],
                  ),
                ),
                if (isSelected)
                  AppIcon(
                    AppIcons.check,
                    size: 28,
                    color: context.colors.accent,
                  ),
              ],
            ),
          ),
          if (preview case final preview?) ...[
            const SizedBox(height: AppSizes.smallGap),
            ExcludeSemantics(child: preview),
            const SizedBox(height: AppSizes.smallGap),
          ],
        ],
      ),
    ),
  );
}

/// One of many things of which any number can be ticked.
class TickRow extends StatelessWidget {
  const TickRow(
    this.title, {
    super.key,
    required this.text,
    required this.isTicked,
    required this.onTap,
    this.isLast = false,
  });

  final String title;

  /// A second, smaller line.
  final String text;
  final bool isTicked;
  final VoidCallback onTap;

  /// The last row has no line below it.
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tappable(
      onTap: onTap,
      isButton: false,
      isTicked: isTicked,
      child: _RowFrame(
        isLast: isLast,
        child: Row(
          children: [
            Container(
              width: AppSizes.tick,
              height: AppSizes.tick,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isTicked ? colors.button : colors.background,
                borderRadius: const BorderRadius.all(AppSizes.tagRadius),
                border: Border.all(
                  color: isTicked ? colors.button : colors.muted,
                  width: AppSizes.border,
                ),
              ),
              child: isTicked
                  ? AppIcon(
                      AppIcons.check,
                      size: AppSizes.chevron,
                      color: colors.onButton,
                    )
                  : null,
            ),
            const SizedBox(width: AppSizes.gap),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(shortened(title, most: 200), AppTextStyle.rowTitle),
                  const SizedBox(height: 2),
                  AppText(text, AppTextStyle.rowText, color: colors.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RowFrame extends StatelessWidget {
  const _RowFrame({
    required this.child,
    this.isLast = false,
    this.minHeight = AppSizes.row,
  });

  final Widget child;
  final bool isLast;
  final double minHeight;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: minHeight),
    padding: const EdgeInsets.symmetric(vertical: 8),
    alignment: Alignment.center,
    decoration: isLast
        ? null
        : BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: context.colors.line,
                width: AppSizes.line,
              ),
            ),
          ),
    child: child,
  );
}

/// A word at the end of a row, such as "mine" or "9 left".
class AppTag extends StatelessWidget {
  const AppTag(this.text, {super.key, this.isHighlighted = false});

  final String text;
  final bool isHighlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ConstrainedBox(
      // Beside a title it takes no more than this.
      constraints: const BoxConstraints(maxWidth: 140),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: isHighlighted ? colors.highlight : colors.soft,
          borderRadius: const BorderRadius.all(AppSizes.tagRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 9),
          child: AppText(
            text,
            AppTextStyle.tag,
            color: isHighlighted ? colors.onHighlight : colors.muted,
          ),
        ),
      ),
    );
  }
}

/// A hint with an icon.
class AppNote extends StatelessWidget {
  const AppNote(
    this.text, {
    super.key,
    this.icon = AppIcons.info,
    this.isWarning = false,
  });

  final String text;
  final AppIcons icon;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final color = isWarning ? context.colors.warning : context.colors.muted;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppIcon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(child: AppText(text, AppTextStyle.note, color: color)),
      ],
    );
  }
}
