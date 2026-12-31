// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/calorie_bars.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'week_harness.dart';

/// Step M5.10 of docs/BUILD_PLAN.md, in the whole app and by hand.
void main() {
  setUpAll(loadFont);

  const before = 'The week before', after = 'The week after';

  Future<CookingTester> weeks(
    WidgetTester tester, {
    DateTime Function()? now,
    Size size = pictureScreen,
    double text = 1,
    Future<void> Function(AppDatabase db) prepare = eatInPictures,
  }) async {
    final app = await startOnThursday(
      tester,
      now: now,
      size: size,
      text: text,
      prepare: prepare,
    );
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    return app;
  }

  Finder label(Pattern label) => find.bySemanticsLabel(label);
  String title(WidgetTester tester) => tester
      .widget<AppPage>(
        find.descendant(
          of: find.byType(DayPage),
          matching: find.byType(AppPage),
        ),
      )
      .title!;

  testWidgets('the average of last week is one tap from My day, and its days '
      'two', (tester) async {
    final app = await startOnThursday(tester, prepare: eatInPictures);
    app.taps = 0;
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    expect(app.taps, 2);
    expect(label('On average per day 1,964 kcal'), findsOneWidget);
    expect(find.text('Over 3 days, without today'), findsOneWidget);
    expect(find.text('Today isn’t over yet, so it doesn’t count.'), findsOne);
    expect(
      label('21\u00a0–\u00a027\u00a0Dec, 2,201 kcal per day, Over 5 days'),
      findsOneWidget,
    );
    await app.tapLabel(before);
    expect(app.taps, 3);
    expect(label('On average per day 2,201 kcal'), findsOneWidget);
    expect(find.text('Over 5 of 7 days'), findsOneWidget);
  });

  testWidgets('each day is read out with its calories and its state', (
    tester,
  ) async {
    final app = await weeks(tester);
    // What is over, today, and nothing at all for a day to come.
    expect(label('Tuesday, 29 December, 2,205 kcal'), findsOneWidget);
    expect(label('Today, 866 kcal so far'), findsOneWidget);
    expect(label(RegExp('January')), findsNothing);
    await app.tapLabel(before);
    for (final (day, state) in const [
      ('Monday, 21', '1,905 kcal'),
      ('Tuesday, 22', 'at least 2,310\u00a0kcal'),
      ('Friday, 25', '2,960 kcal'),
      ('Saturday, 26', 'nothing logged'),
    ]) {
      expect(label('$day December, $state'), findsOneWidget);
    }
    expect(
      find.descendant(of: find.byType(WeekColumns), matching: find.text('–')),
      findsOneWidget,
    );
    expect(find.text('0'), findsNothing);
    expect(find.text('Sat: nothing logged.'), findsOneWidget);
    expect(find.textContaining('Tue: something has no calories'), findsOne);
    expect(find.textContaining('leaves this day out'), findsOneWidget);
  });

  testWidgets('a day of which nothing is known has a question mark and is '
      'never 0', (tester) async {
    final app = await weeks(
      tester,
      prepare: (db) async {
        await eatFood(db, 'Mystery jam', dish(null), '2026-12-22', '09:00');
        await eatFood(db, 'Mystery jam', dish(null), '2026-12-31', '09:00');
      },
    );
    // Something is known of today, and something is not.
    expect(label('Today, at least 866\u00a0kcal so far'), findsOneWidget);
    await app.tapLabel(before);
    expect(find.text('?'), findsOneWidget);
    expect(label('Tuesday, 22 December, calories unknown'), findsOneWidget);
    // The lasagne of Saturday is the only complete day.
    expect(label('On average per day 640 kcal'), findsOneWidget);
    expect(find.text('Over 1 of 7 days'), findsOneWidget);
  });

  testWidgets('if no day is complete, the average is "at least"', (
    tester,
  ) async {
    final app = await weeks(
      tester,
      prepare: (db) =>
          eatFood(db, 'Mystery jam', dish(null), '2026-12-26', '09:00'),
    );
    expect(
      label(RegExp('at least 640\u00a0kcal per day, Over 1 day')),
      findsOneWidget,
    );
    await app.tapLabel(before);
    expect(label('On average per day at least 640\u00a0kcal'), findsOneWidget);
    expect(
      find.text('Sat: something has no calories, so there may be more.'),
      findsOneWidget,
    );
  });

  testWidgets('a meal with calories alone leaves its day out of carbs, fat and '
      'protein, and the page says so', (tester) async {
    final app = await weeks(
      tester,
      prepare: (db) async {
        await eatInPictures(db);
        await DayStore(db).add(Eaten.number('Restaurant', 700), (
          day: '2026-12-29',
          time: '19:00',
        ));
      },
    );
    // (1820 + 2905 + 1867) / 3
    expect(label('On average per day 2,197 kcal'), findsOneWidget);
    expect(
      find.text(
        'Carbs, Fat, Protein: over 2 days. Not every value is known for: Tue.',
      ),
      findsOneWidget,
    );
    await app.tapLabel(before);
    // The same day is left out of all of them, which is said already.
    expect(find.textContaining('Not every value'), findsNothing);
  });

  testWidgets('today changes its outline and not the average; after midnight '
      'it counts', (tester) async {
    var clock = DateTime(2026, 12, 31, 13);
    final app = await weeks(tester, now: () => clock);
    await app.systemBack();
    await app.tapText('I ate something');
    await app.tapLabel('Potato soup: again');
    await app.tapLabel('Weeks');
    expect(label('On average per day 1,964 kcal'), findsOneWidget);
    expect(label('Today, 1,331 kcal so far'), findsOneWidget);

    // With the page open.
    clock = DateTime(2027, 1, 1, 0, 0, 5);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await app.finish();
    // (1820 + 2205 + 1867 + 1331) / 4
    expect(label('On average per day 1,806 kcal'), findsOneWidget);
    expect(find.text('Over 4 days, without today'), findsOneWidget);
    expect(label('Thursday, 31 December, 1,331 kcal'), findsOneWidget);
    expect(label('Today, nothing logged'), findsOneWidget);
    expect(find.textContaining('Today isn’t over'), findsNothing);
  });

  testWidgets('a tap on a day opens it, and the way back leads to its week', (
    tester,
  ) async {
    final app = await weeks(tester);
    await app.tapLabel(before);
    app.taps = 0;
    await app.tapLabel('Wednesday, 23 December, 2,020 kcal');
    expect(app.taps, 1);
    expect(title(tester), 'Wednesday');
    expect(find.text('2,020'), findsOneWidget);
    // Also from the day before that.
    await app.tapLabel('The day before');
    await app.systemBack();
    expect(find.text('Last week'), findsOneWidget);
    expect(label('On average per day 2,201 kcal'), findsOneWidget);
    await app.systemBack();
    expect(title(tester), 'Tuesday');
    await app.systemBack();
    expect(title(tester), 'Today');
    await app.systemBack();
    expect(find.byType(DayPage), findsNothing);
  });

  testWidgets('today opened from its bar leads back too, and the tab ends it', (
    tester,
  ) async {
    final app = await weeks(tester);
    await app.tapLabel('Today, 866 kcal so far');
    expect(title(tester), 'Today');
    await app.systemBack();
    expect(find.text('This week'), findsOneWidget);
    await app.tapLabel('Today, 866 kcal so far');
    await app.tapTab('My day');
    await app.systemBack();
    expect(find.text('This week'), findsNothing);
    expect(find.byType(DayPage), findsNothing);
  });

  testWidgets('something added to a day found through its gap counts at once', (
    tester,
  ) async {
    final app = await weeks(tester);
    await app.tapLabel(before);
    app.taps = 0;
    await app.tapLabel('Saturday, 26 December, nothing logged');
    expect(find.text('Nothing logged'), findsOneWidget);
    await app.tapText('Add to this day');
    await app.tapLabel('Potato soup: again');
    expect(app.taps, 3);
    await app.systemBack();
    // (11,005 + 465) / 6
    expect(label('On average per day 1,912 kcal'), findsOneWidget);
    expect(find.text('Over 6 of 7 days'), findsOneWidget);
  });

  testWidgets('the weeks before: a tap shows one at the top, and more come', (
    tester,
  ) async {
    final app = await weeks(tester);
    final gap = '23\u00a0–\u00a029\u00a0Nov';
    expect(label('$gap, Nothing logged'), findsOneWidget);
    await app.tapText('Show more');
    // To the first one in which something was logged, and no further.
    expect(label(RegExp('12\u00a0–\u00a018\u00a0Oct, 2,020 kcal')), findsOne);
    expect(find.text('Show more'), findsNothing);
    await app.tap(label('$gap, Nothing logged'));
    expect(find.text(gap), findsOneWidget);
    expect(find.text('5 weeks ago'), findsOneWidget);
    expect(find.text('Nothing logged'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text(gap)).dy,
      lessThan(pictureScreen.height / 3),
      reason: 'the page is at its top again',
    );
    for (var i = 0; i < 6; i++) {
      await app.tapLabel(before);
    }
    expect(find.text('11 weeks ago'), findsOneWidget);
    expect(
      tester.getSemantics(label(before)),
      isSemantics(isEnabled: false, hasTapAction: false),
    );
  });

  testWidgets('the arrows stay under the finger, also for quick taps', (
    tester,
  ) async {
    final app = await weeks(tester);
    final place = tester.getCenter(label(before));
    for (var i = 0; i < 4; i++) {
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 120));
    }
    await app.finish();
    expect(find.text('4 weeks ago'), findsOneWidget);
    expect(tester.getCenter(label(before)), place);
    expect(tester.getSemantics(label(after)), isSemantics(hasTapAction: true));
  });

  testWidgets('the second of two quick taps on a week does nothing', (
    tester,
  ) async {
    final app = await weeks(tester);
    final row = label(RegExp('2,201 kcal per day'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 500));
    final place = tester.getCenter(row);
    await tester.tapAt(place);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(place);
    await app.finish();
    expect(find.text('Last week'), findsOneWidget);
  });

  testWidgets('the first day: its outline, and the average comes tomorrow', (
    tester,
  ) async {
    final app = CookingTester(tester)..now = () => DateTime(2026, 12, 31, 13);
    await app.start();
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    expect(find.text('Nothing logged yet'), findsOneWidget);
    expect(find.textContaining('You don’t have to log anything'), findsOne);
    expect(find.byType(WeekColumns), findsNothing);
    expect(find.textContaining('0'), findsNothing);
    await app.tapText('Go to today');
    expect(title(tester), 'Today');

    await tester.runAsync(
      () => eatFood(app.store.real, 'Soup', dish(400), '2026-12-31', '12:00'),
    );
    await app.tapLabel('Weeks');
    expect(find.text('The average comes tomorrow'), findsOneWidget);
    expect(label('Today, 400 kcal so far'), findsOneWidget);
    expect(find.text('The weeks before'), findsNothing);
  });

  testWidgets('if it can’t be read, the page says so and shows no number', (
    tester,
  ) async {
    final app = await startOnThursday(tester, prepare: eatInPictures);
    await app.tapTab('My day');
    app.store.unreadable = 'day_entry';
    await app.tapLabel('Weeks');
    expect(find.textContaining('We can’t read your weeks'), findsOneWidget);
    expect(find.textContaining('kcal'), findsNothing);
    expect(find.text('Nothing logged yet'), findsNothing);
    app.store
      ..unreadable = null
      ..brokenDay = '2026-12-23';
    await app.tapText('Try again');
    expect(label('On average per day 1,964 kcal'), findsOneWidget);
    expect(
      label('21\u00a0–\u00a027\u00a0Dec, can’t be read right now'),
      findsOneWidget,
    );
    await app.tapLabel(before);
    expect(find.text('No average'), findsOneWidget);
    expect(find.textContaining('Wed: we can’t read this'), findsOneWidget);
    expect(
      label('Wednesday, 23 December, can’t be read right now'),
      findsOneWidget,
    );
    expect(label('Monday, 21 December, 1,905 kcal'), findsOneWidget);
    app.store.brokenDay = null;
    await app.tapText('Try again');
    expect(label('On average per day 2,201 kcal'), findsOneWidget);
  });

  testWidgets('weeks begin on Monday and have the year where it was another', (
    tester,
  ) async {
    await weeks(tester, now: () => DateTime(2027, 1, 10, 13));
    // Sunday, the last day of the second week.
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('4\u00a0–\u00a010\u00a0Jan'), findsOneWidget);
    expect(find.text('28\u00a0Dec\u00a0–\u00a03\u00a0Jan'), findsOneWidget);
    expect(find.text('21\u00a0–\u00a027\u00a0Dec\u00a02026'), findsOneWidget);
  });

  testWidgets('a year with 20 entries a day opens within a second', (
    tester,
  ) async {
    final app = await startOnThursday(
      tester,
      prepare: (db) => fillDays(db, 365, 20),
    );
    // The time that the app needs, without the pauses of the test.
    Future<void> isQuick(String what, Finder tapped, Finder shown) async {
      await tester.pump(const Duration(milliseconds: 500));
      await tester.ensureVisible(tapped);
      await tester.pumpAndSettle();
      final watch = Stopwatch()..start();
      await tester.tap(tapped);
      while (shown.evaluate().isEmpty) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump(const Duration(milliseconds: 16));
        if (watch.elapsedMilliseconds > 5000) break;
      }
      expect(watch.elapsedMilliseconds, lessThan(1000), reason: what);
      await app.finish();
    }

    await isQuick(
      'My day',
      find.text('My\u00a0day').last,
      find.text('Eaten so far'),
    );
    await isQuick('Weeks', label('Weeks'), find.text('The weeks before'));
    await isQuick(
      'the month',
      label('Go to a day'),
      label(RegExp('something is logged')),
    );
  });

  testWidgets('a column for each day at 360 dp, a row for each at 320', (
    tester,
  ) async {
    final app = await weeks(tester, size: const Size(360, 640));
    await app.tapLabel(before);
    expect(find.byType(WeekColumns), findsOneWidget);
    await expectPageFits(tester, 'weeks at 360', text: 1);
    await app.restart(size: smallScreen);
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    expect(find.byType(WeekRows), findsOneWidget);
    // A day to come has no row.
    expect(find.textContaining('Fri, 1'), findsNothing);
  });

  testWidgets('a food whose calories are "at least" and whose fat is known '
      'opens the page, alone and beside complete days', (tester) async {
    final avocado = Nutrients({
      Nutrient.calories: Amount.atLeast(132),
      Nutrient.protein: Amount.known(1.4),
      Nutrient.fat: Amount.known(12.5),
      Nutrient.carbohydrates: Amount.atLeast(1.4),
    });
    final app = await startOnThursday(
      tester,
      prepare: (db) async {
        // The only day of its week.
        await eatFood(db, 'Avocado', avocado, '2026-12-15', '09:00');
        await eatFood(db, 'Avocado', avocado, '2026-12-22', '09:00');
        await eatFood(
          db,
          'Bread',
          dish(1000, 100, 10, 20),
          '2026-12-23',
          '09:00',
        );
      },
    );
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    await app.tapLabel(before);
    // Calories of Wednesday and Saturday, fat of Tuesday too.
    expect(label('On average per day 820 kcal'), findsOneWidget);
    expect(find.text('Fat, Protein: over 3 days.'), findsOneWidget);
    await app.tapLabel(before);
    expect(label('On average per day at least 132\u00a0kcal'), findsOneWidget);
    expect(find.textContaining('Protein: over'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a week before the first entry says that nothing is logged', (
    tester,
  ) async {
    final app = await startOnThursday(tester);
    await app.tapTab('My day');
    await app.tapLabel('Weeks');
    await app.tapLabel('Go to a day');
    await app.tapLabel('Thursday, 10 December, nothing logged');
    await app.systemBack();
    expect(find.text('3 weeks ago'), findsOneWidget);
    expect(find.text('Nothing logged'), findsOneWidget);
    expect(label('Thursday, 10 December, nothing logged'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await app.tapLabel(after);
    }
    expect(label('On average per day 640 kcal'), findsOneWidget);
  });

  testWidgets('a clock that is put back while the page is open leads to this '
      'week', (tester) async {
    var clock = DateTime(2026, 12, 31, 13);
    final app = await weeks(tester, now: () => clock);
    clock = DateTime(2026, 12, 20, 13);
    await tester.pump(const Duration(minutes: 2));
    await app.finish();
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('14\u00a0–\u00a020\u00a0Dec'), findsOneWidget);
    expect(find.textContaining('weeks ago'), findsNothing);
  });

  group('what was logged while the clock was ahead', () {
    Future<CookingTester> ahead(WidgetTester tester, List<String> days) async {
      final app = CookingTester(tester)..now = () => DateTime(2026, 12, 29, 13);
      await app.start();
      await tester.runAsync(() async {
        for (final day in days) {
          await eatFood(app.store.real, 'Bread', dish(200), day, '09:00');
        }
      });
      await app.restart();
      await app.tapTab('My day');
      await app.tapLabel('Weeks');
      return app;
    }

    testWidgets('can be opened and moved to today, a year too', (tester) async {
      final app = await ahead(tester, ['2027-12-28']);
      expect(find.text('Nothing logged yet'), findsOneWidget);
      expect(find.textContaining('clock was probably ahead'), findsOneWidget);
      await app.tapText('Tuesday, 28 December 2027');
      expect(title(tester), 'Tuesday');
      expect(find.text('28 December 2027'), findsOneWidget);
      expect(find.textContaining('This day is still to come'), findsOneWidget);
      // Nothing more is logged there.
      expect(find.text('Add to this day'), findsNothing);
      app.taps = 0;
      await app.tapText('Bread');
      await app.tapText('When');
      await app.tapText('Take 09:00');
      await app.tapText('Save');
      expect(app.taps, 4);
      expect(find.text('Moved: Bread (Today)'), findsOneWidget);
      expect(find.text('Nothing logged'), findsOneWidget);
      expect(find.textContaining('Forgot something'), findsNothing);
      await app.systemBack();
      expect(find.textContaining('clock was probably'), findsNothing);
      expect(label('Today, 200 kcal so far'), findsOneWidget);
    });

    testWidgets('can be removed, and never counts', (tester) async {
      final app = await ahead(tester, ['2026-12-28', '2026-12-30']);
      expect(label('On average per day 200 kcal'), findsOneWidget);
      expect(find.text('Over 1 day, without today'), findsOneWidget);
      expect(find.byType(WeekColumns), findsOneWidget);
      expect(label('Today, nothing logged'), findsOneWidget);
      // The month leads there too: a dot is never without a way.
      await app.tapLabel('Go to a day');
      await app.tapLabel('Wednesday, 30 December, something is logged');
      expect(title(tester), 'Wednesday');
      expect(
        tester.getSemantics(label('The day after')),
        isSemantics(isEnabled: false, hasTapAction: false),
      );
      await app.tapText('Bread');
      await app.tapText('Remove from my day');
      await app.tapText('Undo');
      expect(find.text('Bread'), findsOneWidget);
      await app.tapText('Today');
      expect(title(tester), 'Today');
      expect(find.text('Nothing logged yet'), findsOneWidget);
    });
  });
}
