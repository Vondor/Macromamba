// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// The rules for a suggested daily target, without words: the pages say what a
/// result or a refusal means. Everything here is an estimate and no medical
/// advice (docs/RESEARCH.md, D-049).
library;

import 'dart:math' as math;

import 'energy_need.dart';
import 'macro_split.dart';
import 'target_numbers.dart';
import 'weight_outlook.dart';

/// Something the app asks for.
enum BodyField {
  age,
  height,
  formula,
  activity,
  pregnancy,
  weightToday,
  weightWanted,
  training,
  slimWeight,
}

/// What all three goals ask. Nothing is what was not answered yet.
final class AboutYou {
  const AboutYou({
    this.age,
    this.heightCm,
    this.formula,
    this.activity,
    this.isPregnantOrBreastfeeding,
  });

  final int? age;
  final double? heightCm;
  final EnergyFormula? formula;
  final DailyActivity? activity;

  /// Only used for the answer and never stored. It must be answered if the
  /// [formula] is the one for women; a yes counts with both.
  final bool? isPregnantOrBreastfeeding;

  /// Why there can be no suggestion for any goal, or nothing if there can.
  /// Who is too young or pregnant learns it before anything else is asked.
  NoSuggestion? get refusal {
    final age = this.age;
    if (age != null && (age < 0 || age > TargetNumbers.oldestAge)) {
      return UnlikelyAnswer._(
        BodyField.age,
        TargetNumbers.adultAge.toDouble(),
        TargetNumbers.oldestAge.toDouble(),
      );
    }
    if (age != null && age < TargetNumbers.adultAge) return const TooYoung._();
    if (isPregnantOrBreastfeeding ?? false) {
      return const PregnantOrBreastfeeding._();
    }
    final missing = {
      if (age == null) BodyField.age,
      if (heightCm == null) BodyField.height,
      if (formula == null) BodyField.formula,
      if (activity == null) BodyField.activity,
      if (formula == EnergyFormula.women && isPregnantOrBreastfeeding == null)
        BodyField.pregnancy,
    };
    if (missing.isNotEmpty) return MissingAnswers._(missing);
    return _unlikely(
      BodyField.height,
      heightCm!,
      TargetNumbers.lowestHeight,
      TargetNumbers.highestHeight,
    );
  }

  EnergyNeed _needAt(double weightKg, [Training? training]) => EnergyNeed.of(
    formula: formula!,
    age: age!,
    heightCm: heightCm!,
    weightKg: weightKg,
    activity: activity!,
    training: training,
  );
}

/// The answer to somebody who wants a target.
sealed class TargetAnswer {
  const TargetAnswer();
}

/// No suggestion, and why. Own numbers are always possible.
sealed class NoSuggestion extends TargetAnswer {
  const NoSuggestion();
}

final class MissingAnswers extends NoSuggestion {
  const MissingAnswers._(this.fields);

  final Set<BodyField> fields;
}

/// Under 18.
final class TooYoung extends NoSuggestion {
  const TooYoung._();
}

final class PregnantOrBreastfeeding extends NoSuggestion {
  const PregnantOrBreastfeeding._();
}

/// Probably a slip. Something from [lowest] to [highest] is taken.
final class UnlikelyAnswer extends NoSuggestion {
  const UnlikelyAnswer._(this.field, this.lowest, this.highest);

  final BodyField field;
  final double lowest;
  final double highest;
}

/// [field], today's or the wanted weight, is below the normal range.
final class WeightTooLow extends NoSuggestion {
  const WeightTooLow._(this.field, this.rangeFromKg);

  final BodyField field;

  /// Where the normal range begins, not rounded.
  final double rangeFromKg;

  /// The lowest whole number that is taken. [rangeFromKg] rounded to the
  /// nearest would often be refused again.
  int get lowestTaken => (rangeFromKg - 1e-9).ceil();
}

/// Somebody who wants to lose fat wants to weigh more than today.
final class WantedAboveToday extends NoSuggestion {
  const WantedAboveToday._();
}

/// The formula gives less than what guidelines plan for adults.
final class TooFewCalories extends NoSuggestion {
  const TooFewCalories._(this.leastCalories);

  final double leastCalories;
}

enum TargetGoal {
  /// Reach a weight.
  weight,

  /// Build muscle.
  muscle,

  /// Lose fat, keep muscle.
  lean,
}

/// What makes a suggestion less certain than others.
enum TargetCaution {
  /// The formula was made from people of 19 to 78 years.
  ageOutsideFormula,

  /// The formula is less exact for people who train (Q-008).
  trainedPeople,

