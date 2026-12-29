// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import 'app_buttons.dart';
import 'app_text.dart';

/// A box that keeps things together.
class AppBox extends StatelessWidget {
  const AppBox({
    super.key,
    required this.children,
    this.isHero = false,
    this.onTap,
  });

  /// Texts inside a hero box take [AppColors.onHero].
  final List<Widget> children;

  /// For the most important number of a page, at most one on a page.
  final bool isHero;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = isHero ? context.colors.hero : context.colors.soft;
    final content = Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSizes.smallGap,
          children: children,
        ),
      ),
    );
    return onTap == null
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.all(AppSizes.boxRadius),
            ),
            child: content,
          )
        : Tappable(
            onTap: onTap!,
            color: color,
            radius: AppSizes.boxRadius,
            child: content,
          );
  }
}

/// A switch with what it does beside it. The whole box can be tapped.
class SwitchBox extends StatelessWidget {
  const SwitchBox(
    this.title, {
    super.key,
    this.text,
    required this.isOn,
    required this.onChanged,
  });

  final String title;
  final String? text;
  final bool isOn;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: () => onChanged(!isOn),
    isButton: false,
    isOn: isOn,
    color: context.colors.soft,
    radius: AppSizes.boxRadius,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(title, AppTextStyle.switchTitle),
                if (text != null)
                  AppText(
                    text!,
                    AppTextStyle.note,
                    color: context.colors.muted,
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          _SwitchPicture(isOn: isOn),
        ],
      ),
    ),
  );
}

class _SwitchPicture extends StatelessWidget {
  const _SwitchPicture({required this.isOn});

  final bool isOn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 54,
      height: 32,
      padding: const EdgeInsets.all(4),
      alignment: isOn ? Alignment.centerRight : Alignment.centerLeft,
      decoration: ShapeDecoration(
        color: isOn ? colors.button : colors.switchOff,
        shape: const StadiumBorder(),
      ),
      child: Container(
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: isOn ? colors.onButton : colors.onSwitchOff,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
