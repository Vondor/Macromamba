// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/platform/barcode_camera.dart';
import 'package:macromamba/screens/add_eaten_page.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/day_page.dart';
import 'package:macromamba/screens/eaten_page.dart';
import 'package:macromamba/screens/scan_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'scan_harness.dart';

/// From a package that was just eaten to the entry of the day, in the whole
/// app, by hand.
void main() {
  setUpAll(loadFont);

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
    matching: find.byType(TextField),
  );
  bool shows(String text) => find.textContaining(text).evaluate().isNotEmpty;

  Future<ScanTester> start(WidgetTester tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start(openFoods: kitchenFoods);
    await app.tapTab('My day');
    return app;
  }

  Future<List<String>> logged(ScanTester app) async {
    final rows = [...await app.rows('day_entry')]
      ..sort(
        (a, b) => (a['change_no']! as int).compareTo(b['change_no']! as int),
      );
    return [
      for (final it in rows)
        '${it['kind']} ${it['name']} ${it['amount']} ${it['unit']}',
    ];
  }

  /// Whatever was scanned for the day, the tab Cook never hears of it.
  Future<void> expectOnDay(ScanTester app, List<String> entries) async {
    expect(find.byType(DayPage), findsOneWidget);
    expect(await logged(app), entries);
    expect(await app.stored(), isEmpty);
    expect(app.camerasOn, 0);
  }

  Future<void> scanPackage(ScanTester app) async {
    await app.tapText('I ate something');
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
  }

  Future<void> eatBiscuits(ScanTester app) async {
    await scanPackage(app);
    await app.tapText('Yes, that’s right');
    await app.type('50');
    await app.tapText('Add to my day');
  }

  Finder again() => find.bySemanticsLabel('Oat biscuits: again');

  testWidgets('a new package takes 4 taps, a known one 3, and once more 2', (
    tester,
  ) async {
    final app = await start(tester);
    app.taps = 0;
    await app.tapText('I ate something');
    await app.tapText('Scan a package');
    // What is sent is said before anything is.
    expect(shows('The number on the package goes to Open Food Facts'), isTrue);
    expect(app.list.asked, isEmpty);
    await app.scan(oatBarcode);
    expect(shows(openFoodFactsAddress), isTrue);
    expect(await app.rows('product'), isEmpty);
    await app.tapText('Yes, that’s right');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.text('Open Food Facts'), findsOneWidget);
    expect(find.text('Put it in the pot'), findsNothing);
    await app.type('50');
    await app.tapText('Add to my day');
    expect(app.taps, 4);
    await expectOnDay(app, ['product Oat biscuits 50.0 g']);
    // Half of 452.
    expect(find.text('226 kcal'), findsOneWidget);

    await app.restart(openFoods: kitchenFoods);
    await app.tapTab('My day');
    app.taps = 0;
    await scanPackage(app);
    expect(find.byType(AmountPage), findsOneWidget);
    expect(app.list.asked, [oatBarcode]);
    // The amount from last time.
    expect(find.text('50'), findsOneWidget);
    await app.type('30');
    await app.tapText('Add to my day');
    expect(app.taps, 3);

    app.taps = 0;
    await app.tapText('I ate something');
    await app.tap(again());
    expect(app.taps, 2);
    await expectOnDay(app, [
      'product Oat biscuits 50.0 g',
      'product Oat biscuits 30.0 g',
      'product Oat biscuits 30.0 g',
    ]);
  });

  testWidgets('in pieces, once the product has a weight for one', (
    tester,
  ) async {
    final app = await start(tester);
    await eatBiscuits(app);
    await tester.runAsync(
      () => app.store.real.write(
        (change) => change.insert(SyncedTable.unitWeight, {
          'unit': 'piece',
          'food_source': Product.sourceName,
          'food_key': Product.keyOf(oatBarcode),
          'grams': 12.5,
        }),
      ),
    );
    await app.restart(openFoods: kitchenFoods);
    await app.tapTab('My day');
    app.taps = 0;
    await scanPackage(app);
    // Last time it was in grams.
    await app.tapText('1 piece');
    await app.tapText('Add to my day');
    expect(app.taps, 4);
    app.taps = 0;
    await scanPackage(app);
    await app.tapText('Add to my day');
    expect(app.taps, 3);
    await expectOnDay(app, [
      'product Oat biscuits 50.0 g',
      'product Oat biscuits 1.0 piece',
      'product Oat biscuits 1.0 piece',
    ]);
  });

  testWidgets('from the search of a single food, before and after typing', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.type('made-up thing');
    await app.tapText('Scan a package');
    await app.systemBack();
    expect(find.byType(SearchPage), findsOneWidget);
    await app.type('');
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.type('50');
    await app.tapText('Add to my day');
    await expectOnDay(app, ['product Oat biscuits 50.0 g']);

    // From now on it is offered there, and found by its name.
    await app.tapText('I ate something');
    await app.tapText('A single food');
    expect(find.text('Oat biscuits\n(scanned)'), findsOneWidget);
    await app.choose('Oat biscuits');
    await app.tapText('Add to my day');
    await expectOnDay(app, [
      'product Oat biscuits 50.0 g',
      'product Oat biscuits 50.0 g',
    ]);
  });

  for (final (name, answer) in <(String, Lookup)>[
    ('not known', const ProductMissing()),
    ('without values', const ProductWithoutValues()),
    for (final it in LookupProblem.values) (it.name, LookupFailed(it)),
  ]) {
    testWidgets('a package that is no help ($name) still gets into the day', (
      tester,
    ) async {
      final app = await start(tester);
      app.list.answers[oatBarcode] = answer;
      await scanPackage(app);
      await app.tapText('Just guess the calories');
      expect(find.byType(EatenPage), findsOneWidget);
      await app.tapText('400');
      await app.tapText('Add to my day');
      await expectOnDay(app, ['number Meal 400.0 kcal']);

      await scanPackage(app);
      final typeIn = find.text('Type it in');
      await app.tap(
        typeIn.evaluate().isEmpty ? find.text('Type it in myself') : typeIn,
      );
      await app.type('Rusks', into: field('Name'));
      await app.type('400', into: field('Calories in kcal'));
      await app.tapText('per 100 g');
      await app.tapText('Save');
      expect(find.byType(AmountPage), findsOneWidget);
      await app.type('25');
      await app.tapText('Add to my day');
      await expectOnDay(app, ['number Meal 400.0 kcal', 'own Rusks 25.0 g']);

      // The next time the package is known.
      app.taps = 0;
      await scanPackage(app);
      await app.tapText('Add to my day');
      expect(app.taps, 3);
      expect(app.list.asked, hasLength(2));
    });
  }

  testWidgets('without the internet the search leads to the day', (
    tester,
  ) async {
    final app = await start(tester);
    app.list.answers[oatBarcode] = const LookupFailed(LookupProblem.offline);
    await scanPackage(app);
    await app.tapText('Search the food list');
    expect(find.byType(SearchPage), findsOneWidget);
    await app.choose('Minced beef');
    await app.type('20');
    await app.tapText('Add to my day');
    await expectOnDay(app, ['basic Minced beef 20.0 g']);
  });

  testWidgets('without the camera: the search, or typing the number', (
    tester,
  ) async {
    final app = await start(tester);
    app.problem = CameraProblem.denied;
    await app.tapText('I ate something');
    await app.tapText('Scan a package');
    await app.tapText('Search the food list');
    expect(find.byType(SearchPage), findsOneWidget);
    expect(find.text('Which food?'), findsOneWidget);
    await app.systemBack();
    expect(find.byType(AddEatenPage), findsOneWidget);

    await app.tapText('Scan a package');
    await app.tapText('Type the number instead');
    expect(shows('The number on the package goes to Open Food Facts'), isTrue);
    await app.type(oatBarcode);
    await app.tapText('Look it up');
    await app.tapText('Yes, that’s right');
    await app.type('50');
    await app.tapText('Add to my day');
    await expectOnDay(app, ['product Oat biscuits 50.0 g']);
  });

  testWidgets('back leads to where the scan began', (tester) async {
    final app = await start(tester);
    await app.tapText('I ate something');
    await app.tapText('Scan a package');
    await app.systemBack();
    expect(find.byType(AddEatenPage), findsOneWidget);
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.systemBack();
    expect(find.byType(AddEatenPage), findsOneWidget);
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.systemBack();
    expect(find.byType(AddEatenPage), findsOneWidget);
    expect(find.byType(ScanPage, skipOffstage: false), findsNothing);
    await app.systemBack();
    await expectOnDay(app, []);
  });

  testWidgets('a meal that is open on the tab Cook stays as it is, and there '
      'nothing speaks of a guess', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.cook({'Onion': 100});
    await app.tapText('Add a food');
    await app.tapText('Scan a package');
    await app.scan('2900000000025');
    expect(find.text('Type it in'), findsOneWidget);
    expect(find.text('Just guess the calories'), findsNothing);
    for (var i = 0; i < 3; i++) {
      await app.systemBack();
    }
    await app.tapTab('My day');
    await eatBiscuits(app);
    expect(find.byType(DayPage), findsOneWidget);
    expect(await app.stored(), ['Onion 100']);
  });

  testWidgets('corrected on the way to the day', (tester) async {
    final app = await start(tester);
    await scanPackage(app);
    await app.tapText('Correct it');
    await app.type('440', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.type('50');
    await app.tapText('Add to my day');
    await expectOnDay(app, ['own Oat biscuits 50.0 g']);
    expect(find.text('220 kcal'), findsOneWidget);
  });

  testWidgets('"Again" has the values of a later correction', (tester) async {
    final app = await start(tester);
    await eatBiscuits(app);
    await app.tapTab('More');
    await app.tapText('My foods');
    await app.tapText('Oat biscuits');
    await app.tapText('Correct it');
    await app.type('440', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    // What was logged stays as it was.
    expect(find.text('226 kcal'), findsOneWidget);
    await app.tapText('I ate something');
    expect(find.text('50 g, 220 kcal'), findsOneWidget);
    await app.tap(again());
    await expectOnDay(app, [
      'product Oat biscuits 50.0 g',
      'own Oat biscuits 50.0 g',
    ]);

    // It is one thing, also when it is scanned again.
    await scanPackage(app);
    expect(find.text('Your own food'), findsOneWidget);
    expect(find.text('50'), findsOneWidget);
    await app.tapText('Add to my day');
    await app.tapText('I ate something');
    expect(again(), findsOneWidget);
  });

  testWidgets('a product without calories is unknown, never 0', (tester) async {
    final app = await start(tester);
    app.knows(
      found(
        sets: [
          inputSet(nutrients({'proteins': 8})),
        ],
      ),
    );
    await eatBiscuits(app);
    expect(find.bySemanticsLabel('Eaten so far unknown'), findsOneWidget);
    await app.tapText('I ate something');
    expect(find.text('50 g, calories unknown'), findsOneWidget);
    expect(find.textContaining(RegExp(r'\b0\skcal')), findsNothing);
  });

  testWidgets('two quick taps log it once', (tester) async {
    final app = await start(tester);
    await scanPackage(app);
    await app.tapText('Yes, that’s right');
    await app.type('50');
    final button = tester.getCenter(find.text('Add to my day'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(button);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(button);
    await app.finish();
    await expectOnDay(app, ['product Oat biscuits 50.0 g']);
  });
}
