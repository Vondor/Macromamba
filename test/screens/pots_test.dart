// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/cooked_page.dart';
import 'package:macromamba/screens/days_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/pot_page.dart';
import 'package:macromamba/screens/pots_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_stepper.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Cooked pots in the whole app, by hand.
void main() {
  setUpAll(loadFont);

  /// The chicken with rice of docs/BUILD_PLAN.md section 6 as a saved recipe,
  /// whose page is open.
  Future<CookingTester> saved(
    WidgetTester tester, {
    int portions = 14,
    (int, int)? days,
  }) async {
    final app = CookingTester(tester);
    await app.start(
      openFoods: (language) => exampleFoods(
        language,
        more: {'Chicken': example.chicken, 'Broccoli': example.broccoli},
      ),
    );
    await app.cook({
      'Chicken': 2000,
      'Rice, dry': 1200,
      'Broccoli': 1500,
      'Oil': 60,
    });
    if (days case (final days, final meals)) {
      await app.tapText('Cooking for several days?');
      await app.type('$days', into: find.byType(StepperField).at(0));
      await app.type('$meals', into: find.byType(StepperField).at(1));
      await app.tapText('Take ${days * meals} portions');
      await app.tapText('Go on');
    } else {
      await app.setPortions(portions);
    }
    await app.tapText('Save');
    await app.type('Chicken with rice');
    await app.tapText('Save');
    return app;
  }

  Future<CookingTester> cooked(
    WidgetTester tester, {
    int portions = 14,
    (int, int)? days,
  }) async {
    final app = await saved(tester, portions: portions, days: days);
    await app.tapText('I cooked it');
    await app.tapText('Count what’s left');
    expect(find.byType(PotsPage), findsOneWidget);
    return app;
  }

  Future<List<Map<String, Object?>>> rows(
    CookingTester app,
    String table,
  ) async => (await app.tester.runAsync(
    () => app.store.real.select(
      'SELECT * FROM $table WHERE deleted_at IS NULL ORDER BY change_no',
    ),
  ))!;

  Future<void> setLeft(CookingTester app, String left) async {
    await app.tapText('Other');
    await app.type(left);
    await app.tapText('Save: $left left');
  }

  testWidgets('14 portions, 5 taken: 9 left; half more: 8.5; two: 6.5', (
    tester,
  ) async {
    final app = await saved(tester);
    await app.tapText('I cooked it');
    // What a portion has.
    expect(find.text('524 kcal'), findsOneWidget);
    expect(find.text('44 g protein'), findsOneWidget);
    await app.tapText('Count what’s left');
    expect(find.text('14 left'), findsOneWidget);
    expect(find.text('Today\n524 kcal per portion'), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await app.tapText('I ate one');
    }
    expect(find.text('9 left'), findsOneWidget);
    expect(find.bySemanticsLabel('9 of 14 portions left'), findsOneWidget);
    await app.tapText('Other');
    expect(find.text('9 portions left'), findsOneWidget);
    await app.tapText('I ate half a portion');
    expect(find.text('8.5 left'), findsOneWidget);
    expect(find.text('Eaten: 0.5 portions'), findsOneWidget);
    await app.tapText('Other');
    await app.tapText('I ate two portions');
    expect(find.text('6.5 left'), findsOneWidget);

    await app.restart(openFoods: exampleFoods);
    expect(find.text('6.5 portions left'), findsOneWidget);
    await app.tapText('Cooked ahead');
    expect(find.text('6.5 left'), findsOneWidget);
  });

  testWidgets('a changed recipe changes neither pot nor what was eaten', (
    tester,
  ) async {
    final app = await cooked(tester);
    await app.tapText('I ate one');
    final eaten = await rows(app, 'day_entry');
    await app.systemBack();
    await app.tapText('Chicken with rice');
    await app.tapText('Change');
    await app.tapText('Chicken');
    await app.type('100');
    await app.tapText('Save');
    await app.tapText('Save');
    expect(find.textContaining('524'), findsNothing);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Cooked ahead');
    expect(find.text('Today\n524 kcal per portion'), findsOneWidget);
    await app.tapText('Other');
    await app.tapText('What’s in it');
    expect(find.text('2,000 g'), findsOneWidget);
    expect(find.text('One of 14 portions has'), findsOneWidget);
    expect(await rows(app, 'day_entry'), eaten);
  });

  testWidgets('somebody else ate one: one less, and not counted as mine', (
    tester,
  ) async {
    final app = await cooked(tester);
    await app.tapText('Other');
    await app.tapText('Someone else ate one');
    expect(find.text('13 left'), findsOneWidget);
    expect(await rows(app, 'day_entry'), isEmpty);
  });

  testWidgets('thrown away: nothing left, until it is undone', (tester) async {
    final app = await cooked(tester);
    await app.tapText('Other');
    await app.tapText('Throw the rest away');
    // It stays where it was, so that it can be undone.
    expect(find.text('Nothing left'), findsOneWidget);
    expect(find.text('I ate one'), findsNothing);
    await app.tapText('Undo');
    expect(find.text('14 left'), findsOneWidget);
    expect(find.text('Undo'), findsNothing);

    await app.tapText('Other');
    await app.tapText('Throw the rest away');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Cooked ahead');
    expect(find.text('Nothing cooked ahead'), findsOneWidget);
    await app.tapText('Show 1 empty pot');
    expect(find.text('Nothing left'), findsOneWidget);
    await app.tapText('Other');
    // Also after a long time.
    expect(find.text('I ate half a portion'), findsNothing);
    await app.tapText('Undo the last change');
    expect(find.text('14 left'), findsOneWidget);
  });

  testWidgets('more than is left asks once, and nothing goes below 0', (
    tester,
  ) async {
    final app = await cooked(tester, portions: 1);
    await app.tapText('Other');
    await app.tapText('I ate two portions');
    expect(find.text('That’s more than what’s left'), findsOneWidget);
    expect(await rows(app, 'pot_change'), isEmpty);
    await app.tapText('Cancel');
    expect(find.byType(PotPage), findsOneWidget);
    await app.tapText('I ate two portions');
    await app.tapText('Count 2 portions anyway');
    expect(find.text('Nothing left'), findsOneWidget);
    expect((await rows(app, 'day_entry')).single['amount'], 2);

    await app.tapText('Undo');
    await setLeft(app, '0.5');
    await app.tapText('I ate one');
    await app.tapText('Only what was left: 0.5 portions');
    expect(find.text('Nothing left'), findsOneWidget);
    expect((await rows(app, 'day_entry')).single['amount'], 0.5);
  });

  testWidgets('what is left can be set, and what was eaten stays', (
    tester,
  ) async {
    final app = await cooked(tester);
    await app.tapText('I ate one');
    final before = await rows(app, 'pot_change');
    await app.tapText('Other');
    // Unchanged, it is no count.
    await app.tapText('Done');
    expect(await rows(app, 'pot_change'), before);

    await app.tapText('Other');
    await app.tapLabel('Portions left: less');
    await app.tapLabel('Portions left: less');
    await app.tapText('Save: 11 left');
    expect(find.text('11 left'), findsOneWidget);
    final after = await rows(app, 'pot_change');
    expect(after.first, before.single);
    expect(after.last['kind'], 'corrected');
    expect(await rows(app, 'day_entry'), hasLength(1));

    await app.tapText('Other');
    for (final wrong in ['', 'x', '1000', '1.000']) {
      await app.type(wrong);
      await app.tapText('Done');
      expect(find.byType(PotPage), findsOneWidget, reason: wrong);
      expect(
        find.byWidgetPredicate(
          (it) => it is AppIcon && it.icon == AppIcons.warning,
        ),
        findsOneWidget,
        reason: wrong,
      );
    }
    await app.type('8,5');
    await app.tapText('Save: 8.5 left');
    expect(find.text('8.5 left'), findsOneWidget);
    expect(find.text('You set what’s left to 8.5'), findsOneWidget);
    await app.tapText('Undo');
    expect(find.text('11 left'), findsOneWidget);
  });

  testWidgets('other amounts count only for this pot', (tester) async {
    final app = await saved(tester);
    final recipe = await rows(app, 'recipe_ingredient');
    await app.tapText('I cooked it');
    await app.tapText('Amounts just for this pot');
    expect(find.byType(MealPage), findsOneWidget);
    expect(
      find.text(
        'What you change here counts only for this pot. '
        'Your recipe stays as it is.',
      ),
      findsOneWidget,
    );
    await app.tapText('Oil');
    await app.tapText('Take it out');
    await app.tapText('Add a food');
    await app.pick('Onion', 160);
    await app.tapText('Done');
    expect(find.byType(CookedPage), findsOneWidget);
    expect(find.text('Changed, just for this pot'), findsOneWidget);
    await app.tapText('Count what’s left');
    await app.tapText('Other');
    await app.tapText('What’s in it');
    expect(find.text('Onion'), findsOneWidget);
    expect(find.text('Oil'), findsNothing);

    expect(await rows(app, 'recipe_ingredient'), recipe);
    expect(await rows(app, 'recipe'), hasLength(1));
  });

  testWidgets('an empty pot cannot be counted', (tester) async {
    final app = await saved(tester);
    await app.tapText('I cooked it');
    await app.tapText('Amounts just for this pot');
    for (final food in ['Chicken', 'Rice, dry', 'Broccoli', 'Oil']) {
      await app.tapText(food);
      await app.tapText('Take it out');
    }
    await app.systemBack();
    expect(find.text('Nothing in the pot yet'), findsOneWidget);
    expect(find.text('Count what’s left'), findsNothing);
  });

  testWidgets('cooked for days: what is left is shown in days', (tester) async {
    final app = await saved(tester, days: (7, 3));
    await app.tapText('I cooked it');
    expect(find.text('21 portions'), findsOneWidget);
    expect(find.text('350 kcal'), findsOneWidget);
    await app.tapLabel('Days: less');
    expect(find.text('18 portions'), findsOneWidget);
    await app.tapText('It’s a different number');
    await app.type('10');
    await app.tapText('Count what’s left');
    expect(find.text('10 left'), findsOneWidget);
    expect(find.text('enough for 3 days'), findsOneWidget);
    await setLeft(app, '2');
    expect(find.textContaining('enough'), findsNothing);
  });

  testWidgets('a wrong number of portions is not counted', (tester) async {
    final app = await saved(tester);
    await app.tapText('I cooked it');
    await app.type('0');
    await app.tapText('Count what’s left');
    expect(find.byType(CookedPage), findsOneWidget);
    expect(await rows(app, 'pot'), isEmpty);
  });

  testWidgets('it can have been cooked on another day', (tester) async {
    final app = await saved(tester);
    await app.tapText('I cooked it');
    await app.tapText('Cooked');
    await app.tapText('Yesterday');
    await app.tapText('Count what’s left');
    expect(find.text('Yesterday\n524 kcal per portion'), findsOneWidget);
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day - 1);
    expect(
      (await rows(app, 'pot')).single['cooked_on'],
      day.toIso8601String().split('T').first,
    );
  });

  testWidgets('an unfinished meal becomes a recipe and a pot at once', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(chili);
    await app.setPortions(4);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('I cooked this now');
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Save');
    expect(await rows(app, 'pot'), isEmpty);
    app.store.problem = null;
    await app.tapText('Save');
    expect(find.byType(PotsPage), findsOneWidget);
    expect(find.text('4 left'), findsOneWidget);
    await app.systemBack();
    await app.tapText('Chili');
    expect(find.byType(RecipePage), findsOneWidget);
  });

  testWidgets('without the switch it is only a recipe', (tester) async {
    final app = await saved(tester);
    expect(find.byType(RecipePage), findsOneWidget);
    expect(await rows(app, 'pot'), isEmpty);
  });

  testWidgets('two quick taps on "I ate one" take one', (tester) async {
    final app = await cooked(tester);
    await tester.pump(const Duration(milliseconds: 500));
    app.store.slowly = Completer();
    await tester.tap(find.text('I ate one'));
    await tester.tap(find.text('I ate one'));
    app.store.slowly!.complete();
    // Also right after it was stored.
    while (find.text('13 left').evaluate().isEmpty) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
    await tester.tap(find.text('I ate one'));
    await app.finish();
    expect(find.text('13 left'), findsOneWidget);
    // And there is a way back.
    await app.tapText('Undo');
    expect(find.text('14 left'), findsOneWidget);
    expect(await rows(app, 'day_entry'), isEmpty);
  });

  testWidgets('says that nothing was changed if it could not be stored', (
    tester,
  ) async {
    final app = await cooked(tester);
    app.store.problem = StoreProblem.other;
    await app.tapText('I ate one');
    const problem = 'We couldn’t save that. Nothing was changed. Try again.';
    expect(find.text(problem), findsOneWidget);
    expect(find.text('14 left'), findsOneWidget);
    await app.tapText('Other');
    await app.tapText('Throw the rest away');
    expect(find.byType(PotPage), findsOneWidget);
    expect(find.text(problem), findsOneWidget);
    app.store.problem = null;
    await app.tapText('Throw the rest away');
    expect(find.text('Nothing left'), findsOneWidget);
    expect(find.text(problem), findsNothing);
  });

  testWidgets('a deleted pot comes back from the bin', (tester) async {
    final app = await cooked(tester);
    await app.tapText('I ate one');
    await app.tapText('Other');
    await app.tapText('Delete this pot');
    expect(find.text('What you ate from it stays saved.'), findsOneWidget);
    await app.tapText('Delete');
    expect(find.text('Nothing cooked ahead'), findsOneWidget);
    expect(await rows(app, 'day_entry'), hasLength(1));
    await app.systemBack();
    await app.tapText('More');
    expect(find.text('Cooked ahead'), findsNothing);
    await app.tapText('Bin');
    await app.tapText('Cooked ahead: Chicken with rice');
    expect(
      find.text('Chicken with rice: back in Cooked ahead'),
      findsOneWidget,
    );
    await app.systemBack();
    await app.tapText('Cooked ahead');
    expect(find.text('13 left'), findsOneWidget);
  });

  testWidgets('nothing leads to pots as long as there are none', (
    tester,
  ) async {
    final app = await saved(tester);
    await app.systemBack();
    for (final tab in ['Cook', 'More']) {
      await app.tapText(tab);
      expect(find.text('Cooked ahead'), findsNothing, reason: tab);
    }
  });

  testWidgets('pots that cannot be read are no empty page', (tester) async {
    final app = await cooked(tester);
    app.store.readProblem = StoreProblem.other;
    await app.tapText('I ate one');
    app.store.readProblem = null;
    await app.tapText('Try again');
    expect(find.text('13 left'), findsOneWidget);
    expect(find.byType(AppButton), findsNWidgets(2));
  });

  group('the second of two quick taps does not count', () {
    final eatHalf = find.text('I ate half a portion');

    testWidgets('on what opens after "I cooked it"', (tester) async {
      final app = await saved(tester, days: (7, 3));
      final count = find.text('Count what’s left');
      final cooked = find.text('I cooked it');
      await app.tapTwice(cooked, count);
      expect(find.byType(CookedPage), findsOneWidget);
      expect(await rows(app, 'pot'), isEmpty);
      await app.systemBack();
      await app.tapTwice(cooked, find.bySemanticsLabel('Days: more'));
      expect(find.text('21 portions'), findsOneWidget);

      await app.tapText('Amounts just for this pot');
      await app.tapTwice(find.text('Done'), count);
      expect(find.byType(CookedPage), findsOneWidget);
      await app.tapText('Cooked');
      await app.tapTwice(find.text('Yesterday'), count);
      expect(await rows(app, 'pot'), isEmpty);
      await app.tapTwice(count, find.text('I ate one'));
      expect(find.text('21 left'), findsOneWidget);
    });

    testWidgets('on the pots after a row of one', (tester) async {
      final app = await cooked(tester);
      await app.tapText('Other');
      await app.tapTwice(eatHalf, find.text('I ate one'));
      expect(find.text('13.5 left'), findsOneWidget);
      await app.tapText('Other');
      await app.tapTwice(find.text('I ate two portions'), find.text('Undo'));
      expect(find.text('11.5 left'), findsOneWidget);
      await app.tapText('Other');
      await app.tapTwice(find.text('Someone else ate one'), find.text('Other'));
      expect(find.byType(PotPage), findsNothing);
      expect(find.text('10.5 left'), findsOneWidget);
      expect(await rows(app, 'pot_change'), hasLength(3));
      // By now it is meant.
      await app.tapText('I ate one');
      expect(find.text('9.5 left'), findsOneWidget);
    });

    testWidgets('on the pots after deleting one or going back', (tester) async {
      final app = await cooked(tester);
      await app.systemBack();
      await app.tapText('Chicken with rice');
      await app.tapText('I cooked it');
      await app.tapText('Count what’s left');
      await app.tap(find.text('Other').first);
      await app.tapText('Delete this pot');
      await app.tapTwice(find.text('Delete'), find.text('Other').last);
      expect(find.byType(PotPage), findsNothing);
      expect(find.text('14 left'), findsOneWidget);
      await app.tapText('Other');
      await app.tapTwice(find.text('Done'), find.text('I ate one'));
      expect(find.text('14 left'), findsOneWidget);
    });

    testWidgets('on the page of a pot', (tester) async {
      final app = await cooked(tester);
      final other = find.text('Other');
      await app.tapTwice(other, find.text('Throw the rest away'));
      expect(find.byType(PotPage), findsOneWidget);
      expect(await rows(app, 'pot_change'), isEmpty);
      await app.systemBack();
      await app.tapTwice(other, find.bySemanticsLabel('Portions left: less'));
      expect(find.text('Done'), findsOneWidget);
      await app.tapText('What’s in it');
      await app.tapTwice(find.bySemanticsLabel('Back').last, eatHalf);
      expect(find.byType(PotPage), findsOneWidget);
      expect(await rows(app, 'pot_change'), isEmpty);
    });

    testWidgets('on the question about more than is left', (tester) async {
      final app = await cooked(tester, portions: 1);
      await app.tapText('Other');
      final two = find.text('I ate two portions');
      final anyway = find.text('Count 2 portions anyway');
      await app.tapTwice(two, anyway);
      expect(anyway, findsOneWidget);
      expect(await rows(app, 'pot_change'), isEmpty);
      await app.tapText('Cancel');
      await app.tapText('I ate half a portion');
      await app.tapTwice(
        find.text('I ate one'),
        find.text('Only what was left: 0.5 portions'),
      );
      expect(find.byType(MoreThanLeftPage), findsOneWidget);
      await app.tapTwice(
        find.text('Only what was left: 0.5 portions'),
        find.text('Undo'),
      );
      expect(find.text('Nothing left'), findsOneWidget);
    });

    testWidgets('on the pages around saving a recipe', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Oil');
      await app.type('20');
      final save = find.text('Save');
      await app.tapTwice(find.text('Put it in the pot'), save);
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('I cooked this now'), findsNothing);
      await app.tapTwice(
        find.text('Cooking for several days?'),
        find.text('Take 2 portions'),
      );
      expect(find.byType(DaysPage), findsOneWidget);
      await app.systemBack();
      await app.tapTwice(save, find.text('Save').last);
      expect(find.byType(RecipePage), findsNothing);
      await app.systemBack();
      await app.tapTwice(save, find.text('I cooked this now'));
      final before = await rows(app, 'recipe');
      await app.tapTwice(save, find.text('Change'));
      // No copy to be changed, and no pot.
      expect(find.byType(RecipePage), findsOneWidget);
      expect(await rows(app, 'recipe'), hasLength(before.length));
      expect(await rows(app, 'pot'), isEmpty);
    });

    testWidgets('on Cook after coming back to it', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Oil': 20});
      await app.systemBack();
      await app.cook({'Onion': 160});
      final before = await rows(app, 'recipe');
      await app.tapTwice(
        find.bySemanticsLabel('Back').last,
        find.textContaining('Back to the meal before').first,
      );
      expect(find.byType(MealPage), findsNothing);
      expect(await rows(app, 'recipe'), before);
    });

    testWidgets('on the bin after coming back to it', (tester) async {
      final app = await cooked(tester);
      await app.tapText('Other');
      await app.tapText('Delete this pot');
      await app.tapText('Delete');
      await app.systemBack();
      await app.tapText('More');
      await app.tapText('Bin');
      await app.tapText('Empty the bin now');
      await app.tapTwice(
        find.text('Keep everything'),
        find.text('Cooked ahead: Chicken with rice'),
      );
      expect(await rows(app, 'pot'), isEmpty);
    });
  });

  group('a number that was set but not saved', () {
    testWidgets('is on the button, and a row asks first', (tester) async {
      final app = await cooked(tester);
      await app.tapText('Other');
      await app.type('9');
      expect(find.text('Done'), findsNothing);
      expect(
        tester.getSemantics(find.text('Save: 9 left')),
        isSemantics(isLiveRegion: true, isButton: true, hasTapAction: true),
      );
      for (final row in ['I ate half a portion', 'Throw the rest away']) {
        await app.tapText(row);
        expect(find.byType(LeftNotSavedPage), findsOneWidget);
        expect(find.text('You set what’s left to 9'), findsOneWidget);
        // Back to where it can be changed or saved.
        await app.systemBack();
        expect(find.text('Save: 9 left'), findsOneWidget);
      }
      expect(await rows(app, 'pot_change'), isEmpty);

      await app.tapText('I ate half a portion');
      await app.tapText('Don’t save');
      expect(find.byType(PotPage), findsOneWidget);
      expect(find.text('Done'), findsOneWidget);
      await app.tapText('I ate half a portion');
      expect(find.text('13.5 left'), findsOneWidget);
    });

    testWidgets('is not lost by going back', (tester) async {
      final app = await cooked(tester);
      for (final back in [
        app.systemBack,
        () => app.tap(find.bySemanticsLabel('Back').last),
      ]) {
        await app.tapText('Other');
        await app.type('9');
        await back();
        expect(find.byType(LeftNotSavedPage), findsOneWidget);
        await app.tapText('Don’t save');
        expect(find.byType(PotPage), findsNothing);
        expect(find.text('14 left'), findsOneWidget);
      }
      await app.tapText('Other');
      await app.type('9');
      await app.systemBack();
      app.store.problem = StoreProblem.other;
      await app.tapText('Save: 9 left');
      expect(find.byType(LeftNotSavedPage), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Save: 9 left');
      expect(find.byType(PotsPage), findsOneWidget);
      expect(find.text('9 left'), findsOneWidget);
    });

    testWidgets('nor is one that is no number', (tester) async {
      final app = await cooked(tester);
      await app.tapText('Other');
      await app.type('x');
      await app.tapText('I ate half a portion');
      expect(find.byType(PotPage), findsOneWidget);
      expect(await rows(app, 'pot_change'), isEmpty);
      await app.systemBack();
      expect(find.textContaining('Save:'), findsNothing);
      await app.tapText('Go on typing');
      expect(find.byType(PotPage), findsOneWidget);
      // Nothing to ask about once it is as it was.
      await app.type('14');
      await app.systemBack();
      expect(find.text('14 left'), findsOneWidget);
    });
  });

  testWidgets('less and more lead back to 13.5', (tester) async {
    final app = await cooked(tester);
    await setLeft(app, '13.5');
    await app.tapText('Other');
    await app.tapLabel('Portions left: less');
    expect(find.text('Save: 13 left'), findsOneWidget);
    await app.tapLabel('Portions left: more');
    expect(find.text('Done'), findsOneWidget);
    await app.tapLabel('Portions left: more');
    expect(find.text('Save: 14 left'), findsOneWidget);
    await app.tapLabel('Portions left: less');
    expect(find.text('Done'), findsOneWidget);
  });

  testWidgets('after a change that cannot be read, nothing can be counted '
      'twice', (tester) async {
    final app = await cooked(tester);
    app.store.readProblem = StoreProblem.other;
    await app.tapText('I ate one');
    app.store.readProblem = null;
    expect(await rows(app, 'pot_change'), hasLength(1));
    for (final it in ['14 left', 'I ate one', 'Other', 'Undo']) {
      expect(find.text(it), findsNothing, reason: it);
    }
    await app.tapText('Try again');
    expect(find.text('13 left'), findsOneWidget);
    await app.tapText('Undo');
    expect(find.text('14 left'), findsOneWidget);
  });
}
