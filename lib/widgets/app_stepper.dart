// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import 'app_buttons.dart';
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
    required this.onLess,
    required this.onMore,
  }) : isSmall = false;

  /// One row: the label, then the buttons with the number between them.
  const AppStepper.small(
    this.label, {
    super.key,
    required this.value,
    required this.onLess,
    required this.onMore,
  }) : unit = null,
       isSmall = true;

  final String label;

  /// In the format of the language.
  final String value;
  final String? unit;
  final VoidCallback onLess;
  final VoidCallback onMore;
  final bool isSmall;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final less = _StepButton(
      AppIcons.minus,
      label: texts.less(label),
      onTap: onLess,
      isSmall: isSmall,
    );
    final more = _StepButton(
      AppIcons.plus,
      label: texts.more(label),
      onTap: onMore,
      isSmall: isSmall,
    );
    // Label, number and unit are read as one; a change is read out.
    Widget spoken(Widget child) => Semantics(
      container: true,
      liveRegion: true,
      label: '$label: $value${unit == null ? '' : ' $unit'}',
      child: ExcludeSemantics(child: child),
    );

    if (isSmall) {
      final title = AppText(label, AppTextStyle.rowTitle);
      final number = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: AppText(
          value,
          AppTextStyle.smallStepperNumber,
          align: TextAlign.center,
        ),
      );
      if (context.hasLargeText) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ExcludeSemantics(child: title),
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
          Expanded(child: ExcludeSemantics(child: title)),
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
          Flexible(child: AppText(value, AppTextStyle.stepperNumber)),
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

class _StepButton extends StatelessWidget {
  const _StepButton(
    this.icon, {
    required this.label,
    required this.onTap,
    required this.isSmall,
  });

  final AppIcons icon;
  final String label;
  final VoidCallback onTap;
  final bool isSmall;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    label: label,
    color: context.colors.soft,
    radius: isSmall ? AppSizes.fieldRadius : const Radius.circular(20),
    child: SizedBox(
      width: isSmall ? 52 : 68,
      height: isSmall ? AppSizes.touch : 68,
      child: Center(child: AppIcon(icon, size: isSmall ? AppSizes.icon : 30)),
    ),
  );
}
