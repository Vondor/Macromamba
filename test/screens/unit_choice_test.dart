// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'gym_harness.dart';
import 'week_harness.dart';

String _shown() => find
    .byType(RichText)
    .evaluate()
    .map((it) => (it.renderObject! as RenderParagraph).text.toPlainText())
    .join(' | ')
    .replaceAll('\u00a0', ' ');

/// Choosing another unit only shows the same amount in it. It becomes another
/// one by typing or stepping, and the button takes the unit along.
void main() {
  setUpAll(loadFont);

  String field(WidgetTester tester) => tester
      .widget<EditableText>(find.byType(EditableText).first)
      .controller
      .text;

  for (final isGym in [false, true]) {
    final view = isGym ? 'gym view' : 'simple view';

    group('in the pot, $view,', () {
      Future<CookingTester> open(WidgetTester tester, num onion) async {
        final app = CookingTester(tester);
        await app.start(openFoods: kitchenFoods);
        await setGym(app, isGym);
        await app.restart(openFoods: kitchenFoods);
        await app.cook({'Onion': onion});
        return app;
      }

      testWidgets('a look at pieces changes nothing', (tester) async {
        final app = await open(tester, 150);
        final before = await tester.runAsync(() => storedRows(app.store.real));
        await app.tapText('Onion');
        await app.tapText('1 piece');
        expect(field(tester), '1.875');
        expect(_shown(), contains('about 1.9 pieces = 150 g'));
        await app.systemBack();
        await app.tapText('Onion');
        await app.tapText('1 piece');
        await app.tapText('Grams');
        expect(field(tester), '150');
        await app.systemBack();
        expect(await tester.runAsync(() => storedRows(app.store.real)), before);
      });

      testWidgets('what was typed goes along to the other units', (
        tester,
      ) async {
        final app = await open(tester, 150);
        await app.tapText('Onion');
        await app.type('200');
        await app.tapText('1 piece');
        expect(field(tester), '2½');
        await app.systemBack();
        expect(await app.storedAmounts(), ['Onion: 200.0 g = 200.0 g']);

        await app.tapText('Onion');
        await app.tapText('1 piece');
        await app.type('3');
        await app.tapText('Grams');
        expect(field(tester), '240');
        await app.systemBack();
        expect((await app.storedAmounts()).single, endsWith('= 240.0 g'));
      });

      testWidgets('one more is counted from the same amount', (tester) async {
        final app = await open(tester, 160);
        await app.tapText('Onion');
        await app.tapText('1 piece');
        expect(field(tester), '2');
        await app.tapLabel('Pieces: more');
        await app.systemBack();
        expect(await app.storedAmounts(), ['Onion: 3.0 piece = 240.0 g']);
      });

      testWidgets('the button takes the unit if it is exactly the amount', (
        tester,
      ) async {
        final app = await open(tester, 160);
        await app.tapText('Onion');
        await app.tapText('1 piece');
        await app.tapText('Save');
        expect(await app.storedAmounts(), ['Onion: 2.0 piece = 160.0 g']);
      });

      testWidgets('an amount that is no number of the unit stays in grams, '
          'also with the button', (tester) async {
        final app = await open(tester, 101.3);
        await app.tapText('Add a food');
        await app.pick('Oil', 100);
        await app.tapText('Oil');
        await app.tapText('1 tablespoon');
        expect(field(tester), '7.407');
        await app.tapText('Save');
        expect(await app.storedAmounts(), contains('Oil: 100.0 g = 100.0 g'));
      });

      testWidgets('another weight of one leaves the amount', (tester) async {
        final app = await open(tester, 150);
        await app.tapText('Onion');
        await app.tapText('1 piece');
        await app.tap(find.textContaining('1 piece ='));
        await app.type('100', into: find.byType(EditableText).last);
        expect(field(tester), '1½');
        await app.tapText('Save');
        expect((await app.storedAmounts()).single, endsWith('= 150.0 g'));
      });

      testWidgets('a new food in pieces takes no tap more', (tester) async {
        final app = await open(tester, 150);
        await app.tapText('Add a food');
        await app.choose('Butter');
        await app.tapText('1 slice');
        expect(field(tester), '1');
        await app.tapText('Put it in the pot');
        expect(
          await app.storedAmounts(),
          contains('Butter: 1.0 slice = 10.0 g'),
        );
      });
    });

    group('a scaled recipe, $view,', () {
      Future<CookingTester> open(WidgetTester tester) async {
        final app = await startGym(tester, isOn: isGym);
        await app.tapTab('Recipes');
        await app.type('Stew 2');
        await app.tap(find.text('Stew 2').last);
        await app.type('6');
        await app.tap(find.text('Onion').last);
        return app;
      }

      testWidgets('has grams and the unit, and keeps the own amount', (
        tester,
      ) async {
        final app = await open(tester);
        if (!isGym) await app.tapText('Grams');
        expect(field(tester), '480');
        await app.type('150');
        await app.systemBack();
        expect(_shown(), contains('150 g'));
        await app.tap(find.text('Onion').last);
        await app.tapText('1 piece');
        expect(field(tester), '1.875');
        // Why it is such an odd number.
        expect(find.text('1 piece = 80 g'), findsOneWidget);
        // It is what the page wrote, so nobody is asked what it means. The
        // same typed over something else could be thousands.
        await app.type('1.87');
        await app.type('1.875');
        expect(find.textContaining('1.8750'), findsNothing);
        await app.type('2.125');
        expect(find.textContaining('2.1250'), findsOneWidget);
        await app.type('1.875');
        await app.tapText('Grams');
        expect(field(tester), '150');
        await app.type('151');
        await app.type('150');
        await app.tapText('1 piece');
        await app.systemBack();
        expect(_shown(), contains('150 g'));
        await app.tap(find.text('Onion').last);
        await app.tapText('1 piece');
        await app.type('2');
        await app.tapText('Grams');
        expect(field(tester), '160');
        await app.systemBack();
        expect(_shown(), contains(isGym ? '160 g' : '2 pieces'));
      });

      testWidgets('is as in the recipe after a look', (tester) async {
        final app = await open(tester);
        final before = _shown();
        await app.tapText(isGym ? '1 piece' : 'Grams');
        await app.tapText(isGym ? 'Grams' : '1 piece');
        expect(_shown(), before);
        await app.tapText(isGym ? '1 piece' : 'Grams');
        await app.systemBack();
        expect(_shown(), contains(isGym ? '480 g' : '6 pieces'));
        expect(_shown(), isNot(contains('Your amount')));
      });
    });

    group('something logged, $view,', () {
      testWidgets('stays after a look at another unit, and typing changes it', (
        tester,
      ) async {
        final app = await startGym(tester, isOn: isGym);
        await app.tapTab('My day');
        final before = await tester.runAsync(() => storedRows(app.store.real));
        await app.tapText('Onion');
        if (!isGym) await app.tapText('Grams');
        expect(field(tester), '160');
        await app.tapText('1 piece');
        expect(field(tester), '2');
        await app.tapText('Grams');
        // Nothing to ask about.
        await app.systemBack();
        expect(find.text('Eaten today'), findsOneWidget);
        expect(await tester.runAsync(() => storedRows(app.store.real)), before);
        await app.tapText('Onion');
        await app.tapText('Grams');
        await app.type('200');
        await app.tapText('1 piece');
        expect(field(tester), '2½');
        await app.tapText('Save');
        expect(_shown(), contains(isGym ? '10:00, 200 g' : '2½ pieces'));
      });

      testWidgets('portions stay after a look at the plate, and the plate goes '
          'along to the portions', (tester) async {
        final app = await startOnThursday(
          tester,
          prepare: (db) async {
            final meals = OpenMealStore(db);
            final meal = await meals.start((
              foodSource: 'basic',
              foodKey: 'STEW',
              foodName: 'Stew',
              per100Grams: dish(100, 5, 5, 10),
              grams: 1200,
            ));
            await meals.setDivision(meal.id, (portions: 4, mealsPerDay: null));
            await meals.setFinishedGrams(meal.id, 1000);
            await RecipeStore(db).save(meal.id, 'Stew');
            final saved = (await RecipeStore(db).read(meal.id)).meal;
            await DayStore(db).add(Eaten.recipe('Stew', saved), (
              day: '2026-12-31',
              time: '10:30',
            ));
          },
        );
        await setGym(app, isGym);
        await app.restart();
        await app.tapTab('My day');
        final before = await tester.runAsync(() => storedRows(app.store.real));
        await app.tapText('Stew');
        await app.tapText('I weighed it');
        expect(field(tester), '250');
        expect(_shown(), contains('300 kcal'));
        await app.systemBack();
        expect(find.text('Eaten today'), findsOneWidget);
        expect(await tester.runAsync(() => storedRows(app.store.real)), before);
        await app.tapText('Stew');
        await app.tapText('I weighed it');
        await app.type('500');
        await app.tapText('Count portions instead');
        expect(field(tester), '2');
        await app.tapText('Save');
        expect(_shown(), contains('10:30, 2 portions'));
        expect(_shown(), contains('600 kcal'));
      });
    });
  }

  testWidgets('a weighed plate says its protein if only the calories are '
      'unknown', (tester) async {
    Future<FoodCatalogue> foods(String language) => exampleFoods(
      language,
      more: {
        'Powder': Nutrients({Nutrient.protein: Amount.known(80)}),
      },
    );
    for (final isGym in [false, true]) {
      final app = CookingTester(tester);
      await app.start(openFoods: foods);
      await setGym(app, isGym);
      await app.restart(openFoods: foods);
      await app.cook({'Powder': 1000});
      await app.tapText('Finished weight');
      await app.type('1000');
      expect(
        _shown(),
        isGym
            ? contains('That’s 320 g protein, calories unknown')
            : isNot(contains('Put 400 g on your plate?')),
      );
      await tester.pumpWidget(const SizedBox());
    }
  });

  for (final brightness in Brightness.values) {
    for (final language in ['de', 'en', 'pl']) {
      testWidgets('an amount in another unit fits 320 x 640 at 200 %, '
          '$language, ${brightness.name}', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        for (final isGym in [false, true]) {
          final texts = lookupAppTexts(Locale(language));
          final app = await startGym(
            tester,
            isOn: isGym,
            size: smallScreen,
            text: 2,
            language: language,
          );
          final onion = switch (language) {
            'de' => 'Zwiebel',
            'pl' => 'Cebula',
            _ => 'Onion',
          };
          await app.tapText(texts.goOnWithMeal);
          await app.tapText(onion);
          await app.tapText(texts.chooseGrams);
          await app.type('987654');
          await app.tapText(texts.counted(KitchenCount.one, KitchenUnit.piece));
          await expectPageFits(tester, 'in the pot', text: 2);
          await app.systemBack();
          await app.systemBack();
          await app.tapTab(texts.tabRecipes);
          await app.type('Stew 2');
          await app.tap(find.text('Stew 2').last);
          await app.type('6');
          await app.tap(find.text(onion).last);
          await app.tapText(texts.chooseGrams);
          await app.type('1234.567');
          await app.tapText(texts.counted(KitchenCount.one, KitchenUnit.piece));
          await expectPageFits(tester, 'scaled', text: 2);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  }

  test('the number of a unit that makes an amount is never none', () {
    expect(countOfGrams(150, 80).number, 1.875);
    expect(countOfGrams(160, 80), const KitchenCount.whole(2));
    expect(countOfGrams(0.001, 80).thousandths, 1);
    expect(countOfGrams(99999999, 0.5).number, KitchenCount.most);
  });
}
