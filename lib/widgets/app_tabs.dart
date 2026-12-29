// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// The bar at the bottom of the main pages. In a very narrow window the tabs
/// stand in two rows, so that their names never get smaller than normal.
class AppTabs extends StatelessWidget {
  const AppTabs({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<(AppIcons, String)> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final places = MaterialLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.background,
        border: Border(
          top: BorderSide(color: colors.line, width: AppSizes.line),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: LayoutBuilder(
            builder: (context, place) {
              final wanted =
                  MediaQuery.textScalerOf(context)
                      .scale(AppTextStyle.tab.size) /
                  AppTextStyle.tab.size;
              final needed = [
                for (final (_, name) in tabs)
                  AppText.widestWord(
                    context,
                    _onOneLine(name),
                    AppTextStyle.selectedTab.style,
                    TextScaler.noScaling,
                  ),
              ];
              // Wide enough for its name and for a finger.
              double widthOf(int index, double scale) =>
                  math.max(needed[index] * scale + _gap, AppSizes.touch);
              bool fits(double scale) =>
                  [for (var i = 0; i < tabs.length; i++) widthOf(i, scale)]
                      .reduce((a, b) => a + b) <=
                  place.maxWidth;
              // All names in one size: the one the user wants, or about the
              // largest that fits, but never smaller than normal.
              final least = math.min(wanted, 1.0);
              var scale = wanted;
              while (scale > least && !fits(scale)) {
                scale = math.max(least, scale - 0.02);
              }
              final isInOneRow = fits(scale);
              final perRow = isInOneRow
                  ? tabs.length
                  : (tabs.length / 2).ceil();
              // Equally wide if that is enough for the longest name.
              final widest = needed.reduce(math.max) * scale + _gap;
              final isEven = !isInOneRow || widest <= place.maxWidth / perRow;
              Widget tab(int index) {
                final (icon, name) = tabs[index];
                return Expanded(
                  flex: isEven ? 1 : (widthOf(index, scale) * 100).round(),
                  child: Tappable(
                    hint: places.tabLabel(
                      tabIndex: index + 1,
                      tabCount: tabs.length,
                    ),
                    onTap: () => onSelected(index),
                    isSelected: index == selected,
                    radius: AppSizes.buttonRadius,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          AppIcon(
                            icon,
                            size: AppSizes.rowIcon,
                            color: _color(colors, index),
                          ),
                          AppText(
                            _onOneLine(name),
                            index == selected
                                ? AppTextStyle.selectedTab
                                : AppTextStyle.tab,
                            color: _color(colors, index),
                            align: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }

              return MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(scale)),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < tabs.length; i += perRow)
                      Row(
                        children: [
                          for (var j = i; j < i + perRow; j++)
                            if (j < tabs.length) tab(j) else const Spacer(),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  /// Free room beside a name.
  static const _gap = 4.0;

  /// Two short words, such as "My day".
  static String _onOneLine(String name) => name.replaceAll(' ', '\u00a0');

  Color _color(AppColors colors, int index) =>
      index == selected ? colors.accent : colors.muted;
}
