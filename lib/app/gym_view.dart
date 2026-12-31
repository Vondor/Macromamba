// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

/// Tells every page whether protein and grams come first (D-047). It changes
/// what is shown first and never what is stored. It stands above all pages,
/// like MealChartChoice.
class GymView extends InheritedWidget {
  const GymView(this.isOn, {super.key, required super.child});

  final bool isOn;

  /// What counts without a choice.
  static const standard = false;

  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GymView>()?.isOn ?? standard;

  @override
  bool updateShouldNotify(GymView old) => old.isOn != isOn;
}
