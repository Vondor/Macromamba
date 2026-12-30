// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/change_recipe_page.dart';
import 'package:macromamba/screens/food_info_page.dart';
import 'package:macromamba/screens/ingredient_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/my_foods_page.dart';
import 'package:macromamba/screens/own_food_form.dart';
import 'package:macromamba/screens/own_food_questions.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
  matching: find.byType(TextField),
);

const _calories = 'Calories in kcal';
const _carbs = 'Carbs in g';
const _fat = 'Fat in g';
const _protein = 'Protein in g';

/// What somebody does with own foods in the whole app.
extension on CookingTester {
  Future<void> fill(Map<String, String> fields) async {
    for (final MapEntry(key: label, value: text) in fields.entries) {
      await type(text, into: _field(label));
    }
  }

  String typed(String label) =>
      tester.widget<TextField>(_field(label)).controller!.text;

  Future<void> openMyFoods() async {
    await tapText('More');
    await tapText('My foods');
  }

  /// From My foods and back there.
  Future<void> addOwn(String name, Map<String, String> values) async {
    await tapLabel('Add your own food');
    await fill({'Name': name, ...values});
    await tapText('Save');
    expect(find.byType(OwnFoodForm), findsNothing);
  }

  /// Rows of the table food: name, values and whether in the bin.
  Future<List<String>> storedFoods() async => (await tester.runAsync(
    () async => [
      for (final row in await store.real.select(
        'SELECT * FROM food ORDER BY name',
      ))
        '${row['name']} ${row['nutrients']}'
            '${row['deleted_at'] == null ? '' : ' out'}',
    ],
  ))!;
}

const _pasta = {_calories: '341', _carbs: '40', _fat: '3,5', _protein: '32'};

