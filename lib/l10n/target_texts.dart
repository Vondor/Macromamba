// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/targets/daily_target.dart';
import '../domain/targets/target_suggestion.dart';
import 'generated/app_texts.dart';
import 'numbers.dart';

/// The numbers of a daily target in words. A range looks like 128–176 and is
/// read out as "128 to 176": what [isSpoken] is for the screen reader.
extension TargetTexts on AppTexts {
  String span(num from, num to, {bool isSpoken = false, int decimals = 0}) {
    final (a, b) = (
      number(from, decimals: decimals),
      number(to, decimals: decimals),
    );
    return a == b
        ? a
        : isSpoken
        ? fromTo(a, b)
        : '$a–$b';
  }

  String kcal(TargetAmount it, {bool isSpoken = false}) =>
      _together(kilocalories(span(it.from, it.to, isSpoken: isSpoken)));

  String gramsOf(TargetAmount it, {bool isSpoken = false}) =>
      _together(grams(span(it.from, it.to, isSpoken: isSpoken)));

  /// As [kcal] with a number that was rounded for display only.
  String aboutKcal(double value) =>
      _together(kilocalories(number((value / 10).round() * 10)));

  String kg(num value) => _together(kilograms(fieldNumber(value.toDouble())));

  /// Such as "183 g protein and 2,870 kcal".
  String amounts(
    TargetAmount? calories,
    TargetAmount? protein, {
    bool isProteinFirst = true,
    bool isSpoken = false,
  }) {
    final all = [
      if (protein != null) proteinOf(gramsOf(protein, isSpoken: isSpoken)),
      if (calories != null) kcal(calories, isSpoken: isSpoken),
    ];
    return (isProteinFirst ? all : all.reversed).reduce(bothOf);
  }

  /// All of [target], such as "1,900 kcal a day" and below it "50 g protein and
  /// 400 kcal per meal".
  String targetInShort(DailyTarget target, {bool isSpoken = false}) => [
    if (target.hasDay)
      targetPerDay(
        amounts(
          target.calories,
          target.protein,
          isProteinFirst: target.isProteinFirst,
          isSpoken: isSpoken,
        ),
      ),
    if (target.hasMeal)
      targetPerMeal(
        amounts(
          one(target.mealCalories),
          one(target.mealProtein),
          isSpoken: isSpoken,
        ),
      ),
  ].join('\n');

  String goalName(TargetGoal goal) => switch (goal) {
    TargetGoal.weight => goalWeight,
    TargetGoal.muscle => goalMuscle,
    TargetGoal.lean => goalLean,
  };

  static String _together(String amount) => amount.replaceAll(' ', '\u00a0');
}

TargetAmount? one(double? value) =>
    value == null ? null : (from: value, to: value);

TargetAmount amountOf(TargetRange it) =>
    (from: it.from.toDouble(), to: it.to.toDouble());
