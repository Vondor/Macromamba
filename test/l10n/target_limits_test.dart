// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/energy_need.dart';
import 'package:macromamba/domain/targets/target_numbers.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';
import 'package:macromamba/domain/targets/weight_outlook.dart';
import 'package:macromamba/domain/units.dart';
import 'package:macromamba/l10n/target_texts.dart';
import 'package:macromamba/l10n/weights.dart';
import 'package:macromamba/screens/target_pages.dart';

/// Every weight that a page about a target shows or suggests is taken if
/// somebody types it, in both units. The pages compare exact kilograms, and
/// what they show is rounded.
void main() {
  final inUnits = {
    for (final it in Units.values) it: textsIn(const Locale('en'), it),
  };

  /// The weights in a text, without a height.
  List<double> weightsIn(String text) => [
    for (final it in RegExp(r'\d+(\.\d+)?').allMatches(text))
      double.parse(it[0]!),
  ];

  /// A man of 30 who trains three times, and everything his pages show.
  void checkPerson(Units units, double heightCm, double todayKg) {
    final texts = inUnits[units]!;
    TargetDraft draft(TargetGoal goal, {double? wanted, double? slim}) =>
        TargetDraft(
          BodyData(
            age: 30,
            heightCm: heightCm,
            formula: EnergyFormula.men,
            activity: DailyActivity.sitting,
            training: Training.low,
            weightKg: todayKg,
            wantedKg: wanted == null ? todayKg : units.kilogramsOf(wanted),
            slimKg: slim == null ? null : units.kilogramsOf(slim),
          ),
        )..goal = goal;
    TargetAnswer answer(TargetGoal goal, {double? wanted, double? slim}) =>
        draft(goal, wanted: wanted, slim: slim).answerIn(units);

    // Too light or too few calories whatever else is typed.
    final plain = answer(TargetGoal.lean);
    if (plain is! SuggestedTarget) return;
    final who = '$units, $heightCm cm, $todayKg kg';
    final shown = weightsIn(texts.bodyWeight(todayKg)).single;
    void same(TargetAnswer it, String what) {
      expect(it, isA<SuggestedTarget>(), reason: '$who: $what');
      it as SuggestedTarget;
      expect(
        (it.calories, it.protein, it.slimKg),
        (plain.calories, plain.protein, plain.slimKg),
        reason: '$who: $what',
      );
    }

    same(answer(TargetGoal.lean, wanted: shown), 'today as wanted');
    final ours = suggestedSlimWeight(todayKg: todayKg, heightCm: heightCm);
    final suggested = weightsIn(texts.suggestedSlim(ours, todayKg)).single;
    same(answer(TargetGoal.lean, slim: suggested), 'our slim weight');
    void notAboveToday(double weight, String what) => expect(
      answer(TargetGoal.lean, wanted: weight),
      isNot(isA<WantedAboveToday>()),
      reason: '$who: $weight as wanted, $what',
    );
    notAboveToday(suggested, 'our slim weight');

    // Taken in these units, it can be edited in the others.
    final taken = draft(TargetGoal.lean, wanted: shown);
    for (final other in Units.values) {
      same(taken.answerIn(other), 'today as wanted, then $other');
      if (todayKg.round() <= weightAtBmi(TargetNumbers.mostSlimBmi, heightCm)) {
        expect(
          draft(TargetGoal.muscle, slim: shown).answerIn(other),
          isA<SuggestedTarget>(),
          reason: '$who: today as slim, then $other',
        );
      }
    }

    for (final goal in [TargetGoal.muscle, TargetGoal.lean]) {
      final asToday = answer(goal, slim: shown);
      final mostForHeight = weightAtBmi(TargetNumbers.mostSlimBmi, heightCm);
      if (todayKg.round() <= mostForHeight) {
        expect(asToday, isA<SuggestedTarget>(), reason: '$who: today as slim');
      } else {
        expect(
          asToday,
          isA<SlimWeightTooHigh>().having(
            (it) => it.limit,
            'limit',
            SlimLimit.height,
          ),
          reason: who,
        );
      }
      // Far too low and far too high, each with limits that are taken.
      for (final wrong in [1.0, 600.0]) {
        final it = draft(goal, slim: wrong);
        final text = refusalOnPage(
          texts,
          it.answerIn(units) as NoSuggestion,
          it,
        )!;
        final limits = weightsIn(text);
        expect(limits, hasLength(wrong == 1 ? 2 : 1), reason: '$who: $text');
        expect(limits.first, lessThanOrEqualTo(limits.last), reason: text);
        for (final limit in limits) {
          expect(
            answer(goal, slim: limit),
            isA<SuggestedTarget>(),
            reason: '$who: $limit of "$text"',
          );
          notAboveToday(limit, text);
        }
      }
    }

    // No more than what is rounded away: the next number is refused. In kg that
    // is half a tenth of a pound, 23 g, as the weight may come from pounds.
    final above = units == Units.us ? shown + 0.1 : shown + 0.023;
    expect(
      answer(TargetGoal.lean, wanted: above),
      isA<WantedAboveToday>(),
      reason: who,
    );
  }

  test('60 to 82 kg at 182 cm', () {
    for (final units in Units.values) {
      for (var tenths = 600; tenths <= 820; tenths++) {
        checkPerson(units, 182, tenths / 10);
      }
    }
  });

  test('90 to 260 lb at 5 ft 0 in to 6 ft 2 in', () {
    for (final units in Units.values) {
      for (var inches = 0; inches <= 14; inches += 2) {
        for (var pounds = 90; pounds <= 260; pounds++) {
          for (final tenths in [0, 0.4, 0.7]) {
            checkPerson(
              units,
              centimetresOfFeet(5, inches.toDouble()),
              kilogramsOfPounds(pounds + tenths.toDouble()),
            );
          }
        }
      }
    }
  });

  test('the lowest weight is no lower in pounds', () {
    for (var cm = 150; cm <= 200; cm++) {
      final lowest = weightAtBmi(TargetNumbers.lowestBmi, cm.toDouble());
      for (final units in Units.values) {
        final answer = suggestForLean(
          AboutYou(
            age: 30,
            heightCm: cm.toDouble(),
            formula: EnergyFormula.men,
            activity: DailyActivity.sitting,
          ),
          todayKg: lowest + 10,
          wantedKg: lowest - 0.001,
          training: Training.low,
          units: units,
        );
        expect(answer, isA<WeightTooLow>(), reason: '$cm cm, $units');
      }
    }
  });

  test('a weight is written as it was typed', () {
    final texts = inUnits[Units.us]!;
    expect(texts.bodyWeight(kilogramsOfPounds(143.25)), '143.25\u00a0lb');
  });
}
