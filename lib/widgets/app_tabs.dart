// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// The bar at the bottom of the main pages.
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
              // All four names in one size: the largest in which each fits.
              final width = place.maxWidth / tabs.length - 4;
              final wanted = MediaQuery.textScalerOf(context);
              final widest = tabs
                  .map(
                    (tab) => AppText.widestWord(
                      context,
                      // On one line: "My day" is short enough.
                      tab.$2.replaceAll(' ', '\u00a0'),
                      AppTextStyle.selectedTab.style,
                      wanted,
                    ),
                  )
                  .reduce((a, b) => a > b ? a : b);
              final scaler = widest > width
                  ? TextScaler.linear(
                      wanted.scale(AppTextStyle.tab.size) /
                          AppTextStyle.tab.size *
                          width /
                          widest,
                    )
                  : wanted;
              return MediaQuery(
                data: MediaQuery.of(context).copyWith(textScaler: scaler),
                child: Row(
                  children: [
                    for (final (index, (icon, name)) in tabs.indexed)
                      Expanded(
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
                                  name.replaceAll(' ', '\u00a0'),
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

  Color _color(AppColors colors, int index) =>
      index == selected ? colors.accent : colors.muted;
}