void main() {
  String plain(String text) =>
      text.replaceAll(RegExp(r"[\u00a0\u202f\u2060]"), " ");

  List<String> macros(WidgetTester tester) {
    final it = tester.widget<MacroNumbers>(find.byType(MacroNumbers));
    return [plain(it.carbs), plain(it.fat), plain(it.protein)];
  }

  late FoodCatalogue real;
  setUpAll(() async {
    await loadFont();
    real = await openFoodCatalogue('en');
  });

  testWidgets('a food that is not in the list: add it, straight on to the '
      'amount, and all is there after a restart', (tester) async {
    final app = CookingTester(tester);
    await app.start(openFoods: (_) => real);
    await app.tapLabel('Search for a food');
    // Things are found, but not the right one.
    await app.type('pasta');
    expect(find.byType(AppRow), findsWidgets);
    await app.tapText('Not in the list? Add it yourself');
    expect(app.typed('Name'), 'Pasta');
    await app.systemBack();
    // Nothing is found at all.
    await app.type('protein pasta');
    await app.tapText('Add it yourself');
    expect(app.typed('Name'), 'Protein pasta');
    expect(find.text('My foods'), findsNothing);
    // The keyboard goes from field to field.
    expect(
      tester.widget<TextField>(_field(_calories)).focusNode!.hasFocus,
      isTrue,
    );
    for (final (label, text) in [
      (_calories, '341'),
      (_carbs, '40'),
      (_fat, '3,5'),
      (_protein, '32'),
    ]) {
      expect(
        tester.widget<TextField>(_field(label)).focusNode!.hasFocus,
        isTrue,
        reason: label,
      );
      tester.testTextInput.enterText(text);
      await tester.testTextInput.receiveAction(
        label == _protein ? TextInputAction.done : TextInputAction.next,
      );
      await app.finish();
    }
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.text('Protein pasta'), findsOneWidget);
    expect(find.text('Your own food'), findsOneWidget);
    expect(find.text('341 kcal per 100 g'), findsOneWidget);
    await app.type('250');
    await app.tapText('Put it in the pot');
    expect(find.byType(MealPage), findsOneWidget);
    expect(find.text('853'), findsWidgets);
    expect(await app.stored(), ['Protein pasta 250']);

    await app.restart(openFoods: (_) => real);
    expect(find.textContaining('853 kcal'), findsOneWidget);
    // Used once, so it is among the often used ones.
    await app.tapLabel('Search for a food');
    expect(find.text('Protein pasta\n(mine)'), findsOneWidget);
    await app.type('prote pas');
    final first = tester.widget<AppRow>(find.byType(AppRow).first);
    expect(first.title, 'Protein pasta');
    expect(find.widgetWithText(AppTag, 'mine'), findsOneWidget);
  });

  testWidgets('nothing found: the way on has the typed word', (tester) async {
    final app = CookingTester(tester);
    await app.start(openFoods: (_) => real);
    await app.tapLabel('Search for a food');
    await app.type('  zwackelmann bar ');
    expect(find.text('Nothing found for “zwackelmann bar”'), findsOneWidget);
    await app.tapText('Add it yourself');
    expect(app.typed('Name'), 'Zwackelmann bar');
    // Nothing was changed, so nothing is asked, and the search is as it was.
    await app.systemBack();
    expect(find.byType(LeaveFormPage), findsNothing);
    expect(find.byType(SearchPage), findsOneWidget);
    expect(find.text('Nothing found for “zwackelmann bar”'), findsOneWidget);
  });

  testWidgets('empty is unknown, 0 is 0, in the food and in the meal', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 100});
    await app.tapText('Add a food');
    await app.type('syrup');
    await app.tapText('Add it yourself');
    await app.fill({_calories: '250', _carbs: '60', _fat: '0'});
    expect(
      tester.widget<TextField>(_field(_protein)).decoration!.hintText,
      'unknown',
    );
    // 60 g of carbs and 250 kcal are taken as typed.
    await app.tapText('Save');
    expect(find.byType(DoubtsPage), findsNothing);
    await app.tapLabel('Where the values come from');
    expect(macros(tester), ['60.0 g', '0 g', 'unknown']);
    expect(find.text('You typed in the values.'), findsOneWidget);
    expect(find.textContaining('Max Rubner'), findsNothing);
    await app.systemBack();
    await app.type('100');
    await app.tapText('Put it in the pot');
    expect(macros(tester), ['65 g', 'less than 1 g', 'at least 1 g']);
    expect(
      (await app.storedFoods()).single,
      allOf(
        startsWith('Syrup {'),
        contains('"FAT":0'),
        contains('"PROT625":null'),
      ),
    );
  });

  testWidgets('comma and point are the same, and nonsense is no number', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.openMyFoods();
    await app.tapLabel('Add your own food');
    expect(find.text('Give it a name'), findsOneWidget);
    await app.tapText('Give it a name');
    expect(find.byType(OwnFoodForm), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Name')).focusNode!.hasFocus,
      isTrue,
    );
    await app.fill({'Name': '  Example oats ', _fat: '6,7', _protein: '12.5'});
    await app.fill({_carbs: '5x'});
    await app.tapText('Check the numbers');
    expect(await app.storedFoods(), isEmpty);
    expect(
      tester.widget<TextField>(_field(_carbs)).focusNode!.hasFocus,
      isTrue,
    );
    await app.fill({_carbs: '58,7 g', _calories: '370 kcal'});
    await app.tapText('Sugar, saturated fat, fibre, salt');
    await app.fill({'Sugar in g': '0,7', 'Salt in g': '0.01'});
    await app.tapText('Save');
    await app.restart();
    await app.openMyFoods();
    await app.tapText('Example oats');
    expect(
      [
        for (final it in [
          _calories, _carbs, _fat, _protein, //
          'Sugar in g', 'Saturated fat in g', 'Fibre in g', 'Salt in g',
        ])
          app.typed(it),
      ],
      ['370', '58.7', '6.7', '12.5', '0.7', '', '', '0.01'],
    );
  });

  group('numbers that look wrong', () {
    testWidgets('are asked about once and then stand', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.openMyFoods();
      await app.tapLabel('Add your own food');
      await app.fill({
        'Name': 'Example mix',
        _carbs: '60',
        _fat: '20',
        _protein: '25',
      });
      await app.tapText('Save');
      expect(find.byType(DoubtsPage), findsOneWidget);
      expect(find.textContaining('add up to 105 g'), findsOneWidget);
      await app.tapText('Check it again');
      expect(app.typed(_protein), '25');
      expect(await app.storedFoods(), isEmpty);
      app.store.problem = StoreProblem.other;
      await app.tapText('Save');
      await app.tapText('It’s right, save it');
      expect(find.byType(OwnFoodForm), findsOneWidget);
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      // Not asked a second time about the same numbers.
      app.store.problem = null;
      await app.tapText('Save');
      expect(find.byType(DoubtsPage), findsNothing);
      expect(find.byType(MyFoodsPage), findsOneWidget);
      expect(await app.storedFoods(), hasLength(1));
      // Nor when only the name changes.
      await app.tapText('Example mix');
      await app.fill({'Name': 'Example mixture'});
      await app.tapText('Save');
      expect(find.byType(DoubtsPage), findsNothing);
      expect(find.text('Example mixture'), findsOneWidget);
    });

    testWidgets('kilojoules get a hint and the right number', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.openMyFoods();
      await app.tapLabel('Add your own food');
      await app.fill({'Name': 'Example pasta', _calories: '142'});
      expect(find.textContaining('kilojoules'), findsNothing);
      await app.fill({_calories: '1427'});
      expect(find.textContaining('kilojoules'), findsOneWidget);
      await app.tapText('Convert it to 341 kcal');
      expect(app.typed(_calories), '341');
      expect(find.textContaining('kilojoules'), findsNothing);
      await app.tapText('Save');
      expect((await app.storedFoods()).single, contains('341'));
    });
  });

  testWidgets('a taken name is said, and allowed', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.openMyFoods();
    await app.addOwn('Example bar', {_calories: '400'});
    await app.tapLabel('Add your own food');
    const said =
        'You already have a food with this name. '
        'You can still save this one.';
    expect(find.text(said), findsNothing);
    await app.fill({'Name': 'example BAR', _calories: '410'});
    expect(find.text(said), findsOneWidget);
    await app.tapText('Save');
    expect(await app.storedFoods(), hasLength(2));
    // A food does not take its own name.
    await app.tapText('Example bar');
    await app.fill({'Name': 'Example barn'});
    expect(find.text(said), findsNothing);
  });

  testWidgets('a store that fails loses nothing that was typed', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.tapLabel('Search for a food');
    await app.type('example pasta');
    await app.tapText('Add it yourself');
    await app.fill(_pasta);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Save');
    expect(find.textContaining('Your phone is full'), findsOneWidget);
    for (final MapEntry(key: label, value: text) in _pasta.entries) {
      expect(app.typed(label), text);
    }
    expect(app.typed('Name'), 'Example pasta');
    expect(await app.storedFoods(), isEmpty);
    app.store.problem = null;
    await app.tapText('Save');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(await app.storedFoods(), hasLength(1));
  });

  testWidgets('back asks before it throws away what was typed', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.openMyFoods();
    await app.tapLabel('Add your own food');
    await app.fill({_calories: '341'});
    for (final goBack in [app.systemBack, () => app.tapLabel('Back')]) {
      await goBack();
      expect(find.byType(LeaveFormPage), findsOneWidget);
      await app.tapText('Go on typing');
      expect(app.typed(_calories), '341');
    }
    await app.systemBack();
    await app.tapText('Don’t save');
    expect(find.byType(MyFoodsPage), findsOneWidget);
    expect(find.text('No foods of your own yet'), findsOneWidget);
    expect(await app.storedFoods(), isEmpty);
  });

  testWidgets('two quick taps do one thing', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    Future<void> twice(Finder what) async {
      await tester.ensureVisible(what);
      await tester.pumpAndSettle();
      final place = tester.getCenter(what);
      final slowly = app.store.slowly = Completer();
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tapAt(place);
      await tester.pump(const Duration(milliseconds: 40));
      app.store.slowly = null;
      slowly.complete();
      await app.finish();
    }

    await app.openMyFoods();
    await twice(find.bySemanticsLabel('Add your own food').first);
    expect(find.byType(OwnFoodForm, skipOffstage: false), findsOneWidget);
    await app.fill({'Name': 'Example pasta', ..._pasta});
    await twice(find.text('Save'));
    expect(await app.storedFoods(), hasLength(1));
    expect(find.byType(MyFoodsPage), findsOneWidget);
    // The second tap may land on the question; it does not answer it.
    await app.tapLabel('Add your own food');
    await app.fill({
      'Name': 'Too much', _carbs: '60', _fat: '30', _protein: '30', //
    });
    await twice(find.text('Save'));
    expect(await app.storedFoods(), hasLength(1));
    await app.tapText(
      find.byType(DoubtsPage).evaluate().isEmpty
          ? 'Save'
          : 'It’s right, save it',
    );
    if (find.byType(DoubtsPage).evaluate().isNotEmpty) {
      await app.tapText('It’s right, save it');
    }
    expect(await app.storedFoods(), hasLength(2));
    // The amount page is there once.
    await app.systemBack();
    await app.tapText('Cook');
    await app.tapLabel('Search for a food');
    await app.type('example pasta');
    await twice(find.widgetWithText(AppRow, 'Example pasta'));
    expect(find.byType(AmountPage, skipOffstage: false), findsOneWidget);
  });

  group('copying a food of the app', () {
    testWidgets('leaves the original, and says where it comes from', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start(openFoods: (_) => real);
      await app.tapLabel('Search for a food');
      await app.type('butter');
      await app.tap(find.widgetWithText(AppRow, 'Butter').first);
      await app.type('20');
      await app.tapLabel('Where the values come from');
      await app.tapText('Copy and change');
      expect(app.typed('Name'), 'Butter (copy)');
      expect(app.typed(_calories), '747');
      expect(
        find.text('Vitamins and minerals stay as they are.'),
        findsOneWidget,
      );
      await app.fill({'Name': 'My butter', _calories: '720'});
      await app.tapText('Save');
      // It takes the place of the food; what was typed is still there.
      expect(find.byType(AmountPage), findsOneWidget);
      expect(find.text('My butter'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(find.textContaining('144 kcal'), findsOneWidget);
      await app.tapLabel('Where the values come from');
      expect(find.text('Copied from “Butter”, changed by you'), findsOneWidget);
      // The values are still mostly theirs.
      expect(find.textContaining('Max Rubner'), findsWidgets);
      await app.systemBack();
      await app.tapText('Put it in the pot');
      expect(await app.stored(), ['My butter 20']);

      await app.tapText('Add a food');
      await app.type('butter');
      final titles = [
        for (final it in tester.widgetList<AppRow>(find.byType(AppRow)))
          (it.title, it.text),
      ];
      expect(titles.first.$1, 'Butter');
      expect(titles.first.$2, contains('747 kcal'));
      expect(titles.map((it) => it.$1), contains('My butter'));
    });

    testWidgets('from the pot swaps it there; grams and finished weight stay', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160, 'Rice, dry': 250});
      await app.tapText('Finished weight');
      await app.type('800');
      await app.tapText('Done');
      await app.tapText('Onion');
      await app.tapLabel('Where the values come from');
      await app.tapText('Copy and change');
      await app.fill({_calories: '40'});
      await app.tapText('Save');
      expect(find.byType(IngredientPage), findsOneWidget);
      expect(find.text('Onion (copy)'), findsOneWidget);
      await app.systemBack();
      expect(await app.stored(), ['Onion (copy) 160', 'Rice, dry 250']);
      expect(find.text('64 kcal'), findsOneWidget);
      expect(find.textContaining('800 g'), findsWidgets);
    });
  });

  group('changing a food', () {
    Future<CookingTester> withRecipeAndMeal(WidgetTester tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.openMyFoods();
      await app.addOwn('Example pasta', _pasta);
      await app.systemBack();
      await app.tapText('Cook');
      await app.cook({'Example pasta': 200, 'Onion': 100});
      await app.tapText('Finished weight');
      await app.type('650');
      await app.tapText('Done');
      await app.tapText('Save');
      await app.type('Lunch');
      await app.enter();
      await app.systemBack();
      await app.tapText('Cook');
      await app.cook({'Example pasta': 100});
      return app;
    }

    testWidgets('says what it is in and changes it there, now and after a '
        'restart', (tester) async {
      final app = await withRecipeAndMeal(tester);
      expect(find.text('341'), findsWidgets);
      await app.tapText('Example pasta');
      await app.tapLabel('Where the values come from');
      await app.tapText('Change');
      await app.fill({'Name': 'Example pasta, red', _calories: '350'});
      await app.tapText('Save');
      expect(find.byType(FoodUsedPage), findsOneWidget);
      expect(
        find.text('This food is in your open meal and 1 recipe'),
        findsOneWidget,
      );
      expect(find.text('Lunch'), findsOneWidget);
      // A failure keeps the question and all that was typed.
      app.store.problem = StoreProblem.other;
      await app.tapText('Change it everywhere');
      expect(find.byType(FoodUsedPage), findsOneWidget);
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Cancel');
      expect(app.typed(_calories), '350');
      await app.tapText('Save');
      await app.tapText('Change it everywhere');
      expect(find.byType(OwnFoodInfoPage), findsOneWidget);
      expect(find.text('350'), findsOneWidget);
      await app.systemBack();
      expect(find.text('Example pasta, red'), findsOneWidget);
      await app.systemBack();
      expect(find.text('350'), findsWidgets);

      Future<void> look() async {
        await app.tapText('Recipes');
        await app.tapText('Lunch');
        expect(find.byType(RecipePage), findsOneWidget);
        expect(find.text('Example pasta, red'), findsOneWidget);
        expect(find.text('700 kcal'), findsOneWidget);
        expect(find.textContaining('650 g'), findsWidgets);
        // A new value is no change of the recipe that somebody has begun.
        expect(find.text('Go on changing it'), findsNothing);
      }

      await app.systemBack();
      await look();
      await app.restart();
      expect(find.textContaining('350 kcal'), findsOneWidget);
      await look();
    });

    testWidgets('as a new food leaves recipe and meal alone', (tester) async {
      final app = await withRecipeAndMeal(tester);
      await app.systemBack();
      await app.openMyFoods();
      await app.tapText('Example pasta');
      await app.fill({'Name': 'Another pasta', _calories: '350'});
      await app.tapText('Save');
      await app.tapText('Save as a new food');
      expect(find.byType(MyFoodsPage), findsOneWidget);
      expect(find.text('Example pasta'), findsOneWidget);
      expect(find.text('Another pasta'), findsOneWidget);
      expect(find.text('350 kcal per 100 g, copied'), findsOneWidget);
      expect(await app.stored(), [
        'Example pasta 200',
        'Onion 100',
        'Example pasta 100',
      ]);
    });

    testWidgets('while a recipe with it is being changed', (tester) async {
      final app = await withRecipeAndMeal(tester);
      await app.systemBack();
      await app.tapText('Recipes');
      await app.tapText('Lunch');
      await app.tapText('Change');
      await app.tapText('Onion');
      await app.type('120');
      await app.tapText('Save');
      expect(find.byType(ChangeRecipePage), findsOneWidget);
      await app.tapText('Example pasta');
      await app.tapLabel('Where the values come from');
      await app.tapText('Change');
      await app.fill({_calories: '350'});
      await app.tapText('Save');
      await app.tapText('Change it everywhere');
      await app.systemBack();
      await app.systemBack();
      expect(find.byType(ChangeRecipePage), findsOneWidget);
      expect(find.text('700 kcal'), findsOneWidget);
      // The question what to keep names only what the user changed here.
      await app.systemBack();
      expect(find.textContaining('Onion'), findsWidgets);
      expect(find.textContaining('Example pasta'), findsNothing);
      await app.tapText('Go on cooking');
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('120 g'), findsOneWidget);
      expect(find.text('700 kcal'), findsOneWidget);
    });
  });

  group('deleting a food', () {
    testWidgets('leaves the meal that is open and the recipe being changed, '
        'and can be undone', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.openMyFoods();
      await app.addOwn('Example pasta', _pasta);
      await app.addOwn('Another food', {_calories: '100'});
      await app.systemBack();
      await app.tapText('Cook');
      await app.cook({'Example pasta': 200});
      await app.tapText('Save');
      await app.type('Lunch');
      await app.enter();
      await app.tapText('Change');
      await app.tapText('Example pasta');
      await app.type('300');
      await app.tapText('Save');
      await app.restart();
      await app.cook({'Example pasta': 100});
      await app.systemBack();

      await app.openMyFoods();
      await app.tapText('Example pasta');
      await app.tapText('Delete');
      expect(find.byType(DeleteFoodPage), findsOneWidget);
      expect(
        find.text(
          'This food is in your open meal and 1 recipe. '
          'There it stays, with its name and values.',
        ),
        findsOneWidget,
      );
      await app.tapText('Keep it');
      expect(find.byType(OwnFoodForm), findsOneWidget);
      await app.tapText('Delete');
      app.store.problem = StoreProblem.other;
      await app.tapText('Delete');
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Delete');
      expect(find.byType(MyFoodsPage), findsOneWidget);
      expect(find.text('Example pasta: deleted'), findsOneWidget);
      expect((await app.storedFoods()).last, endsWith(' out'));

      // Undo, and away for good.
      app.store.problem = StoreProblem.other;
      await app.tapText('Undo');
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Undo');
      expect(find.text('Undo'), findsNothing);
      expect((await app.storedFoods()).last, isNot(endsWith(' out')));
      await app.tapText('Example pasta');
      await app.tapText('Delete');
      await app.tapText('Delete');
      await app.restart();

      expect(find.textContaining('341 kcal'), findsOneWidget);
      await app.tapText('Go on with your meal');
      await app.tapText('Example pasta');
      await app.tapLabel('Where the values come from');
      expect(
        find.text('You deleted this food. Here it keeps its name and values.'),
        findsOneWidget,
      );
      expect(find.text('Change'), findsNothing);
      await app.systemBack();
      await app.systemBack();
      await app.tapText('Add a food');
      expect(find.textContaining('Example pasta'), findsNothing);
      await app.type('example pasta');
      expect(find.widgetWithText(AppRow, 'Example pasta'), findsNothing);
      await app.systemBack();
      await app.systemBack();
      await app.tapText('Recipes');
      await app.tapText('Lunch');
      expect(find.text('682 kcal'), findsWidgets);
    });
  });

  testWidgets('My foods: found, picked for a meal, and none', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.openMyFoods();
    expect(find.text('No foods of your own yet'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await app.tap(find.widgetWithText(AppButton, 'Add your own food'));
    await app.fill({'Name': 'Example pasta', ..._pasta});
    await app.tapText('Save');
    await app.addOwn('Zwackelmann bar', {_calories: '400'});
    await app.addOwn('Another food', {});
    List<String> titles() => [
      for (final it in tester.widgetList<AppRow>(find.byType(AppRow))) it.title,
    ];
    expect(titles(), ['Another food', 'Example pasta', 'Zwackelmann bar']);
    expect(find.textContaining('unknown'), findsOneWidget);
    await app.type('zwack');
    expect(titles(), ['Zwackelmann bar']);
    await app.type('quillbert');
    expect(titles(), ['Add it yourself']);
    await app.tapText('Add it yourself');
    expect(app.typed('Name'), 'Quillbert');
    await app.systemBack();
    await app.systemBack();
    expect(
      tester.widget<AppRow>(find.widgetWithText(AppRow, 'My foods')).value,
      '3',
    );
    // From the search a tap picks.
    await app.tapText('Cook');
    await app.tapLabel('Search for a food');
    await app.tapText('My foods');
    await app.tapText('Example pasta');
    expect(find.byType(AmountPage), findsOneWidget);
    await app.type('100');
    await app.tapText('Put it in the pot');
    expect(await app.stored(), ['Example pasta 100']);
    // So does adding one there.
    await app.tapText('Add a food');
    await app.tapText('My foods');
    await app.tapLabel('Add your own food');
    await app.fill({'Name': 'Fourth', _calories: '10'});
    await app.tapText('Save');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.text('Fourth'), findsOneWidget);
  });

  testWidgets('own foods that can’t be read are said to be missing', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.openMyFoods();
    await app.addOwn('Example pasta', _pasta);
    await app.restart(
      prepare: (store) => store.readProblem = StoreProblem.other,
    );
    await app.tapLabel('Search for a food');
    await app.type('onion');
    expect(find.text('Onion'), findsOneWidget);
    expect(find.textContaining('your own foods right now'), findsOneWidget);
    app.store.readProblem = null;
    await app.tapText('Try again');
    expect(find.textContaining('your own foods right now'), findsNothing);
    await app.type('example pasta');
    expect(find.widgetWithText(AppRow, 'Example pasta'), findsOneWidget);
  });
}