  /// With more body fat, muscle can also grow without eating more.
  surplusMaybeNotNeeded,

  /// Much less than somebody uses today.
  largeStep,
}

/// From [from] to [to], both included; the same twice if it is one number.
typedef TargetRange = ({int from, int to});

final class SuggestedTarget extends TargetAnswer {
  const SuggestedTarget._({
    required this.goal,
    required this.need,
    required this.calories,
    required this.cautions,
    this.protein,
    this.slimKg,
    this.outlook,
  });

  final TargetGoal goal;

  /// How the calories came about: today's need to build muscle, otherwise the
  /// one at the wanted weight.
  final EnergyNeed need;

  /// Per day, rounded as shown.
  final TargetRange calories;

  /// Grams per day, rounded as shown. Nothing if the goal has no target for it.
  final TargetRange? protein;

  /// What the protein was counted for.
  final int? slimKg;

  /// Only for [TargetGoal.weight], and only where a source says something.
  final WeightOutlook? outlook;

  final Set<TargetCaution> cautions;

  /// An example for the middle of both ranges.
  MacroSplit? get split => MacroSplit.of(
    calories: (calories.from + calories.to) / 2,
    proteinGrams: switch (protein) {
      final it? => (it.from + it.to) / 2,
      null => null,
    },
  );
}

/// Reach a weight: what a person of [wantedKg] uses in a day, without sport.
/// [todayKg] changes no number; with it there may be an outlook and a caution.
TargetAnswer suggestForWeight(
  AboutYou you, {
  required double? wantedKg,
  double? todayKg,
}) {
  final open = you.refusal ?? _missing({BodyField.weightWanted: wantedKg});
  if (open != null || wantedKg == null) return open!;
  final refusal =
      _unlikelyWeight(BodyField.weightWanted, wantedKg) ??
      (todayKg == null
          ? null
          : _unlikelyWeight(BodyField.weightToday, todayKg)) ??
      _tooLow(BodyField.weightWanted, wantedKg, you);
  if (refusal != null) return refusal;
  final need = you._needAt(wantedKg);
  final today = todayKg == null ? null : you._needAt(todayKg);
  return _tooFew(need, you) ??
      SuggestedTarget._(
        goal: TargetGoal.weight,
        need: need,
        calories: _one(_rounded(need.perDay, TargetNumbers.wishedCaloriesStep)),
        outlook: today == null
            ? null
            : WeightOutlook.of(
                todayKg: todayKg,
                wantedKg: wantedKg,
                heightCm: you.heightCm!,
                today: today,
                wanted: need,
              ),
        cautions: _cautions(you, need, today: today),
      );
}

/// Build muscle: what somebody uses today, and a little more.
TargetAnswer suggestForMuscle(
  AboutYou you, {
  required double? todayKg,
  required Training? training,
  double? slimKg,
}) {
  final open =
      you.refusal ??
      _missing({BodyField.weightToday: todayKg, BodyField.training: training});
  if (open != null || todayKg == null) return open!;
  final refusal =
      _unlikelyWeight(BodyField.weightToday, todayKg) ??
      _tooLow(BodyField.weightToday, todayKg, you) ??
      _unlikelySlim(slimKg, todayKg, you);
  if (refusal != null) return refusal;
  final need = you._needAt(todayKg, training);
  final slim = _slimOf(slimKg, todayKg, you);
  const step = TargetNumbers.trainingCaloriesStep;
  return _tooFew(need, you) ??
      SuggestedTarget._(
        goal: TargetGoal.muscle,
        need: need,
        calories: (
          from: _rounded(need.perDay + TargetNumbers.surplusFrom, step),
          to: _rounded(need.perDay + TargetNumbers.surplusTo, step),
        ),
        protein: (
          from: _rounded(slim * TargetNumbers.proteinFrom, 1),
          to: _rounded(slim * TargetNumbers.proteinTo, 1),
        ),
        slimKg: slim,
        cautions: {
          ..._cautions(you, need, training: training),
          if (todayKg.round() > slim) TargetCaution.surplusMaybeNotNeeded,
        },
      );
}

