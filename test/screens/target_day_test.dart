// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';
import 'package:macromamba/widgets/calorie_bars.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'target_harness.dart';
import 'week_harness.dart';

const _today = '2026-12-31';

void main() {
  setUpAll(loadFont);

  /// Today has 238 and 628 kcal, 23 and 37 g of protein, and [more].
  Future<CookingTester> start(
    WidgetTester tester,
    DailyTarget target, {
    Future<void> Function(AppDatabase db)? more,
  }) async {
    final app = await startOnThursday(
      tester,
      prepare: (db) async {
        await targetFrom(db, _today, target);
        await more?.call(db);
      },
    );
    await app.tapTab('My day');
    return app;
  }

  Future<void> eat(AppDatabase db, num calories, num protein) =>
      eatFood(db, 'More', dish(calories, 0, 0, protein), _today, '12:59');

  testWidgets('over the target, in the words and colour of any other day', (
    tester,
  ) async {
    await start(
      tester,
      targetOf(calories: exactly(1900)),
      more: (db) => DayStore(db)
          .add(Eaten.number('Restaurant', 1224), (day: _today, time: '19:00')),
    );
    expect(find.text('2,090'), findsOneWidget);
    expect(find.text('of 1,900\u00a0kcal'), findsOneWidget);
    expect(find.text('190\u00a0kcal over your target'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        '2,090 kcal of 1,900\u00a0kcal, 190\u00a0kcal over your target',
      ),
      findsOneWidget,
    );
  });

  for (final (eaten, words) in const [
    (3000, '230\u00a0kcal below your target'),
    (3300, 'Within your target'),
    (3400, '50\u00a0kcal over your target'),
  ]) {
    testWidgets('$eaten of 3,230 to 3,350', (tester) async {
      await start(
        tester,
        targetOf(goal: TargetGoal.muscle, calories: (from: 3230, to: 3350)),
        more: (db) => eat(db, eaten - 866, 0),
      );
      expect(find.text(words), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('3,230.to.3,350')), findsWidgets);
    });
  }

  testWidgets('protein to go, and "at least" with a number only', (
    tester,
  ) async {
    final target = targetOf(
      goal: TargetGoal.lean,
      calories: exactly(2870),
      protein: exactly(183),
    );
    final app = await start(tester, target, more: (db) => eat(db, 500, 44));
    expect(find.text('Still 79\u00a0g protein to go'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp('104.g protein of 183')),
      findsOneWidget,
    );
    expect(
      tester.getTopLeft(find.textContaining('of 183')).dy,
      lessThan(tester.getTopLeft(find.textContaining('of 2,870')).dy),
    );
    await tester.runAsync(
      () => DayStore(app.store.real)
          .add(Eaten.number('Restaurant', 700), (day: _today, time: '19:00')),
    );
    await app.restart();
    await app.tapTab('My day');
    expect(find.textContaining(RegExp('At.least.104')), findsOneWidget);
    expect(find.textContaining('to go'), findsNothing);
    expect(find.textContaining('There may be more'), findsOneWidget);
  });

  testWidgets('each day has the target that was valid then', (tester) async {
    final app = await startOnThursday(
      tester,
      prepare: (db) async {
        await eatInPictures(db);
        await targetFrom(db, '2026-12-22', targetOf(calories: exactly(2000)));
        await targetFrom(db, '2026-12-30', targetOf(calories: exactly(1800)));
        await targetFrom(db, _today, null);
      },
    );
    await app.tapTab('My day');
    expect(find.textContaining('your target'), findsNothing);
    await app.tapLabel('The day before');
    expect(find.text('of 1,800\u00a0kcal'), findsOneWidget);
    await app.tapLabel('The day before');
    expect(find.text('of 2,000\u00a0kcal'), findsOneWidget);
    expect(find.text('205\u00a0kcal over your target'), findsOneWidget);

    await app.tapLabel('Weeks');
    List<double?> lines() => [
      for (final it
          in tester.widget<WeekColumns>(find.byType(WeekColumns)).days)
        it.target?.from,
    ];
    expect(lines(), [2000, 2000, 1800, null, null, null, null]);
    expect(find.textContaining('Your target: 2,000'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('target 1,800')), findsOneWidget);
    await app.tapLabel('The week before');
    expect(lines(), [null, 2000, 2000, 2000, 2000, 2000, 2000]);
  });

  testWidgets('a target per meal stands on the meal and on the recipe', (
    tester,
  ) async {
    final app = await start(tester, targetOf(mealProtein: 50));
    expect(find.textContaining('of 50'), findsNothing);
    expect(find.text('per meal'), findsNothing);
    await app.tapTab('Recipes');
    await app.tap(find.textContaining('Chicken with rice').first);
    expect(find.text('Target per meal: 50\u00a0g protein'), findsOneWidget);
    expect(find.text('43\u00a0g protein of 50\u00a0g'), findsOneWidget);
    await app.tapText('Change');
    expect(find.text('43\u00a0g protein of 50\u00a0g'), findsOneWidget);
  });
}
