// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/target_store.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import 'cook_harness.dart';

/// A made-up target.
DailyTarget targetOf({
  TargetGoal goal = TargetGoal.weight,
  TargetAmount? calories,
  TargetAmount? protein,
  double? mealProtein,
  double? mealCalories,
}) => DailyTarget(
  goal: goal,
  calories: calories,
  protein: protein,
  mealProtein: mealProtein,
  mealCalories: mealCalories,
);

TargetAmount exactly(double value) => (from: value, to: value);

Future<void> targetFrom(AppDatabase db, String day, DailyTarget? target) =>
    TargetStore(db).set(target, from: day);

/// Goes the way of the pages about a target, in any language.
extension TargetPages on CookingTester {
  AppTexts get texts =>
      AppTexts.of(tester.element(find.byType(Navigator).first));

  Finder field(int index) => find.byType(TextField).at(index);

  Future<void> openTarget() async {
    await tapTab(texts.tabDay);
    await tapText(texts.myTarget);
  }

  /// Fills in the page "About you", which is open.
  Future<void> aboutYou({
    required String age,
    required String height,
    bool isWoman = false,
    bool? isPregnant,
    String? day,
    String? training,
  }) async {
    await type(age, into: field(0));
    await type(height, into: field(1));
    await tapText(isWoman ? texts.formulaWomen : texts.formulaMen);
    if (isPregnant != null) await tapText(isPregnant ? texts.yes : texts.no);
    await tapText(day ?? texts.daySitting);
    await tapText(training ?? texts.trainingNone);
  }

  Future<void> next() => tapText(texts.nextPage);
  Future<void> show() => tapText(texts.showMyTarget);

  /// The example of docs/BUILD_PLAN.md: 34 years, 168 cm, sitting.
  Future<void> woman({String wanted = '65'}) async {
    await openTarget();
    await next();
    await aboutYou(age: '34', height: '168', isWoman: true, isPregnant: false);
    await next();
    await type(wanted, into: field(0));
    await show();
  }

  /// The other one: 30 years, 182 cm, sitting, trains three times.
  Future<void> man(String goal, List<String> weights) async {
    await openTarget();
    await tapText(goal);
    await next();
    await aboutYou(age: '30', height: '182', training: '3');
    await next();
    for (final (index, it) in weights.indexed) {
      await type(it, into: field(index));
    }
  }

  Future<List<Map<String, Object?>>> rows(String table) async =>
      (await tester.runAsync(() => store.real.select('SELECT * FROM $table')))!;
}
