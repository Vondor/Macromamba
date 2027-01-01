// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import '../domain/targets/daily_target.dart';
import '../domain/targets/target_suggestion.dart';
import '../domain/units.dart';
import 'generated/app_texts.dart';
import 'numbers.dart';
import 'weights.dart';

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

  /// The weight of a body as somebody has typed it, in the chosen units.
  String bodyWeight(num kilograms) => _together(
    units == Units.us
        ? usBodyWeight(kilograms.toDouble())
        : this.kilograms(fieldNumber(kilograms.toDouble())),
  );

  /// The same for a weight that comes from the app, in whole pounds. From a
  /// limit it must be one that is taken: see [Units.bodyWeightFrom].
  String ourWeight(num kilograms) =>
      _together(wholeWeight(units.bodyWeight(kilograms.toDouble()).round()));

  /// So many kilograms or pounds.
  String wholeWeight(int number) => _together(
    units == Units.us
        ? pounds(this.number(number))
        : kilograms(this.number(number)),
  );

  /// The slim weight that the protein is counted for. It is counted per kg, so
  /// these stay in sight. In pounds it is the number of the page before.
  String slimForProtein(
    int kilograms, {
    double? typed,
    required double todayKg,
  }) => [
    _together(this.kilograms(number(kilograms))),
    if (units == Units.us)
      typed == null ? suggestedSlim(kilograms, todayKg) : bodyWeight(typed),
  ].join('\u00a0/\u00a0');

  /// The [suggested] slim weight.
  String suggestedSlim(int suggested, double todayKg) {
    final number = fieldNumber(suggestedSlimNumber(suggested, todayKg));
    return _together(units == Units.us ? pounds(number) : kilograms(number));
  }

  /// Today's weight as it stands in its field, if that is where it comes from:
  /// "same as today" must not be another number, such as 83 kg for 82.6.
  double suggestedSlimNumber(int suggested, double todayKg) =>
      todayKg.round() == suggested
      ? units.bodyWeight(todayKg)
      : units.bodyWeight(suggested.toDouble()).roundToDouble();

  /// The label of a field, which ends with "kg".
  String weightLabel(String label) => units == Units.us
      ? label.replaceFirst(RegExp(r'kg$'), bodyWeightSign)
      : label;

  String get bodyWeightSign => units == Units.us ? 'lb' : 'kg';

  /// Such as "168 cm" or "5 ft 6 in".
  String height(double centimetres) => units == Units.us
      ? _together(usHeight(centimetres))
      : this.centimetres(fieldNumber(centimetres));

  /// Limits as somebody can type them.
  String slipOfHeight(double lowest, double highest) => units == Units.us
      ? slipHeight(height(heightFrom(lowest)), height(heightUpTo(highest)))
      : slipHeight(number(lowest), height(highest));
  String slipOfWeight(double lowest, double highest) => slipWeight(
    number(units.bodyWeightFrom(lowest)),
    wholeWeight(units.bodyWeightUpTo(highest)),
  );

  /// The same for the slim weight. Between both ends there may be no whole
  /// number, for somebody who is very slim. Today's weight is taken, and never
  /// is more than that named, although 83 kg would be taken for 82.6.
  String slipOfSlim(double lowest, double highest, double todayKg) {
    final most = math.min(highest, todayKg);
    return units.bodyWeightFrom(lowest) > units.bodyWeightUpTo(most)
        ? slipWeight(
            fieldNumber(units.bodyWeight(todayKg)),
            bodyWeight(todayKg),
          )
        : slipOfWeight(lowest, most);
  }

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
