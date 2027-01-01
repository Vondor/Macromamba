// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'target_harness.dart';
import 'week_harness.dart';

/// The pages of steps M5.6 to M5.8 in each state that looks different.
void main() {
  setUpAll(loadFont);

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        Future<void> check(WidgetTester tester, String page) =>
            expectPageFits(tester, page, text: text);

        testWidgets('setting a target fits 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = CookingTester(tester)
            ..now = () => DateTime(2026, 12, 31, 13);
          await app.start(size: smallScreen, text: text, language: language);
          final texts = app.texts;
          await app.openTarget();
          await check(tester, 'goal');
          await app.next();
          await check(tester, 'about you, empty');
          await app.next();
          await check(tester, 'missing');
          await app.aboutYou(
            age: '17',
            height: '168',
            isWoman: true,
            isPregnant: true,
          );
          await check(tester, 'about you');
          await app.next();
          await check(tester, 'too young');
          await app.systemBack();
          await app.type('34', into: app.field(0));
          await app.next();
          await check(tester, 'pregnant');
          await app.systemBack();
          await app.tapText(texts.no);
          await app.next();
          await check(tester, 'wish');
          await app.type('45', into: app.field(0));
          await app.show();
          await check(tester, 'too low');
          await app.tap(find.textContaining('53').last);
          await check(tester, 'result');
          await app.tapText(texts.whichStudies);
          await check(tester, 'sources');
          await app.systemBack();
          await app.tapText(texts.takeIt);
          await check(tester, 'day, empty');
          await app.tapText(texts.myTarget);
          await check(tester, 'goal with a target');
          await app.tapText(texts.removeTarget);
          await check(tester, 'remove');
          await app.systemBack();
          await app.tapText(texts.knowMyNumbers);
          await app.type('700', into: app.field(0));
          await check(tester, 'own numbers');
          await app.systemBack();
          for (final goal in TargetGoal.values.skip(1)) {
            await app.tapText(
              goal == TargetGoal.muscle ? texts.goalMuscle : texts.goalLean,
            );
            await app.next();
            await app.aboutYou(age: '80', height: '182', training: '3');
            await app.next();
            await app.type('110', into: app.field(0));
            if (goal == TargetGoal.lean) {
              await app.type('120', into: app.field(1));
              await app.show();
              await check(tester, 'refused');
              await app.type('80', into: app.field(1));
            }
            await check(tester, 'weights');
            await app.show();
            await check(tester, 'result ${goal.name}');
            await app.tapText(texts.changeNumbers);
            await check(tester, 'change ${goal.name}');
            await app.systemBack();
            await app.systemBack();
            await app.tapText(texts.changeIt);
            await check(tester, 'slim weight');
            await app.systemBack();
            await app.systemBack();
          }
        });

        testWidgets('days with a target fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = await startOnThursday(
            tester,
            size: smallScreen,
            text: text,
            language: language,
            prepare: (db) async {
              await eatInPictures(db);
              await DayStore(db).add(Eaten.number('Restaurant', 700), (
                day: '2026-12-31',
                time: '12:59',
              ));
              await targetFrom(
                db,
                '2026-12-22',
                targetOf(calories: exactly(1900)),
              );
              await targetFrom(
                db,
                '2026-12-30',
                targetOf(
                  goal: TargetGoal.muscle,
                  calories: (from: 3230, to: 3350),
                  protein: (from: 128, to: 176),
                  mealProtein: 50,
                  mealCalories: 600,
                ),
              );
            },
          );
          final texts = app.texts;
          await app.tapTab(texts.tabDay);
          await check(tester, 'today');
          await app.tapLabel(texts.dayBefore);
          await app.tapLabel(texts.dayBefore);
          await check(tester, 'earlier');
          await app.tapLabel(texts.weeks);
          await check(tester, 'week');
          await app.tapLabel(texts.weekBefore);
          await check(tester, 'week before');
          await app.systemBack();
          await app.tapTab(texts.tabMore);
          await check(tester, 'more');
          await app.tapTab(texts.tabRecipes);
          await app.tap(find.textContaining('Chicken with rice').first);
          await check(tester, 'recipe');
        });
      }
    }
  }
}
