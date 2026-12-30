// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/change_recipe_page.dart';
import 'package:macromamba/screens/compare_page.dart';
import 'package:macromamba/screens/days_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/saving.dart';
import 'package:macromamba/widgets/app_stepper.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';

/// The example prep of docs/BUILD_PLAN.md section 6: 7,340.4 kcal in the pot.
const prep = {'Chicken': 2000, 'Rice, dry': 1200, 'Broccoli': 1500, 'Oil': 60};

Future<FoodCatalogue> foodsOfPrep(String language) => exampleFoods(
  language,
  more: {'Chicken': example.chicken, 'Broccoli': example.broccoli},
);

void main() {
  setUpAll(loadFont);

  Future<CookingTester> cooked(
    WidgetTester tester, {
    Map<String, num> foods = prep,
  }) async {
    final app = CookingTester(tester);
    await app.start(openFoods: foodsOfPrep);
    await app.cook(foods);
    return app;
  }

  /// The field of the [index]th stepper of the page in front.
  Finder field(int index) => find.byType(StepperField).at(index);

  Future<void> askDays(CookingTester app, int days, int meals) async {
    await app.tapText('Cooking for several days?');
    await app.type('$days', into: field(0));
    await app.type('$meals', into: field(1));
  }

  void expectStepper(int portions) {
    expect(find.text('How many portions?'), findsOneWidget);
    expect(
      field(0).evaluate().single.widget,
      isA<StepperField>().having(
        (it) => it.controller.text,
        'number',
        '$portions',
      ),
    );
  }

  testWidgets('a pot for a week: nothing changes before the button, and then '
      'the page has both numbers, also after a kill', (tester) async {
    final app = await cooked(tester);
    await app.setPortions(4);
    expect(find.textContaining('day,'), findsNothing);
    await app.tapText('Cooking for several days?');
    // What the meal has, one a day.
    expect(find.text('makes 4 portions'), findsOneWidget);
    await app.type('7', into: field(0));
    await app.tapLabel('Meals a day: more');
    await app.tapLabel('Meals a day: more');
    expect(find.text('makes 21 portions'), findsOneWidget);
    expect(find.text('350 kcal'), findsOneWidget);
    expect(find.text('29 g protein'), findsOneWidget);
    expect(find.text('1,049 kcal'), findsOneWidget);
    expect(find.text('88 g protein'), findsOneWidget);

    await app.restart(openFoods: foodsOfPrep);
    await app.tap(find.textContaining('Go on with your meal'));
    expectStepper(4);

    await askDays(app, 7, 3);
    await app.systemBack();
    expectStepper(4);
    expect(await app.storedPortions(), [4]);

    await askDays(app, 7, 3);
    await app.tapText('Take 21 portions');
    void expectWeek() {
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('One of 21 portions has'), findsOneWidget);
      expect(find.text('Per day, 3 portions'), findsOneWidget);
      expect(find.text('1,049 kcal'), findsOneWidget);
      expect(find.text('21 portions'), findsOneWidget);
      expect(find.text('7 days, 3 meals a day'), findsOneWidget);
      expect(find.byType(StepperField), findsNothing);
      expect(find.text('Cooking for several days?'), findsNothing);
    }

    expectWeek();
    await app.restart(openFoods: foodsOfPrep);
    await app.tap(find.textContaining('Go on with your meal'));
    expectWeek();

    // The pencil leads to the same numbers.
    await app.tapText('7 days, 3 meals a day');
    expect(find.text('makes 21 portions'), findsOneWidget);
    await app.tapText('Not for several days');
    expectStepper(21);
    expect(find.textContaining('Per day'), findsNothing);
  });

  testWidgets('comparing marks what was chosen, adds any number once, and '
      'changes the meal only with the button', (tester) async {
    final app = await cooked(tester);
    await askDays(app, 7, 3);
    await app.tapText('Compare 1, 2 or 3 meals a day');
    expect(find.text('My meal'), findsOneWidget);
    expect(find.text('7,340 kcal in the whole pot'), findsOneWidget);
    expect(find.text('For 7 days, 1,049\u00a0kcal per day'), findsOneWidget);
    expect(find.text('1,049 kcal'), findsOneWidget);
    expect(find.text('524 kcal'), findsOneWidget);
    expect(find.text('350 kcal'), findsOneWidget);
    expect(find.text('Protein 88\u00a0g'), findsOneWidget);
    expect(find.text('Protein 44\u00a0g'), findsOneWidget);
    expect(find.text('Protein 29\u00a0g'), findsOneWidget);
    void expectMarked(String title) => expect(
      tester.getSemantics(find.text(title)),
      isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
    );
    expectMarked('3 meals a day');

    Future<void> add(String number) async {
      await app.tapText('Other days or portions');
      await app.type(number);
    }

    await add('10');
    await app.tapText('Compare 10 portions');
    expect(find.text('734 kcal'), findsOneWidget);
    expect(find.text('Protein 62\u00a0g'), findsOneWidget);
    expect(find.text('not the same number every day'), findsOneWidget);
    expectMarked('10 portions');
    // Again, and one that is there already.
    await add('10');
    await app.tapText('Compare 10 portions');
    expect(find.text('10 portions'), findsOneWidget);
    await add('14');
    await app.tapText('Compare 14 portions');
    expect(find.text('14 portions'), findsOneWidget);
    expectMarked('2 meals a day');

    for (final wrong in ['0', '1000', '1.5', 'x']) {
      await add(wrong);
      expect(find.text('Any whole number from 1 to 999'), findsOneWidget);
      await app.tap(find.textContaining(RegExp('^Compare ')));
      expect(find.byType(OtherCountPage), findsOneWidget, reason: wrong);
      await app.systemBack();
    }
    for (final (limit, button) in [
      ('1', 'Compare 1 portion'),
      ('999', 'Compare 999 portions'),
    ]) {
      await add(limit);
      await app.tapText(button);
    }
    expect(find.text('1 portion'), findsOneWidget);
    // 7,340 kcal in one portion, 7 in one of 999.
    expect(find.text('7,340 kcal'), findsOneWidget);
    expect(find.text('7 kcal'), findsOneWidget);
    expect(await app.storedPortions(), [1]);

    await app.tapText('2 meals a day');
    await app.tapText('Take 14 portions');
    expect(find.byType(MealPage), findsOneWidget);
    expect(find.byType(DaysPage), findsNothing);
    expect(find.text('7 days, 2 meals a day'), findsOneWidget);
    expect(await app.storedPortions(), [14]);

    // A number that does not fit the days ends them.
    await app.tapText('7 days, 2 meals a day');
    await app.tapText('Compare 1, 2 or 3 meals a day');
    await add('10');
    await app.tapText('Compare 10 portions');
    await app.tapText('Take 10 portions');
    expectStepper(10);
    expect(find.textContaining('Per day'), findsNothing);
  });

  testWidgets('comparing for other days, as far as 999 portions go', (
    tester,
  ) async {
    final app = await cooked(tester);
    await askDays(app, 7, 3);
    await app.tapText('Compare 1, 2 or 3 meals a day');
    Future<void> days(String number, String button) async {
      await app.tapText('Other days or portions');
      await app.tapText('Days');
      await app.type(number);
      await app.tapText(button);
    }

    await days('10', 'Compare for 10 days');
    expect(find.text('For 10 days, 734\u00a0kcal per day'), findsOneWidget);
    expect(find.text('Take 30 portions'), findsOneWidget);
    await days('999', 'Compare for 999 days');
    expect(find.text('1 meal a day'), findsOneWidget);
    expect(find.text('2 meals a day'), findsNothing);
    expect(find.text('Take 999 portions'), findsOneWidget);
    await days('1', 'Compare for 1 day');
    expect(find.text('For 1 day, 7,340\u00a0kcal per day'), findsOneWidget);
  });

  testWidgets('never more than 999 portions, and a wrong number is shown '
      'instead of taking the one before', (tester) async {
    final app = await cooked(tester, foods: {'Rice, dry': 500});
    await askDays(app, 333, 3);
    expect(find.text('makes 999 portions'), findsOneWidget);
    expect(find.text('At most 999 portions'), findsOneWidget);
    await app.tapLabel('Days: more');
    await app.tapLabel('Meals a day: more');
    expect(find.text('makes 999 portions'), findsOneWidget);

    await app.type('500', into: field(0));
    expect(find.text('Any whole number from 1 to 333'), findsOneWidget);
    await app.tapText('Take 999 portions');
    await app.tapText('Compare 1, 2 or 3 meals a day');
    expect(find.byType(DaysPage), findsOneWidget);
    expect(find.byType(ComparePage), findsNothing);
    // 500 would be possible now, but the page still counts with 333.
    await app.tapLabel('Meals a day: less');
    await app.tapLabel('Meals a day: less');
    expect(find.text('makes 333 portions'), findsOneWidget);
    expect(tester.widget<StepperField>(field(0)).controller.text, '333');

    await app.type('1', into: field(0));
    expect(find.text('makes one portion'), findsOneWidget);
    await app.tapText('Take 1 portion');
    expect(find.text('One portion (the whole pot) has'), findsOneWidget);
    expect(find.text('1 day, 1 meal a day'), findsOneWidget);
  });

  testWidgets('what is unknown stays unknown per day', (tester) async {
    final app = await cooked(tester, foods: {'Mystery jam': 100});
    await askDays(app, 7, 3);
    expect(find.text('unknown'), findsNWidgets(2));
    expect(find.text('Protein: unknown'), findsNWidgets(2));
    await app.tapText('Compare 1, 2 or 3 meals a day');
    expect(find.text('Calories unknown'), findsOneWidget);
    expect(find.text('For 7 days, calories unknown'), findsOneWidget);
    expect(find.text('unknown'), findsNWidgets(3));
    expect(find.textContaining(RegExp(r'\b0 (kcal|g)')), findsNothing);
    await app.tapText('Take 21 portions');
    await app.tapText('Add a food');
    await app.pick('Rice, dry', 700);
    // 2,450 kcal of rice and the jam: 350 a day and more.
    expect(find.text('at least 350\u00a0kcal'), findsOneWidget);
    expect(find.text('7 days, 3 meals a day'), findsOneWidget);
  });

  testWidgets('a full phone is told on both pages, and the next try works', (
    tester,
  ) async {
    final app = await cooked(tester);
    await askDays(app, 7, 3);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Take 21 portions');
    expect(find.byType(NotSavedNote), findsOneWidget);
    await app.tapText('Compare 1, 2 or 3 meals a day');
    await app.tapText('Take 21 portions');
    expect(find.byType(ComparePage), findsOneWidget);
    expect(find.byType(NotSavedNote), findsOneWidget);
    expect(await app.storedPortions(), [1]);
    app.store.problem = null;
    await app.tapText('Take 21 portions');
    expect(find.text('7 days, 3 meals a day'), findsOneWidget);
  });

  testWidgets('a recipe shows its days, and changing them is asked about', (
    tester,
  ) async {
    final app = await cooked(tester);
    await askDays(app, 7, 3);
    await app.tapText('Take 21 portions');
    await app.tapText('Save');
    await app.type('Prep');
    await app.tapText('Save');
    void expectRecipe(String days, String perDay) {
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text(days), findsOneWidget);
      expect(find.text(perDay), findsOneWidget);
      expect(find.text('1,049 kcal'), findsOneWidget);
    }

    expectRecipe('7 days, 3 meals a day', 'Per day, 3 portions');
    await app.tapText('Change');
    await app.tapText('7 days, 3 meals a day');
    await app.tapText('Compare 1, 2 or 3 meals a day');
    expect(find.text('Prep'), findsOneWidget);
    await app.tapText('2 meals a day');
    await app.tapText('Take 14 portions');
    expect(find.byType(ChangeRecipePage), findsOneWidget);
    await app.systemBack();
    expect(find.text('Portions: 14 instead of 21'), findsOneWidget);
    expect(find.text('7 days, 2 meals a day'), findsOneWidget);
    await app.tapText('Forget them');
    expectRecipe('7 days, 3 meals a day', 'Per day, 3 portions');

    await app.tapText('Change');
    await app.tapText('7 days, 3 meals a day');
    await app.tapText('Not for several days');
    await app.systemBack();
    expect(find.text('Not for several days'), findsOneWidget);
    expect(find.textContaining('Portions:'), findsNothing);
    await app.tapText('Go on cooking');
    await askDays(app, 7, 2);
    await app.tapText('Take 14 portions');
    await app.tapText('Save');
    expectRecipe('7 days, 2 meals a day', 'Per day, 2 portions');
  });
}
