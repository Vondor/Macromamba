// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/own_numbers.dart';
import 'package:macromamba/domain/target_sources.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

void main() {
  const range = (from: 3230.0, to: 3350.0);
  TargetComparison compare(Amount eaten, [TargetAmount target = range]) =>
      TargetComparison(eaten, Nutrient.calories, target);

  test('the difference is that of the numbers on the screen', () {
    final all = {
      for (final it in [3000.0, 3230.0, 3300.0, 3350.0, 3350.4, 3400.0])
        it: compare(Amount.known(it)),
    };
    expect(
      [for (final it in all.values) (it.place, it.difference)],
      [
        (TargetPlace.below, 230),
        (TargetPlace.within, 0),
        (TargetPlace.within, 0),
        (TargetPlace.within, 0),
        (TargetPlace.within, 0),
        (TargetPlace.over, 50),
      ],
    );
  });

  test('what is not known is never below or 0', () {
    final some = compare(Amount.atLeast(3000));
    expect((some.place, some.isAtLeast), (TargetPlace.unknown, true));
    final more = compare(Amount.atLeast(3400));
    expect((more.place, more.isAtLeast), (TargetPlace.over, true));
    final none = compare(const Amount.unknown());
    expect((none.place, none.isKnown), (TargetPlace.unknown, false));
  });

  test('an own number for one of two leaves the range of the other', () {
    const before = DailyTarget(
      goal: TargetGoal.muscle,
      calories: range,
      protein: (from: 128, to: 176),
    );
    final same = DailyTarget.own(
      const OwnNumbers(calories: 3230, proteinGrams: 128, mealProteinGrams: 50),
      before: before,
    );
    expect((same.calories, same.isOwn, same.mealProtein), (range, false, 50.0));
    final other = DailyTarget.own(
      const OwnNumbers(calories: 3000, proteinGrams: 128),
      before: before,
    );
    expect(other.calories, (from: 3000.0, to: 3000.0));
    expect((other.protein, other.isOwn), ((from: 128.0, to: 176.0), true));
  });

  test('the page of the sources names those of docs/RESEARCH.md', () {
    final text = File('docs/RESEARCH.md').readAsStringSync();
    final page = File('lib/screens/target_result_pages.dart')
        .readAsStringSync();
    final names = File('lib/domain/target_sources.dart').readAsStringSync();
    for (final it in TargetSources.all) {
      expect(text, contains('($it)'));
      final name = RegExp("static const (\\w+) =\\s+'${RegExp.escape(it)}'")
          .firstMatch(names)![1];
      expect(page, contains('TargetSources.$name'));
    }
  });
}
