// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/start_page.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/units.dart';
import 'package:macromamba/widgets/app_field.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'gym_harness.dart';
import 'pots_harness.dart';
import 'receive_harness.dart';
import 'scale_harness.dart';

String _shown() => find
    .byType(RichText)
    .evaluate()
    .map((it) => (it.renderObject! as RenderParagraph).text.toPlainText())
    .join(' | ')
    .replaceAll('\u00a0', ' ');

String _field(WidgetTester tester, {bool isLast = false}) {
  final fields = find.byType(EditableText);
  return tester
      .widget<EditableText>(isLast ? fields.last : fields.first)
      .controller
      .text;
}

/// Ounces, pounds and US cups on the pages (step M3.8). What is stored is
/// metric.
void main() {
  setUpAll(loadFont);

  Future<CookingTester> open(
    WidgetTester tester, {
    Units units = Units.us,
    String language = 'en',
  }) async {
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    await tester.runAsync(
      () => app.store.real.writeSetting(SettingKey.units, units.name),
    );
    await app.restart(openFoods: kitchenFoods, language: language);
    return app;
  }

  /// As in the settings, but while another page is open.
  Future<void> change(CookingTester app, Units units) async {
    // Written outside the test's own clock.
    unawaited(
      app.tester
          .widget<StartPage>(find.byType(StartPage, skipOffstage: false))
          .settings
          .setUnits(units),
    );
    await app.finish();
  }

  /// To the page for the amount of a new [food].
  Future<void> add(CookingTester app, String food, {bool isFirst = true}) =>
      (isFirst ? app.tapLabel('Search for a food') : app.tapText('Add a food'))
          .then((_) => app.choose(food));

  testWidgets('ounces and pounds are stored in grams and come back', (
    tester,
  ) async {
    final app = await open(tester);
    await add(app, 'Minced beef');
    expect(_shown(), contains('per 100 g (3.5 oz)'));
    expect(find.text('Ounces'), findsOne);
    expect(find.text('In ounces'), findsOne);
    await app.type('8');
    await app.tapText('Put it in the pot');
    expect(await app.storedAmounts(), ['Minced beef: 226.796 g = 226.796 g']);
    expect(_shown(), contains('8 oz'));

    await app.tapText('Minced beef');
    expect(_field(tester), '8');
    await app.tapText('Pounds');
    expect(_field(tester), '0.5');
    await app.type('1');
    await app.tapText('Save');
    expect((await app.storedAmounts()).single, endsWith('= 453.592 g'));
    expect(_shown(), contains('1 lb'));
    await app.tapText('Minced beef');
    expect(_field(tester), '16');
    await app.type('20');
    expect(_shown(), contains('1 lb 4 oz'));
    await app.tapText('Save');
    expect(_shown(), contains('1 lb 4 oz'));
  });

  testWidgets('the decimal comma counts in German', (tester) async {
    final app = await open(tester, language: 'de');
    await app.tapLabel('Lebensmittel suchen');
    await app.choose('Hackfleisch');
    await app.type('8,25');
    await app.tapText('Ab in den Topf');
    expect((await app.storedAmounts()).single, endsWith('= 233.884 g'));
    expect(_shown(), contains('8,3 oz'));
    await app.tapText('Hackfleisch');
    expect(_field(tester), '8,25');
  });

  testWidgets('a US cup is smaller, and reads as 1 cup again', (tester) async {
    final app = await open(tester);
    await add(app, 'Rice, dry');
    expect(_field(tester), '1');
    // A metric cup of it weighs 200 g.
    expect(_shown(), contains('1 cup = 6.7 oz'));
    expect(_shown(), contains('US cup, 237 ml'));
    await app.tapText('Put it in the pot');
    expect(await app.storedAmounts(), ['Rice, dry: 0.946 cup = 189.271 g']);
    expect(_shown(), contains('1 cup'));
    await app.tapText('Rice, dry');
    expect(_field(tester), '1');
    expect(_shown(), isNot(contains('put in with')));
    await app.tapLabel('Cups: more');
    await app.tapText('Save');
    expect(await app.storedAmounts(), ['Rice, dry: 1.893 cup = 378.542 g']);
    expect(_shown(), contains('2 cups'));
  });

  testWidgets('an own weight of a cup is typed in ounces', (tester) async {
    final app = await open(tester);
    await add(app, 'Rice, dry');
    await app.tap(find.textContaining('1 cup ='));
    await app.type('7', into: find.byType(EditableText).last);
    await app.tapText('Put it in the pot');
    expect((await app.storedAmounts()).single, endsWith('= 198.447 g'));
    await app.tapText('Rice, dry');
    expect(_shown(), contains('1 cup = 7 oz'));
    expect(_shown(), contains('Your own weight'));
    await app.tap(find.textContaining('1 cup ='));
    expect(_field(tester, isLast: true), '7');
    expect(_shown(), contains('Back to 6.7 oz'));
  });

  testWidgets('somebody else’s metric amount is opened and closed without a '
      'change', (tester) async {
    final app = await open(tester, units: Units.metric);
    await app.cook({'Minced beef': 160});
    await add(app, 'Rice, dry', isFirst: false);
    await app.type('2');
    await app.tapText('Put it in the pot');
    final before = await tester.runAsync(() => storedRows(app.store.real));
    await change(app, Units.us);
    expect(_shown(), contains('5.6 oz'));
    expect(_shown(), contains('about 2.1 cups'));
    for (final (food, field) in [
      ('Minced beef', '5.6'),
      ('Rice, dry', '2.113'),
    ]) {
      await app.tapText(food);
      expect(_field(tester), field);
      await app.tapText('Save');
    }
    await app.tapText('Minced beef');
    await app.tapText('Pounds');
    expect(_field(tester), '0.35');
    await app.tapText('Save');
    expect(await tester.runAsync(() => storedRows(app.store.real)), before);
  });

  group('while a page is open, the change of units', () {
    testWidgets('keeps the typed grams to the last thousandth', (tester) async {
      final app = await open(tester, units: Units.metric);
      await add(app, 'Minced beef');
      await app.type('160');
      for (var i = 0; i < 10; i++) {
        await change(app, Units.us);
        expect(_field(tester), '5.6');
        await change(app, Units.metric);
        expect(_field(tester), '160');
      }
      await change(app, Units.us);
      await app.tapText('Put it in the pot');
      expect((await app.storedAmounts()).single, endsWith('= 160.0 g'));
    });

    testWidgets('keeps typed ounces', (tester) async {
      final app = await open(tester);
      await add(app, 'Minced beef');
      await app.type('5.25');
      await change(app, Units.metric);
      expect(_field(tester), '148.835');
      await change(app, Units.us);
      expect(_field(tester), '5.25');
    });

    testWidgets('keeps the grams of typed cups', (tester) async {
      final app = await open(tester, units: Units.metric);
      await add(app, 'Rice, dry');
      await app.type('2');
      await change(app, Units.us);
      expect(_field(tester), '2.113');
      expect(_shown(), contains('14.1 oz'));
      await app.tapText('Put it in the pot');
      expect(await app.storedAmounts(), ['Rice, dry: 2.0 cup = 400.0 g']);
    });

    testWidgets('leaves what can’t be read', (tester) async {
      final app = await open(tester);
      await add(app, 'Minced beef');
      await app.type('1.000');
      await change(app, Units.metric);
      expect(_field(tester), '1.000');
      expect(find.text('Check the grams'), findsOne);
    });

    testWidgets('keeps the weights on the page of a food', (tester) async {
      final app = await open(tester, units: Units.metric);
      await add(app, 'Rice, dry');
      await app.tapLabel('Where the values come from');
      await app.tapText('1 cup');
      Finder cup(String label) => find.descendant(
        of: find.widgetWithText(NumberField, label),
        matching: find.byType(EditableText),
      );
      await app.type('190', into: cup('1 cup, g'));
      await change(app, Units.us);
      // 179.807 g
      expect(
        tester.widget<EditableText>(cup('1 cup, oz')).controller.text,
        '6.3',
      );
      expect(find.text('1 cup, oz'), findsOne);
      await app.tapText('Save');
      final rows = await tester.runAsync(
        () => app.store.real.select('SELECT grams FROM unit_weight'),
      );
      expect(rows!.single['grams'], closeTo(190, 0.001));
    });
  });

  testWidgets('the limits hold in ounces', (tester) async {
    final app = await open(tester);
    await add(app, 'Minced beef');
    await app.type('0');
    expect(find.text('Type in more than 0'), findsOne);
    await app.type('0.00001');
    expect(find.text('Type in more than 0'), findsOne);
    await app.type('');
    expect(find.text('Type in the amount'), findsOne);
    await app.type('0.001');
    await app.tapText('Put it in the pot');
    expect((await app.storedAmounts()).single, endsWith('= 0.028 g'));
    expect(_shown(), contains('less than 0.01 oz'));

    // One of something weighs at most 99,999 g in the store, where a cup is
    // the larger one. A US cup then has 3,338.1 oz.
    await add(app, 'Rice, dry', isFirst: false);
    await app.tap(find.textContaining('1 cup ='));
    final weight = find.byType(EditableText).last;
    await app.type('3339', into: weight);
    expect(_shown(), contains('That number is too long'));
    await app.type('3338', into: weight);
    expect(_shown(), isNot(contains('That number is too long')));
    await app.tapText('Put it in the pot');
    // Every weight that the app has taken goes into the file.
    final bytes = await app.wholeFile();
    expect(() => decodeDataFile(bytes), returnsNormally);
  });

  testWidgets('plus and minus always change the number that is there', (
    tester,
  ) async {
    final app = await open(tester, units: Units.metric);
    await app.cook({'Minced beef': 170});
    await change(app, Units.us);
    await app.tapText('Minced beef');
    expect(_field(tester), '6');
    await app.tap(find.bySemanticsLabel(RegExp('more')).first);
    expect(_field(tester), '6.5');
    await app.tap(find.bySemanticsLabel(RegExp('less')).first);
    expect(_field(tester), '6');
  });

  group('a recipe for more portions', () {
    Entered entered(KitchenUnit unit, double count) =>
        Entered(unit, KitchenCount.of(count)!);

    testWidgets('has whole US cups', (tester) async {
      final app = await openBowl(
        tester,
        foods: [
          (
            food(5, 'Rice, dry', example.rice, 1514.165),
            entered(KitchenUnit.cup, 7.571),
          ),
        ],
      );
      await change(app, Units.us);
      expect(_shown(), contains('| 8 cups'));
      await app.setPortions(2);
      expect(_shown(), contains('| 16 cups'));
    });

    testWidgets('has the app’s own spoons as before', (tester) async {
      final app = await openBowl(
        tester,
        foods: [
          (
            food(4, 'Oil', example.oil, 9.978),
            entered(KitchenUnit.tablespoon, 0.739),
          ),
        ],
      );
      await app.setPortions(23);
      expect(_shown(), contains('| 17 tablespoons'));
    });

    testWidgets('that somebody sent in US units is rounded in metric ones', (
      tester,
    ) async {
      final bytes = await sentBy(
        tester,
        (it) async => storeRecipe(it, 'Bowl', [
          (
            food(5, 'Rice, dry', example.rice, 189.271),
            entered(KitchenUnit.cup, 0.946),
          ),
          (food(0, 'Minced beef', example.beef, 226.796), null),
        ]),
        names: ['Bowl'],
      );
      final app = await open(tester, units: Units.metric);
      await PhoneFiles(tester).openWith(tester, place, bytes);
      await app.finish();
      expect(_shown(), contains('about 227 g'));
      expect(_shown(), isNot(contains('226.796')));
      expect(_shown(), isNot(contains('0.946')));
      await app.tapText('Keep it');
      final stored = (await app.storedAmounts()).join('\n');
      expect(stored, contains('226.796'));
      expect(stored, contains('189.271'));
    });
  });

  testWidgets('the ounces that stand there for the whole pot are all of it', (
    tester,
  ) async {
    final app = await startWithPrep(tester);
    await app.restart(openFoods: kitchenFoods);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    await app.tapText('Chicken with rice');
    await app.tapText('I weighed it');
    await app.type('4000', into: find.byType(EditableText).first);
    await change(app, Units.us);
    await app.type('141.2', into: find.byType(EditableText).last);
    expect(find.text('Check the numbers'), findsOne);
    await app.type('141.1', into: find.byType(EditableText).last);
    expect(find.text('Check the numbers'), findsNothing);
    await app.tapText('Add to my day');
    final stored = await tester.runAsync(
      () => app.store.real.select('SELECT grams FROM day_entry'),
    );
    expect(stored!.single['grams'], 4000);
  });

  testWidgets('many spoons are most likely meant as ounces', (tester) async {
    final app = await open(tester);
    await add(app, 'Oil');
    await app.tapText('1 tablespoon');
    await app.type('24');
    expect(_shown(), contains('Did you mean 1 lb 8 oz?'));
    await app.tapText('Use 1 lb 8 oz');
    expect(_field(tester), '24');
    await app.tapText('Put it in the pot');
    expect((await app.storedAmounts()).single, endsWith('= 680.389 g'));
  });

  testWidgets('the finished pot is weighed in ounces', (tester) async {
    final app = await open(tester);
    await add(app, 'Minced beef');
    await app.type('40');
    await app.tapText('Put it in the pot');
    await app.tapText('Finished weight');
    expect(find.text('Weight in oz'), findsOne);
    await app.type('35.5');
    final shown = _shown();
    expect(shown, contains('100 g (3.5 oz) of it have'));
    expect(shown, contains('Put 14 oz on your plate?'));
    expect(shown, contains('4.5 oz'));
    await app.tapText('Done');
    expect(_shown(), contains('2 lb 3.5 oz'));
    await app.tapText('Finished weight');
    expect(_field(tester), '35.5');
  });

  testWidgets('the gym view begins with ounces, and has more of them at once', (
    tester,
  ) async {
    final app = await open(tester);
    await setGym(app, true);
    await app.restart(openFoods: kitchenFoods);
    await add(app, 'Rice, dry');
    expect(find.text('In ounces'), findsOne);
    await app.type('8');
    await app.tapLabel('4 ounces more');
    expect(_field(tester), '12');
    await app.tapLabel('16 ounces more');
    expect(_field(tester), '28');
    await app.tapText('Put it in the pot');
    expect(_shown(), contains('1 lb 12 oz'));
  });

  testWidgets('a screen reader hears the words', (tester) async {
    final app = await open(tester);
    await add(app, 'Minced beef');
    expect(find.bySemanticsLabel(RegExp('In ounces')), findsWidgets);
    await app.type('20');
    expect(find.bySemanticsLabel(RegExp('1 pound 4 ounces')), findsWidgets);
    await app.tapText('Put it in the pot');
    expect(find.bySemanticsLabel(RegExp('1 pound 4 ounces')), findsWidgets);
    expect(find.bySemanticsLabel(RegExp(r'\b(oz|lb)\b')), findsNothing);
  });

  testWidgets('without the setting everything is metric, also on a phone from '
      'the USA', (tester) async {
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    setPhoneLanguages(tester, const [Locale('en', 'US')]);
    await app.finish();
    await add(app, 'Rice, dry');
    expect(_shown(), contains('1 cup = 200 g'));
    expect(_shown(), isNot(contains('oz')));
    expect(find.text('Pounds'), findsNothing);
  });
}
