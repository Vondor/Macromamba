// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/ingredient_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// With the real store and a real file. The numbers are those of
/// docs/BUILD_PLAN.md section 6 or worked out beside the test.
void main() {
  setUpAll(loadFont);

  /// A portion of the hero box: calories, carbs, fat, protein.
  void expectPortion(String kcal, String carbs, String fat, String protein) {
    expect(find.text(kcal), findsOneWidget);
    for (final grams in [carbs, fat, protein]) {
      expect(find.text('$grams g'), findsOneWidget);
    }
  }

  /// The texts of the page in front, from top to bottom.
  List<String> shownTexts(WidgetTester tester) => [
    for (final text in tester.widgetList<AppText>(find.byType(AppText)))
      text.text.replaceAll(RegExp('[\u00a0\u202f]'), ' '),
  ];

  group('the example of the plan', () {
    testWidgets('the chili has 628 kcal with 4 portions, 502 with 5', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook(chili);
      await app.setPortions(4);
      expectPortion('628', '64', '24', '36');
      for (final kcal in ['1,060', '268', '84', '48', '177', '875']) {
        expect(find.text('$kcal kcal'), findsOneWidget);
      }
      await app.tapLabel('Portions: more');
      expect(find.text('502'), findsOneWidget);
      expect(find.text('One of 5 portions has'), findsOneWidget);

      await app.systemBack();
      expect(find.text('6 foods, 2,512 kcal so far'), findsOneWidget);
    });

    testWidgets('beef from 500 g to 400 g: 628 becomes 575', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook(chili);
      await app.setPortions(4);
      expect(find.text('628'), findsOneWidget);

      await app.tapText('Minced beef');
      expect(find.byType(IngredientPage), findsOneWidget);
      expect(find.text('1,060 kcal'), findsOneWidget);
      await app.type('400');
      expect(find.text('848 kcal'), findsOneWidget);
      await app.tapText('Save');
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('575'), findsOneWidget);
      expect(find.text('400 g'), findsNWidgets(2)); // and the tomatoes
      expect((await app.stored()).first, 'Minced beef 400');
    });
  });

  testWidgets('killed with an open meal, it comes back unchanged', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(chili);
    await app.setPortions(21);
    await app.tapText('Onion');
    await app.type('163,5');
    await app.tapText('Save');
    await app.tapText('Oil');
    await app.tapText('Take it out');
    final before = shownTexts(tester)..remove('Oil: taken out');
    expect(before, contains('163.5 g'));

    await app.restart();
    // 2,511.55 - 176.8 + 3.5 * 0.3
    expect(find.text('5 foods, 2,336 kcal so far'), findsOneWidget);
    await app.tapText('Go on with your meal');
    expect(find.text('One of 21 portions has'), findsOneWidget);
    // What was taken out stays out; the offer to undo it ends with the app.
    expect(shownTexts(tester), before..remove('Put it back'));
  });

  testWidgets('killed while an amount is being typed, the rest is there', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160});
    await app.tapText('Add a food');
    await app.choose('Oil');
    await app.type('20');
    await app.restart();
    expect(find.text('1 food, 48 kcal so far'), findsOneWidget);
  });

  group('from the first start', () {
    testWidgets('three real foods to the calories of a portion', (
      tester,
    ) async {
      final app = CookingTester(tester);
      final foods = (await tester.runAsync(
        () async => openFoodCatalogue('en'),
      ))!;
      await app.start(openFoods: (_) => foods);

      var touches = 0;
      Future<void> tap(Finder what) {
        touches++;
        return app.tap(what);
      }

      // Nothing has to be read, chosen or switched on before.
      expect(find.text('What are you cooking?'), findsOneWidget);
      expect(find.text('Often used'), findsOneWidget);
      Finder onScreen(BasicFood food) => find.text(foods.nameOf(food)).last;
      final picked = <BasicFood, double>{};
      for (final (words, grams) in [
        ('minced beef', 500.0),
        ('onion', 160.0),
        ('rice', 250.0),
      ]) {
        await tap(
          picked.isEmpty
              ? find.bySemanticsLabel('Search for a food')
              : find.text('Add a food'),
        );
        await app.type(words);
        final food = foods.find(words).foods.first;
        await tap(onScreen(food));
        // Once: from then on every page opens for somebody who weighs.
        if (picked.isEmpty) await tap(find.text('Grams'));
        await app.type('${grams.round()}');
        await app.enter();
        touches++;
        picked[food] = grams;
      }
      expect(touches, 10);

      // Worked out here from the file's own numbers.
      var kcal = 0.0;
      for (final MapEntry(key: food, value: grams) in picked.entries) {
        kcal +=
            (food.per100Grams[Nutrient.calories] as KnownAmount).value *
            grams /
            100;
      }
      expect(kcal, greaterThan(1500));
      expect(find.text('One portion (the whole pot) has'), findsOneWidget);
      expect(
        shownTexts(tester).map((it) => it.replaceAll(',', '')),
        contains('${kcal.round()}'),
      );
    });

    testWidgets('the texts that tools/meal-test.sh waits for', (tester) async {
      final app = CookingTester(tester);
      final foods = (await tester.runAsync(
        () async => openFoodCatalogue('en'),
      ))!;
      await app.start(openFoods: (_) => foods);
      // A chip leads straight to the amount.
      await app.tapLabel('Onion');
      expect(find.byType(AmountPage), findsOneWidget);
      // Older versions show this too, and then the field for the grams at once.
      expect(find.bySemanticsLabel('How much?'), findsOneWidget);
      await app.tapLabel('Grams');
      expect(find.bySemanticsLabel('In grams: less'), findsOneWidget);
      expect(find.bySemanticsLabel('Type in the grams'), findsOneWidget);
      expect(tester.testTextInput.isVisible, isTrue);
      await app.type('160');
      await app.tapLabel('Put it in the pot');
      // 34 kcal per 100 g in the file.
      final row = find.bySemanticsLabel('Onion\n160 g\n54 kcal');
      expect(row, findsOneWidget);
      await app.restart(openFoods: (_) => foods);
      // The only name on the page that begins like this.
      await app.tapLabel('My\u00a0day');
      expect(find.bySemanticsLabel('Nothing logged yet'), findsOneWidget);
      await app.systemBack();
      expect(find.bySemanticsLabel(RegExp('^My')), findsOneWidget);
      await app.tapLabel('Go on with your meal\n1 food, 54 kcal so far');
      expect(row, findsOneWidget);
      // The script scrolls once, by 35 % of the emulator's 731 dp. Then a part
      // of the row has to be in sight there. The screen is that of a Pixel 2
      // without Android's own bars.
      setScreen(tester, size: const Size(411, 659));
      await tester.pumpAndSettle();
      await tester.dragFrom(
        const Offset(205, 305),
        const Offset(0, -731 * 0.35),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(row).top + 10,
        lessThan(tester.getRect(find.byType(AppButton).last).top),
      );
      expect(
        find.bySemanticsLabel('One portion (the whole pot) has 54 kcal'),
        findsOneWidget,
      );
      // The scripts take the first part whose name begins with their text.
      await app.systemBack();
      for (final name in ['Onion', 'Go on with your meal']) {
        await tester.pumpAndSettle();
        expect(
          find.bySemanticsLabel(RegExp('^$name')),
          name == 'Onion' ? findsNothing : findsOneWidget,
        );
      }
    });

    testWidgets('the texts that tools/update-test.sh waits for', (
      tester,
    ) async {
      final app = CookingTester(tester);
      final foods = (await tester.runAsync(
        () async => openFoodCatalogue('en'),
      ))!;
      await app.start(openFoods: (_) => foods);
      await app.tapLabel('Onion');
      await app.tapLabel('Grams');
      await app.type('160');
      await app.tapLabel('Put it in the pot');
      await app.tapLabel('Portions: more');
      final portion = find.bySemanticsLabel('One of 2 portions has 27 kcal');
      expect(portion, findsOneWidget);
      // The script looks for names that begin with its text, so only one part
      // of each page may.
      final weigh = find.bySemanticsLabel(RegExp('^Weigh the finished meal'));
      expect(weigh, findsNothing);
      expect(
        find.bySemanticsLabel(
          'Finished weight\nFor portions that aren’t the same size',
        ),
        findsOneWidget,
      );
      await app.tapLabel('See all values');
      expect(weigh, findsOneWidget);
      await app.tapLabel('Weigh the finished meal');
      expect(find.bySemanticsLabel('Type in the grams'), findsOneWidget);
      await app.type('150');
      expect(
        find.bySemanticsLabel(RegExp(r'^100 g of it have 36 kcal')),
        findsOneWidget,
      );
      await app.tapLabel('Done');
      // 54.4 kcal in 150 g.
      final weight = find.bySemanticsLabel(
        'Finished weight\n150 g, 36 kcal per 100 g',
      );
      expect(weight, findsOneWidget);
      await app.restart(openFoods: (_) => foods);
      await app.tapLabel('Go on with your meal\n1 food, 54 kcal so far');
      expect(portion, findsOneWidget);
      expect(weight, findsOneWidget);
      // The portion is in sight at once, the rest after scrolling once.
      setScreen(tester, size: const Size(411, 659));
      await tester.pumpAndSettle();
      final foot = tester.getRect(find.byType(AppButton).last).top;
      expect(tester.getRect(portion).bottom, lessThan(foot));
      await tester.dragFrom(
        const Offset(205, 305),
        const Offset(0, -731 * 0.35),
      );
      await tester.pumpAndSettle();
      for (final part in [
        weight,
        find.bySemanticsLabel('Onion\n160 g\n54 kcal'),
      ]) {
        expect(tester.getRect(part).top, greaterThan(0));
        expect(tester.getRect(part).top + 10, lessThan(foot));
      }
    });

    testWidgets('nothing on the pages promises what is not there', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      expect(shownTexts(tester), [
        'Macromamba',
        'What are you cooking?',
        'Butter, rice, chicken …',
        'Scan a package',
        'Pick what goes into the pot. The app adds it up.',
        'Cook',
        'Recipes',
        'My day',
        'More',
      ]);
      await app.cook({'Onion': 160});
      expect(shownTexts(tester), [
        'My meal',
        'One portion (the whole pot) has',
        '48',
        'kcal',
        'The calories come from',
        'Carbs',
        '8 g',
        'Fat',
        'less than 1 g', // 0.32
        'Protein',
        '2 g',
        'Other', // 5 of 48 kcal, mostly fibre
        'How many portions?',
        'Cooking for several days?',
        'See all values',
        'Finished weight',
        'For portions that aren’t the same size',
        'In the pot',
        '48 kcal',
        'Onion',
        '160 g',
        '48 kcal',
        'Add a note',
        'Add a food',
        'Save',
      ]);
      await app.tapText('Onion');
      expect(shownTexts(tester), [
        'Onion',
        'In the pot',
        'g',
        '48 kcal',
        // This food list has no weight of a piece.
        'Use pieces, spoons or cups',
        'Take it out',
        'Save',
      ]);
    });
  });

  group('how much', () {
    Future<CookingTester> open(WidgetTester tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      return app;
    }

    /// The text of the big button.
    String button(WidgetTester tester) =>
        tester.widget<AppButton>(find.byType(AppButton).last).text;

    testWidgets('begins empty, with the keyboard, and says what is missing', (
      tester,
    ) async {
      final app = await open(tester);
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, isEmpty);
      expect(field.focusNode!.hasFocus, isTrue);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(find.text('0'), findsNothing);
      expect(find.textContaining('That adds'), findsNothing);
      expect(button(tester), 'Type in the grams');

      // The button and the key of the keyboard lead back to the field.
      tester.testTextInput.hide();
      await app.tapText('Type in the grams');
      expect(tester.testTextInput.isVisible, isTrue);
      await app.enter();
      expect(find.byType(AmountPage), findsOneWidget);
      expect(app.store.writes, 0);
    });

    for (final (typed, says, problem) in [
      ('0', 'Type in more than 0 g', null),
      ('0,0', 'Type in more than 0 g', null),
      ('0.0001', 'Type in more than 0 g', null),
      ('   ', 'Type in the grams', null),
      ('-5', 'Check the grams', 'Only digits and one comma or point'),
      ('g', 'Check the grams', 'Only digits and one comma or point'),
      ('250 kg', 'Check the grams', 'Only digits and one comma or point'),
      ('01.000', 'Check the grams', 'Do you mean 1000 or 1?'),
      ('1.000 g', 'Check the grams', 'Do you mean 1000 or 1?'),
      ('a cup', 'Check the grams', 'Only digits and one comma or point'),
      ('1,5,5', 'Check the grams', 'Only digits and one comma or point'),
      ('1.500', 'Check the grams', 'Do you mean 1500 or 1.5?'),
      ('9' * 100, 'Check the grams', 'That number is too long'),
    ]) {
      final name = typed.length > 20 ? '${typed.length} digits' : typed;
      testWidgets('“$name” does not go into the pot', (tester) async {
        final app = await open(tester);
        await app.type(typed);
        expect(button(tester), says);
        if (problem == null) {
          expect(find.byType(AppNote), findsNothing);
        } else {
          expect(find.textContaining(problem), findsOneWidget);
        }
        expectNothingCutOff(tester);
        await app.tap(find.byType(AppButton).last);
        await app.enter();
        expect(find.byType(AmountPage), findsOneWidget);
        expect(app.store.writes, 0);
        expect(await app.stored(), isEmpty);
      });
    }

    for (final (typed, grams, kcal) in [
      ('162,5', '162.5 g', '49 kcal'), // 48.75
      ('162.5', '162.5 g', '49 kcal'),
      (' 160 ', '160 g', '48 kcal'),
      ('250 g', '250 g', '75 kcal'),
      ('250g', '250 g', '75 kcal'),
      ('162,5\u00a0g ', '162.5 g', '49 kcal'),
      ('0,5', '0.5 g', 'less than 1\u00a0kcal'), // 0.15
      ('250000', '250,000 g', '75,000 kcal'),
    ]) {
      testWidgets('“$typed” goes into the pot, without a comment', (
        tester,
      ) async {
        final app = await open(tester);
        await app.type(typed);
        expect(button(tester), 'Put it in the pot');
        expect(find.text('That adds'), findsOneWidget);
        expect(find.text(kcal), findsOneWidget);
        expect(find.byType(AppNote), findsNothing);
        await app.tapText('Put it in the pot');
        expect(find.byType(MealPage), findsOneWidget);
        expect(find.text(grams), findsOneWidget);
        expect(find.byType(AppNote), findsNothing);
        expectNothingCutOff(tester);
      });
    }

    testWidgets('plus and minus never reach 0 or below', (tester) async {
      final app = await open(tester);
      String typed() =>
          tester.widget<TextField>(find.byType(TextField)).controller!.text;
      await app.tapLabel('In grams: less');
      expect(typed(), isEmpty);
      await app.tapLabel('In grams: more');
      expect(typed(), '1');
      await app.tapLabel('In grams: less');
      await app.tapLabel('In grams: less');
      expect(typed(), '1');
      expect(button(tester), 'Put it in the pot');
      // What can't be read is not thrown away.
      await app.type('1.500');
      await app.tapLabel('In grams: more');
      expect(typed(), '1.500');
    });

    testWidgets('changing an amount to nothing is not accepted either', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Onion');
      for (final (typed, says) in [
        ('', 'Type in the grams'),
        ('0', 'Type in more than 0 g'),
        ('x', 'Check the grams'),
      ]) {
        await app.type(typed);
        expect(button(tester), says);
        await app.tap(find.byType(AppButton).last);
        expect(find.byType(IngredientPage), findsOneWidget);
      }
      expect(await app.stored(), ['Onion 160']);
    });

    testWidgets('touching the number selects it, so that typing replaces it', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Onion');
      await app.tap(find.byType(TextField));
      final controller = tester
          .widget<TextField>(find.byType(TextField))
          .controller!;
      expect(
        controller.selection,
        const TextSelection(baseOffset: 0, extentOffset: 3),
      );
    });
  });

  group('portions', () {
    testWidgets('any whole number from 1 to 999, nothing else', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Rice, dry': 2100});
      expect(find.text('7,350'), findsOneWidget);
      await app.setPortions(21);
      expect(find.text('350'), findsOneWidget);
      expect(await app.storedPortions(), [21]);

      final field = find.byType(TextField);
      for (final wrong in ['0', '1000', '2,5', '-3', 'four', '9' * 100]) {
        await app.type(wrong, into: field);
        expect(find.text('Any whole number from 1 to 999'), findsOneWidget);
        expect(find.text('One of 21 portions has'), findsOneWidget);
      }
      await app.type('', into: field);
      expect(find.byType(AppNote), findsNothing);
      expect(find.text('One of 21 portions has'), findsOneWidget);
      // Leaving the field shows the number that counts.
      await app.enter();
      expect(tester.widget<TextField>(field).controller!.text, '21');
      expect(await app.storedPortions(), [21]);

      await app.setPortions(999);
      await app.tapLabel('Portions: more');
      expect(await app.storedPortions(), [999]);
      await app.setPortions(1);
      await app.tapLabel('Portions: less');
      expect(await app.storedPortions(), [1]);
    });

    testWidgets('quick taps all count while the store is slow', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      app.store.slowly = Completer();
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.bySemanticsLabel('Portions: more'));
        await tester.pump();
      }
      expect(find.text('One of 6 portions has'), findsOneWidget);
      app.store.slowly!.complete();
      await app.finish();
      expect(await app.storedPortions(), [6]);
      expect(find.text('One of 6 portions has'), findsOneWidget);
    });
  });

  group('take out', () {
    testWidgets('and put back, in the old places', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook(chili);
      await app.setPortions(4);
      final before = shownTexts(tester);

      await app.tapText('Minced beef');
      await app.tapText('Take it out');
      expect(find.byType(MealPage), findsOneWidget);
      // (2,511.55 - 1,060) / 4
      expect(find.text('363'), findsOneWidget);
      await app.tapText('Onion');
      await app.tapText('Take it out');
      expect(find.text('Minced beef: taken out'), findsOneWidget);
      expect(find.text('Onion: taken out'), findsOneWidget);
      expect(await app.stored(), [
        'Minced beef 500 out',
        'Kidney beans 255',
        'Tomatoes, tin 400',
        'Onion 160 out',
        'Oil 20',
        'Rice, dry 250',
      ]);

      await app.tap(find.text('Put it back').first);
      await app.tap(find.text('Put it back').first);
      expect(shownTexts(tester), before);
      expect((await app.stored()).where((it) => it.endsWith('out')), isEmpty);
    });

    testWidgets('the last one: no number, no meal, and back again', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.setPortions(3);
      await app.tapText('Onion');
      await app.tapText('Take it out');
      expect(find.text('Nothing in the pot yet'), findsOneWidget);
      expect(find.textContaining('kcal'), findsNothing);
      expect(find.textContaining('unknown'), findsNothing);
      await app.tapText('Put it back');
      expect(find.text('16'), findsOneWidget);
      await app.tapText('Onion');
      await app.tapText('Take it out');

      await app.systemBack();
      expect(find.text('Go on with your meal'), findsNothing);
      expect(find.textContaining('Pick what goes'), findsOneWidget);
    });
  });

  group('what is not known', () {
    testWidgets('is said in every sum', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Mystery jam');
      expect(find.text('Calories unknown'), findsOneWidget);
      await app.type('50');
      expect(find.text('unknown'), findsOneWidget);
      await app.tapText('Put it in the pot');
      // Calories of the portion, the pot and the jam, carbs and protein; the
      // jam has 5 g of fat.
      expect(find.text('unknown'), findsNWidgets(5));
      expect(find.text('5 g'), findsOneWidget);
      expect(find.text('0'), findsNothing);
      await app.systemBack();
      expect(find.text('1 food\nCalories unknown'), findsOneWidget);

      await app.tapText('Go on with your meal');
      await app.tapText('Add a food');
      await app.pick('Onion', 160);
      expect(
        find.text('at least 48\u00a0kcal'),
        findsNWidgets(2),
      ); // and the pot
      expect(find.text('at least 8\u00a0g'), findsOneWidget);
      expect(find.text('at least 1\u00a0g'), findsOneWidget); // 1.92
      expect(find.text('5 g'), findsOneWidget); // 5 + 0.32
      await app.systemBack();
      expect(
        find.text('2 foods, at least 48\u00a0kcal so far'),
        findsOneWidget,
      );
    });

    testWidgets('traces are traces', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Mystery tea': 300});
      expect(find.text('traces'), findsNWidgets(6));
      expect(find.text('0'), findsNothing);
      expect(find.text('0 kcal'), findsNothing);
      expect(find.text('0 g'), findsNothing);
    });
  });

  group('quick double taps', () {
    /// Both taps arrive before the app has drawn anything.
    Future<void> twice(CookingTester app, Finder what) async {
      await app.tester.ensureVisible(what);
      await app.tester.pumpAndSettle();
      final place = app.tester.getCenter(what);
      await app.tester.tapAt(place);
      await app.tester.tapAt(place);
      await app.finish();
    }

    testWidgets('put in, change and take out once', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Rice, dry': 250});
      await twice(app, find.text('Add a food'));
      await app.type('Onion');
      await twice(app, find.text('Onion').last);
      await app.type('160');
      await twice(app, find.text('Put it in the pot'));
      expect(await app.stored(), ['Rice, dry 250', 'Onion 160']);
      expect(find.byType(MealPage), findsOneWidget);

      await twice(app, find.text('Onion'));
      await twice(app, find.bySemanticsLabel('In the pot: more'));
      await twice(app, find.text('Save'));
      expect(await app.stored(), ['Rice, dry 250', 'Onion 180']);
      expect(find.byType(MealPage), findsOneWidget);

      await twice(app, find.text('Onion'));
      await twice(app, find.text('Take it out'));
      expect(await app.stored(), ['Rice, dry 250', 'Onion 180 out']);
      await twice(app, find.text('Put it back'));
      expect(await app.stored(), ['Rice, dry 250', 'Onion 180']);
      expect(find.byType(MealPage), findsOneWidget);

      await twice(app, find.bySemanticsLabel('Back'));
      expect(find.byType(CookPage), findsOneWidget);
      await twice(app, find.text('Go on with your meal'));
      await app.systemBack();
      expect(find.text('Go on with your meal'), findsOneWidget);
    });

    testWidgets('of a screen reader open and close one page', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Rice, dry': 250, 'Onion': 160});
      // They reach a part without the touches that Flutter holds back while a
      // page is opening.
      Future<void> twice(Finder what) async {
        final node = tester.getSemantics(what);
        for (var i = 0; i < 2; i++) {
          node.owner!.performAction(node.id, SemanticsAction.tap);
        }
        await app.finish();
      }

      await twice(find.text('Onion'));
      expect(find.byType(IngredientPage), findsOneWidget);
      await twice(find.bySemanticsLabel('Back'));
      expect(find.byType(MealPage), findsOneWidget);
      await twice(find.text('Add a food'));
      await twice(find.bySemanticsLabel('Back'));
      expect(find.byType(MealPage), findsOneWidget);
    });

    testWidgets('also while the store takes long', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.type('160');
      app.store.slowly = Completer();
      for (var i = 0; i < 4; i++) {
        await tester.tap(find.text('Put it in the pot'));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await tester.testTextInput.receiveAction(TextInputAction.done);
      app.store.slowly!.complete();
      await app.finish();
      expect(app.store.writes, 1);
      expect(await app.stored(), ['Onion 160']);
      expect(find.byType(MealPage), findsOneWidget);
    });
  });

  group('back', () {
    testWidgets('from each page to the one before, nothing put in', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      for (final back in [app.systemBack, () => app.tapLabel('Back')]) {
        await app.tapLabel('Search for a food');
        await app.choose('Onion');
        await app.type('160');
        await back();
        expect(find.byType(SearchPage), findsOneWidget);
        // The search is as it was left.
        expect(find.text('Onion'), findsWidgets);
        await back();
        expect(find.textContaining('Pick what goes'), findsOneWidget);
      }
      expect(app.store.writes, 0);

      await app.cook({'Onion': 160});
      for (final back in [app.systemBack, () => app.tapLabel('Back')]) {
        await app.tapText('Onion');
        await back();
        expect(find.byType(MealPage), findsOneWidget);
        await app.tapText('Add a food');
        await back();
        expect(find.byType(MealPage), findsOneWidget);
        await back();
        expect(find.text('1 food, 48 kcal so far'), findsOneWidget);
        await app.tapText('Go on with your meal');
      }
      expect(await app.stored(), ['Onion 160']);
    });

    testWidgets('while it is being stored: the page waits', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Rice, dry': 250});
      await app.tapText('Add a food');
      await app.choose('Onion');
      await app.type('160');
      app.store.slowly = Completer();
      await tester.tap(find.text('Put it in the pot'));
      await tester.pump();
      await app.systemBack();
      expect(find.byType(AmountPage), findsOneWidget);
      await app.tapLabel('Back');
      expect(find.byType(AmountPage), findsOneWidget);
      app.store.slowly!.complete();
      await app.finish();
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('160 g'), findsOneWidget);
      expect(await app.stored(), ['Rice, dry 250', 'Onion 160']);
    });
  });

  testWidgets('turning the phone keeps what was typed', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.tapLabel('Search for a food');
    await app.choose('Onion');
    await app.type('16');
    for (final size in [const Size(640, 320), smallScreen]) {
      setScreen(tester, size: size);
      await app.finish();
      expectNothingCutOff(tester);
      expect(find.text('16'), findsOneWidget);
    }
    await app.tapText('Put it in the pot');
    await app.setPortions(3);
    setScreen(tester, size: const Size(640, 320));
    await app.finish();
    expectNothingCutOff(tester);
    expect(find.text('One of 3 portions has'), findsOneWidget);
    await app.tapText('Onion');
    await app.type('17');
    setScreen(tester, size: smallScreen);
    await app.finish();
    expect(find.text('17'), findsOneWidget);
    expect(await app.stored(), ['Onion 16']);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('with the keyboard open the amount and the button are reached, '
        'text ${(text * 100).round()} %', (tester) async {
      final app = CookingTester(tester);
      await app.start(size: smallScreen, text: text);
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await app.finish();
      const visible = Rect.fromLTWH(0, 0, 320, 380);
      final field = tester.getRect(find.byType(TextField));
      expect(visible.contains(field.center), isTrue, reason: '$field');
      await app.type('160');
      final button = find.text('Put it in the pot');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      expect(visible.contains(tester.getCenter(button)), isTrue);
      await app.tap(button);
      expect(await app.stored(), ['Onion 160']);
    });
  }

  group('a store that cannot write', () {
    const failed = 'We couldn’t save that. Nothing was changed. Try again.';

    testWidgets('loses and doubles nothing', (tester) async {
      final app = CookingTester(tester);
      await app.start();

      /// What [act] does fails, changes nothing and works the second time.
      Future<void> failsOnce(
        Future<void> Function() act,
        List<String> before,
        List<String> after,
      ) async {
        app.store.problem = StoreProblem.other;
        await act();
        expect(find.text(failed), findsOneWidget);
        expect(await app.stored(), before);
        app.store.problem = null;
        await act();
        expect(find.text(failed), findsNothing);
        expect(await app.stored(), after);
      }

      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.type('160');
      await failsOnce(() => app.tapText('Put it in the pot'), [], [
        'Onion 160',
      ]);
      await app.tapText('Add a food');
      await app.choose('Oil');
      await app.type('20');
      await failsOnce(
        () => app.tapText('Put it in the pot'),
        ['Onion 160'],
        ['Onion 160', 'Oil 20'],
      );
      await app.tapText('Oil');
      await app.type('30');
      await failsOnce(
        () => app.tapText('Save'),
        ['Onion 160', 'Oil 20'],
        ['Onion 160', 'Oil 30'],
      );
      await app.tapText('Oil');
      await failsOnce(
        () => app.tapText('Take it out'),
        ['Onion 160', 'Oil 30'],
        ['Onion 160', 'Oil 30 out'],
      );
      await failsOnce(
        () => app.tapText('Put it back'),
        ['Onion 160', 'Oil 30 out'],
        ['Onion 160', 'Oil 30'],
      );
      expect(find.byType(MealPage), findsOneWidget);
    });

    testWidgets('says that the phone is full', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Onion');
      app.store.problem = StoreProblem.diskFull;
      await app.type('170');
      await app.tapText('Save');
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      expect(find.text('170'), findsOneWidget);
    });

    testWidgets('the portions count and are stored with the next change', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      app.store.problem = StoreProblem.other;
      await app.setPortions(4);
      expect(find.text('One of 4 portions has'), findsOneWidget);
      expect(
        find.textContaining('It only counts until you close the app'),
        findsOneWidget,
      );
      expect(await app.storedPortions(), [1]);
      app.store.problem = null;
      await app.tapText('Onion');
      await app.type('200');
      await app.tapText('Save');
      expect(find.byType(AppNote), findsNothing);
      expect(await app.storedPortions(), [4]);
    });

    testWidgets('a meal that cannot be read is not put away unseen', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Rice, dry': 250});
      await tester.pumpWidget(const SizedBox());
      await tester.runAsync(app.store.real.close);
      await app.start(
        prepare: (store) => store.readProblem = StoreProblem.other,
      );
      expect(find.textContaining('we can’t read it'), findsOneWidget);

      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.type('160');
      await app.tapText('Put it in the pot');
      expect(find.text(failed), findsOneWidget);
      app.store.readProblem = null;
      await app.tapText('Put it in the pot');
      await app.tapText('Back to the meal before (1 food)');
      expect(find.text('Rice, dry'), findsOneWidget);
    });
  });

  testWidgets('something new puts the open meal away, and it can come back', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Rice, dry': 250, 'Oil': 20});
    await app.setPortions(4);
    await app.systemBack();
    expect(find.text('Or start something new'), findsOneWidget);
    await app.cook({'Onion': 160});
    expect(find.text('Rice, dry'), findsNothing);
    expect(find.text('One portion (the whole pot) has'), findsOneWidget);
    expect(await app.stored(), ['Onion 160']);

    app.store.problem = StoreProblem.other;
    await app.tapText('Back to the meal before (2 foods)');
    expect(find.textContaining('We couldn’t save that'), findsOneWidget);
    expect(find.text('Onion'), findsOneWidget);
    app.store.problem = null;
    await app.tapText('Back to the meal before (2 foods)');
    expect(find.text('One of 4 portions has'), findsOneWidget);
    expect(await app.stored(), ['Rice, dry 250', 'Oil 20']);
    await app.tapText('Back to the meal before (1 food)');
    expect(await app.stored(), ['Onion 160']);
    expect(await app.storedPortions(), [1]);
  });

  group('the meal before', () {
    const three = {'Rice, dry': 250, 'Oil': 20, 'Onion': 160};
    const back = 'Back to the meal before (3 foods)';

    Future<CookingTester> withTwo(WidgetTester tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook(three);
      await app.setPortions(4);
      await app.systemBack();
      await app.cook({'Tomatoes, tin': 400});
      return app;
    }

    Future<void> empty(CookingTester app) async {
      await app.tapText('Tomatoes, tin');
      await app.tapText('Take it out');
      expect(find.text('Nothing in the pot yet'), findsOneWidget);
    }

    testWidgets('is offered on the first page, behind an emptied one', (
      tester,
    ) async {
      final app = await withTwo(tester);
      await empty(app);
      expect(find.text(back), findsOneWidget);
      await app.systemBack();
      expect(find.text('Go on with your meal'), findsNothing);
      await app.tapText(back);
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('One of 4 portions has'), findsOneWidget);
      expect(await app.stored(), ['Rice, dry 250', 'Oil 20', 'Onion 160']);
      // The emptied one is nothing to go back to, and what was taken out of it
      // is not in this pot.
      expect(find.textContaining('Back to the meal before'), findsNothing);
      expect(find.text('Put it back'), findsNothing);
      await app.systemBack();
      expect(find.text('Go on with your meal'), findsOneWidget);
      expect(find.textContaining('Back to the meal before'), findsNothing);
    });

    testWidgets('survives that Android kills the app', (tester) async {
      final app = await withTwo(tester);
      await app.restart();
      expect(find.text('1 food, 84 kcal so far'), findsOneWidget);
      expect(find.text(back), findsOneWidget);
      await app.tapText('Go on with your meal');
      expect(find.text(back), findsOneWidget);
      await empty(app);
      await app.restart();
      await app.tapText(back);
      expect(find.text('One of 4 portions has'), findsOneWidget);
    });

    testWidgets('survives a second new meal after an emptied one', (
      tester,
    ) async {
      final app = await withTwo(tester);
      await empty(app);
      await app.systemBack();
      await app.cook({'Minced beef': 100});
      expect(find.text(back), findsOneWidget);
      await app.tapText(back);
      expect(await app.stored(), ['Rice, dry 250', 'Oil 20', 'Onion 160']);
      expect(find.text('Back to the meal before (1 food)'), findsOneWidget);
    });

    testWidgets('back and forth loses neither, from both pages', (
      tester,
    ) async {
      final app = await withTwo(tester);
      for (var i = 0; i < 3; i++) {
        await app.tapText(back);
        expect(await app.stored(), ['Rice, dry 250', 'Oil 20', 'Onion 160']);
        expect(await app.storedPortions(), [4]);
        await app.systemBack();
        await app.tapText('Back to the meal before (1 food)');
        expect(find.byType(MealPage), findsOneWidget);
        expect(await app.stored(), ['Tomatoes, tin 400']);
        expect(await app.storedPortions(), [1]);
      }
    });

    testWidgets('says on the first page if it could not be opened', (
      tester,
    ) async {
      final app = await withTwo(tester);
      await app.systemBack();
      app.store.problem = StoreProblem.other;
      await app.tapText(back);
      expect(find.byType(CookPage), findsOneWidget);
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store.problem = null;
      await app.tapText(back);
      expect(find.byType(MealPage), findsOneWidget);
      await app.systemBack();
      expect(find.textContaining('We couldn’t save that'), findsNothing);
    });

    testWidgets('what was taken out of the one cannot go into the other', (
      tester,
    ) async {
      final app = await withTwo(tester);
      await app.tapText('Add a food');
      await app.pick('Kidney beans', 255);
      await app.tapText('Kidney beans');
      await app.tapText('Take it out');
      expect(find.text('Put it back'), findsOneWidget);
      await app.tapText(back);
      expect(find.text('Put it back'), findsNothing);
      expect(find.text('Kidney beans: taken out'), findsNothing);
      await app.tapText('Back to the meal before (1 food)');
      expect(find.text('Put it back'), findsNothing);
    });

    testWidgets('portions typed at the last moment stay with their meal', (
      tester,
    ) async {
      final app = await withTwo(tester);
      final slowly = app.store.slowly = Completer();
      await tester.enterText(find.byType(TextField), '7');
      await tester.pump();
      await tester.ensureVisible(find.text(back));
      await tester.pump();
      await tester.tap(find.text(back));
      await tester.pump();
      app.store.slowly = null;
      slowly.complete();
      await app.finish();
      final field = find.byType(TextField);
      expect(tester.widget<TextField>(field).controller!.text, '4');
      expect(await app.storedPortions(), [4]);
      await app.tapText('Back to the meal before (1 food)');
      expect(await app.storedPortions(), [7]);
      expect(tester.widget<TextField>(field).controller!.text, '7');

      // And when something new begins.
      final again = app.store.slowly = Completer();
      await tester.enterText(field, '9');
      await tester.pump();
      await app.systemBack();
      await app.tapLabel('Search for a food');
      await app.choose('Oil');
      await app.type('5');
      await tester.tap(find.text('Put it in the pot'));
      await tester.pump();
      app.store.slowly = null;
      again.complete();
      await app.finish();
      expect(await app.storedPortions(), [1]);
      await app.tapText('Back to the meal before (1 food)');
      expect(await app.storedPortions(), [9]);
    });

    testWidgets('back does nothing while it is on its way', (tester) async {
      final app = await withTwo(tester);
      await tester.ensureVisible(find.text(back));
      await tester.pumpAndSettle();
      final slowly = app.store.slowly = Completer();
      await tester.tap(find.text(back));
      await tester.pump();
      await app.systemBack();
      await app.tapLabel('Back');
      await app.tapText('Add a food');
      await app.tapText('Tomatoes, tin');
      expect(find.byType(MealPage), findsOneWidget);
      slowly.complete();
      await app.finish();
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('Rice, dry'), findsOneWidget);
    });
  });

  testWidgets('the search says whether it begins a new meal', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.tapLabel('Search for a food');
    expect(find.text('Add a food'), findsOneWidget);
    await app.pick('Onion', 160);
    await app.tapText('Add a food');
    expect(find.text('Add a food'), findsOneWidget);
    expect(find.text('Start a new meal'), findsNothing);
    const stays =
        'Your open meal stays. You can go back to it for 4 weeks: after this '
        'it’s in the bin, under More.';
    expect(find.text(stays), findsNothing);
    await app.systemBack();
    await app.systemBack();
    await app.tapLabel('Search for a food');
    expect(find.text('Start a new meal'), findsOneWidget);
    expect(find.text('Add a food'), findsNothing);
    expect(find.text(stays), findsOneWidget);
    // It makes room for what is found.
    await app.type('Oil');
    expect(find.text(stays), findsNothing);
    await app.type('');
    setPhoneLanguages(tester, [const Locale('de')]);
    await app.finish();
    expect(find.text('Neues Essen anfangen'), findsOneWidget);
  });

  testWidgets('back while the first food is stored makes no second meal', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.tapLabel('Search for a food');
    await app.choose('Onion');
    await app.type('160');
    app.store.slowly = Completer();
    await tester.tap(find.text('Put it in the pot'));
    await tester.pump();
    for (var i = 0; i < 2; i++) {
      await app.systemBack();
      await app.tapLabel('Back');
    }
    expect(find.byType(AmountPage), findsOneWidget);
    app.store.slowly!.complete();
    await app.finish();
    expect(find.byType(MealPage), findsOneWidget);
    await app.tapText('Add a food');
    await app.pick('Oil', 20);
    expect(await app.stored(), ['Onion 160', 'Oil 20']);
    expect(find.textContaining('Back to the meal before'), findsNothing);
  });

  group('a changed amount', () {
    testWidgets('is kept by going back, if it is one', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      var grams = 200;
      for (final back in [app.systemBack, () => app.tapLabel('Back')]) {
        await app.tapText('Onion');
        await app.type('${++grams}');
        await back();
        expect(find.byType(MealPage), findsOneWidget);
        expect(find.text('$grams g'), findsOneWidget);
        expect(await app.stored(), ['Onion $grams']);
        for (final wrong in ['', '0', 'x', '1.500']) {
          await app.tapText('Onion');
          await app.type(wrong);
          await back();
          expect(find.byType(MealPage), findsOneWidget);
          expect(await app.stored(), ['Onion $grams']);
        }
      }
      // Looking changes nothing.
      final writes = app.store.writes;
      await app.tapText('Onion');
      await app.systemBack();
      expect(app.store.writes, writes);
    });

    testWidgets('that cannot be stored holds nobody back', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await app.tapText('Onion');
      await app.type('200');
      app.store.problem = StoreProblem.diskFull;
      await app.systemBack();
      expect(find.byType(IngredientPage), findsOneWidget);
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      // Another number is another try.
      await app.type('201');
      await app.systemBack();
      expect(find.byType(IngredientPage), findsOneWidget);
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
      expect(find.text('160 g'), findsOneWidget);
      expect(await app.stored(), ['Onion 160']);
    });
  });

  testWidgets('the heading of the pot has what the rows add up to', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(chili);
    await app.setPortions(4);
    final texts = shownTexts(tester);
    final pot = texts.indexOf('In the pot');
    expect(texts[pot + 1], '2,512 kcal');
    expect(texts.sublist(0, pot), contains('628'));
    int kcal(String text) => int.parse(text.replaceAll(RegExp('[^0-9]'), ''));
    final rows = [
      for (final it in texts.skip(pot + 2))
        if (it.endsWith(' kcal')) kcal(it),
    ];
    expect(rows, hasLength(6));
    expect(rows.reduce((a, b) => a + b), closeTo(2512, 3));
    final heading = tester
        .getSemantics(find.text('In the pot'))
        .getSemanticsData();
    expect(heading.label, 'In the pot\n2,512 kcal');
    expect(heading.flagsCollection.isHeader, isTrue);

    // It does not follow the portions, but what is taken out.
    await app.tapLabel('Portions: more');
    expect(find.text('2,512 kcal'), findsOneWidget);
    await app.tapText('Minced beef');
    await app.tapText('Take it out');
    expect(find.text('1,452 kcal'), findsOneWidget);
  });

  testWidgets('an ingredient has the arrow of what can be opened', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160, 'Oil': 20});
    Finder arrowOf(String food) => find.descendant(
      of: find.ancestor(of: find.text(food), matching: find.byType(AppRow)),
      matching: find.byWidgetPredicate(
        (it) => it is AppIcon && it.icon == AppIcons.next,
      ),
    );
    for (final (size, text) in [(pictureScreen, 1.0), (smallScreen, 2.0)]) {
      setScreen(tester, size: size, text: text);
      await tester.pumpAndSettle();
      for (final food in ['Onion', 'Oil']) {
        await tester.ensureVisible(find.text(food));
        expect(arrowOf(food), findsOneWidget);
        // Behind the calories, which stay in sight.
        final row = find.ancestor(
          of: find.text(food),
          matching: find.byType(AppRow),
        );
        final calories = find.descendant(
          of: row,
          matching: find.textContaining('kcal'),
        );
        expect(
          tester.getRect(arrowOf(food)).left,
          greaterThan(tester.getRect(calories).right),
        );
        expect(
          tester.getRect(arrowOf(food)).right,
          lessThanOrEqualTo(size.width),
        );
      }
      expectNothingCutOff(tester);
    }
    // Putting back opens nothing.
    await app.tapText('Oil');
    await app.tapText('Take it out');
    expect(arrowOf('Oil: taken out'), findsNothing);
    expect(arrowOf('Onion'), findsOneWidget);
  });

  testWidgets('the amount is said to be for the whole pot', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.tapLabel('Search for a food');
    await app.choose('Onion');
    expect(find.text('For the whole pot'), findsOneWidget);
  });

  testWidgets('carbs, fat and protein stand under their own names', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(chili);
    await app.setPortions(4);
    final texts = shownTexts(tester);
    for (final (name, grams) in [
      ('Carbs', '64 g'),
      ('Fat', '24 g'),
      ('Protein', '36 g'),
    ]) {
      expect(texts[texts.indexOf(name) + 1], grams);
    }
    // And the chart: calories of 4, 9 and 4 per gram.
    final shares = tester
        .widget<MealChartView>(find.byType(MealChartView))
        .shares;
    final expected = sharesOf(
      carbs: Amount.known(64.1),
      fat: Amount.known(24.1),
      protein: Amount.known(35.6),
    );
    final (KnownShares shown, KnownShares right) = (
      shares as KnownShares,
      expected as KnownShares,
    );
    expect(shown.carbs, closeTo(right.carbs, 0.02));
    expect(shown.fat, closeTo(right.fat, 0.02));
    expect(shown.protein, closeTo(right.protein, 0.02));
    expect((right.fat - right.protein).abs(), greaterThan(0.1));
  });

  testWidgets('the calories of wine come from its alcohol', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Dry wine': 200});
    final texts = shownTexts(tester);
    expect(texts[texts.indexOf('Alcohol') + 1], '17 g');
    expect(
      find.bySemanticsLabel(
        '2% of the calories from carbs, 0% from fat, 1% from '
        'protein, 97% from alcohol',
      ),
      findsOneWidget,
    );
  });

  testWidgets('the plus at the top adds to the same meal', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160});
    await app.tapLabel('Add another food');
    expect(find.byType(SearchPage), findsOneWidget);
    await app.pick('Oil', 20);
    expect(await app.stored(), ['Onion 160', 'Oil 20']);
  });

  testWidgets('the keyboard for grams has a decimal key, that for portions '
      'does not', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    TextInputType keyboard() =>
        tester.widget<TextField>(find.byType(TextField)).keyboardType;
    const grams = TextInputType.numberWithOptions(decimal: true);
    await app.tapLabel('Search for a food');
    await app.choose('Onion');
    expect(keyboard(), grams);
    await app.type('160');
    await app.tapText('Put it in the pot');
    expect(keyboard(), TextInputType.number);
    await app.tapText('Onion');
    expect(keyboard(), grams);
  });

  testWidgets('often used follows each change of the meal', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    // None of the usual foods for the start is in the made-up list.
    expect(find.text('Often used'), findsNothing);
    await app.cook({'Rice, dry': 250, 'Onion': 160});
    // What is in the pot already is not offered for it once more.
    await app.tapText('Add a food');
    expect(find.text('Often used'), findsNothing);
    await app.systemBack();
    await app.systemBack();
    // A new meal can have the same foods.
    await app.tapLabel('Search for a food');
    expect(find.text('Often used'), findsOneWidget);
    expect(find.text('Onion'), findsOneWidget);
    await app.systemBack();
    await app.tapText('Go on with your meal');
    await app.tapText('Onion');
    await app.tapText('Take it out');
    await app.systemBack();
    await app.tapLabel('Search for a food');
    expect(find.text('Rice, dry'), findsOneWidget);
    expect(find.text('Onion'), findsNothing);
  });

  testWidgets('another language, with the meal open', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 1160.5});
    for (final (language, title, food, grams) in [
      ('de', 'Mein Essen', 'Zwiebel', '1.160,5 g'),
      ('pl', null, 'Cebula', '1 160,5 g'),
      ('en', 'My meal', 'Onion', '1,160.5 g'),
    ]) {
      setPhoneLanguages(tester, [Locale(language)]);
      await app.finish();
      expect(find.byType(MealPage), findsOneWidget);
      if (title != null) expect(find.text(title), findsOneWidget);
      expect(find.text(food), findsOneWidget);
      expect(shownTexts(tester), contains(grams));
    }
    // The stored name stays the one it was put in with.
    expect(await app.stored(), ['Onion 1161']);
  });

  testWidgets('read out: the result, the fields and what was taken out', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160, 'Rice, dry': 250});
    await app.setPortions(4);
    SemanticsData data(Finder what) =>
        tester.getSemantics(what).getSemanticsData();
    // (48 + 875) / 4
    final result = data(
      find.bySemanticsLabel('One of 4 portions has 231 kcal'),
    );
    expect(result.flagsCollection.isLiveRegion, isTrue);
    final portions = data(find.byType(TextField));
    expect(portions.label, contains('Portions'));
    expect(portions.value, '4');
    expect(find.bySemanticsLabel('Add another food'), findsOneWidget);
    expect(
      data(find.text('Onion')).label.replaceAll('\n', ' '),
      'Onion 160 g 48 kcal',
    );

    await app.tapText('Onion');
    expect(data(find.byType(TextField)).label, contains('In the pot, g'));
    await app.tapText('Take it out');
    final out = data(find.text('Onion: taken out'));
    expect(out.flagsCollection.isLiveRegion, isTrue);
    expect(out.label.replaceAll('\n', ' '), 'Onion: taken out Put it back');
    expect(out.hasAction(SemanticsAction.tap), isTrue);
  });
}
