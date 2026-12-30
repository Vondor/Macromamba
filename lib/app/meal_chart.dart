// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

/// How a meal shows where its calories come from (D-024). The names are what
/// is stored (docs/DATA_FORMAT.md), so they stay.
enum MealChart {
  bar,
  plate,
  bowl,
  snake;

  /// What counts without a choice, or with one this version does not know.
  static const standard = bar;
}

/// Tells every page which chart the user has chosen. It stands above all
/// pages, so that a change counts at once on those that are already open.
class MealChartChoice extends InheritedWidget {
  const MealChartChoice(this.chart, {super.key, required super.child});

  final MealChart chart;

  static MealChart of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MealChartChoice>()?.chart ??
      MealChart.standard;

  @override
  bool updateShouldNotify(MealChartChoice old) => old.chart != chart;
}