/// Lose fat and keep muscle: what a person of [wantedKg] uses who trains as
/// much, with more protein.
TargetAnswer suggestForLean(
  AboutYou you, {
  required double? todayKg,
  required double? wantedKg,
  required Training? training,
  double? slimKg,
}) {
  final open =
      you.refusal ??
      _missing({
        BodyField.weightToday: todayKg,
        BodyField.weightWanted: wantedKg,
        BodyField.training: training,
      });
  if (open != null || todayKg == null || wantedKg == null) return open!;
  final refusal =
      _unlikelyWeight(BodyField.weightToday, todayKg) ??
      _unlikelyWeight(BodyField.weightWanted, wantedKg) ??
      _tooLow(BodyField.weightToday, todayKg, you) ??
      _tooLow(BodyField.weightWanted, wantedKg, you) ??
      (wantedKg > todayKg ? const WantedAboveToday._() : null) ??
      _unlikelySlim(slimKg, todayKg, you);
  if (refusal != null) return refusal;
  final need = you._needAt(wantedKg, training);
  final slim = _slimOf(slimKg, todayKg, you);
  return _tooFew(need, you) ??
      SuggestedTarget._(
        goal: TargetGoal.lean,
        need: need,
        calories: _one(
          _rounded(need.perDay, TargetNumbers.trainingCaloriesStep),
        ),
        protein: _one(_rounded(slim * TargetNumbers.proteinTo, 1)),
        slimKg: slim,
        cautions: _cautions(
          you,
          need,
          training: training,
          today: you._needAt(todayKg, training),
        ),
      );
}

/// The slim weight that the app suggests, in whole kg because it is shown and
/// used the same: today's weight, but at most the top of the normal range for
/// the height. It cannot tell muscle from fat, so people can change it.
int suggestedSlimWeight({required double todayKg, required double heightCm}) =>
    math.min(
      _rounded(todayKg, 1),
      _rounded(weightAtBmi(TargetNumbers.slimBmi, heightCm), 1),
    );

int _slimOf(double? chosen, double todayKg, AboutYou you) => chosen == null
    ? suggestedSlimWeight(todayKg: todayKg, heightCm: you.heightCm!)
    : _rounded(chosen, 1);

NoSuggestion? _missing(Map<BodyField, Object?> answers) {
  final fields = {
    for (final MapEntry(:key, :value) in answers.entries)
      if (value == null) key,
  };
  return fields.isEmpty ? null : MissingAnswers._(fields);
}

/// Written so that a number that is none is refused too.
NoSuggestion? _unlikely(
  BodyField field,
  double value,
  double lowest,
  double highest,
) => value >= lowest && value <= highest
    ? null
    : UnlikelyAnswer._(field, lowest, highest);

NoSuggestion? _unlikelyWeight(BodyField field, double weightKg) => _unlikely(
  field,
  weightKg,
  TargetNumbers.lowestWeight,
  TargetNumbers.highestWeight,
);

/// Nobody weighs less today than when slim, and a slim weight is not below the
/// normal range. What the app suggests itself is always taken.
NoSuggestion? _unlikelySlim(double? slimKg, double todayKg, AboutYou you) {
  if (slimKg == null) return null;
  final height = you.heightCm!;
  final suggested = suggestedSlimWeight(todayKg: todayKg, heightCm: height);
  final lowest = weightAtBmi(TargetNumbers.lowestBmi, height);
  return _unlikely(
    BodyField.slimWeight,
    slimKg,
    math.min(lowest.ceilToDouble(), suggested.toDouble()),
    math.max(todayKg, suggested.toDouble()),
  );
}

NoSuggestion? _tooLow(BodyField field, double weightKg, AboutYou you) =>
    isBelowBmi(weightKg, you.heightCm!, TargetNumbers.lowestBmi)
    ? WeightTooLow._(field, weightAtBmi(TargetNumbers.lowestBmi, you.heightCm!))
    : null;

/// Compared before rounding. Both limits are whole hundreds, so rounding never
/// leads below them.
NoSuggestion? _tooFew(EnergyNeed need, AboutYou you) {
  final least = switch (you.formula!) {
    EnergyFormula.women => TargetNumbers.leastCaloriesWomen,
    EnergyFormula.men => TargetNumbers.leastCaloriesMen,
  };
  return need.perDay < least - 1e-9 ? TooFewCalories._(least) : null;
}

Set<TargetCaution> _cautions(
  AboutYou you,
  EnergyNeed target, {
  EnergyNeed? today,
  Training? training,
}) => {
  if (you.age! < TargetNumbers.formulaFromAge ||
      you.age! > TargetNumbers.formulaToAge)
    TargetCaution.ageOutsideFormula,
  if (training != null) TargetCaution.trainedPeople,
  if (today != null &&
      today.perDay - target.perDay > TargetNumbers.largeGap + 1e-9)
    TargetCaution.largeStep,
};

TargetRange _one(int value) => (from: value, to: value);

/// To the nearest [step], a half upwards also if binary numbers put it a
/// little below.
int _rounded(double value, int step) => ((value + 1e-9) / step).round() * step;
