// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

/// Tells every page whether amounts are compared with those for a day (D-027).
/// It stands above all pages, like MealChartChoice.
class DailyComparison extends InheritedWidget {
  const DailyComparison(this.isOn, {super.key, required super.child});

  final bool isOn;

  /// What counts without a choice.
  static const standard = true;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DailyComparison>()?.isOn ??
      standard;

  @override
  bool updateShouldNotify(DailyComparison old) => old.isOn != isOn;
}
