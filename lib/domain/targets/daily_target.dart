// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../nutrition/amount.dart';
import '../nutrition/nutrient.dart';
import '../nutrition/rounding.dart';
import 'energy_need.dart';
import 'own_numbers.dart';
import 'target_suggestion.dart';

/// From [from] to [to], both included; the same twice if it is one number.
typedef TargetAmount = ({double from, double to});

/// What somebody wants to eat per day and per meal, as it is stored. What is
/// null has no target, and nothing is shown for it.
final class DailyTarget {
  const DailyTarget({
    required this.goal,
    this.isOwn = false,
    this.calories,
    this.protein,
    this.mealCalories,
    this.mealProtein,
  });

  /// Of a suggestion that somebody takes. What they want [perMeal] stays.
  factory DailyTarget.suggested(SuggestedTarget it, {DailyTarget? perMeal}) =>
      DailyTarget(
        goal: it.goal,
        calories: _amount(it.calories),
        protein: switch (it.protein) {
          final protein? => _amount(protein),
          null => null,
        },
        mealCalories: perMeal?.mealCalories,
        mealProtein: perMeal?.mealProtein,
      );

  /// Of what somebody typed. A field that still has the first number of a range
  /// [before] was not touched, so the range stays.
  factory DailyTarget.own(OwnNumbers it, {DailyTarget? before}) {
    TargetAmount? amount(double? typed, TargetAmount? was) => typed == null
        ? null
        : typed == was?.from
        ? was
        : (from: typed, to: typed);
    final calories = amount(it.calories, before?.calories);
    final protein = amount(it.proteinGrams, before?.protein);
    final isAsBefore =
        before != null &&
        calories == before.calories &&
        protein == before.protein;
    return DailyTarget(
      goal: before?.goal ?? TargetGoal.weight,
      isOwn: !isAsBefore || before.isOwn,
      calories: calories,
      protein: protein,
      mealCalories: it.mealCalories,
      mealProtein: it.mealProteinGrams,
    );
  }

  static TargetAmount _amount(TargetRange it) =>
      (from: it.from.toDouble(), to: it.to.toDouble());

  /// For own numbers the one they came from, or the first of them. It only
  /// decides what is shown first.
  final TargetGoal goal;
  final bool isOwn;

  /// Per day.
  final TargetAmount? calories;
  final TargetAmount? protein;
  final double? mealCalories;
  final double? mealProtein;

  bool get hasDay => calories != null || protein != null;
  bool get hasMeal => mealCalories != null || mealProtein != null;

  /// Whoever trains looks at the protein first.
  bool get isProteinFirst => goal != TargetGoal.weight && protein != null;
}

/// What somebody said about themselves, for the next time a target is
/// calculated. Whether they are pregnant is not in it.
final class BodyData {
  const BodyData({
    this.age,
    this.formula,
    this.heightCm,
    this.weightKg,
    this.wantedKg,
    this.slimKg,
    this.activity,
    this.training,
  });

  final int? age;
  final EnergyFormula? formula;
  final double? heightCm;

  /// On the day it was typed.
  final double? weightKg;
  final double? wantedKg;

  /// Only if it is not the one that the app suggests.
  final double? slimKg;
  final DailyActivity? activity;
  final Training? training;

  bool get isEmpty =>
      age == null &&
      formula == null &&
      heightCm == null &&
      weightKg == null &&
      wantedKg == null &&
      slimKg == null &&
      activity == null &&
      training == null;
}

/// How something eaten lies to a target. It says where, never whether that is
/// good.
enum TargetPlace {
  below,

  /// Between both numbers of the range, or exactly the one number.
  within,
  over,

  /// Something in it has no value, so nobody knows.
  unknown,
}

/// What was eaten beside a target, both as the page shows them, so that the
/// difference is the one that somebody would calculate from what is there.
final class TargetComparison {
  factory TargetComparison(
    Amount eaten,
    Nutrient nutrient,
    TargetAmount target,
  ) {
    final from = target.from.round(), to = target.to.round();
    final (known, isAtLeast) = switch (roundForDisplay(
      eaten,
      nutrient,
      ShownFor.serving,
    )) {
      ShownNumber(:final value, :final atLeast) => (value.round(), atLeast),
      ShownTraces() => (0, false),
      ShownUnknown() => (null, true),
    };
    final place = switch (known) {
      final known? when known > to => TargetPlace.over,
      _ when isAtLeast => TargetPlace.unknown,
      final known? when known < from => TargetPlace.below,
      null => TargetPlace.unknown,
      _ => TargetPlace.within,
    };
    return TargetComparison._(
      place: place,
      difference: switch (place) {
        TargetPlace.over => known! - to,
        TargetPlace.below => from - known!,
        _ => 0,
      },
      isAtLeast: isAtLeast,
      share: known == null || from == 0 ? 0 : known / from,
      isKnown: known != null,
    );
  }

  const TargetComparison._({
    required this.place,
    required this.difference,
    required this.isAtLeast,
    required this.share,
    required this.isKnown,
  });

  final TargetPlace place;

  /// How far it is from the range, 0 inside of it.
  final int difference;

  /// Whether there may be more. The [difference] is then at least so much.
  final bool isAtLeast;

  /// Of the first number of the target; more than 1 above it.
  final double share;

  /// Whether anything is known.
  final bool isKnown;
}
