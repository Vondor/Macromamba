// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter/widgets.dart'
    show CustomScrollView, Scrollable, ScrollableState;
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'week_harness.dart';

/// The foods of the prep, with the weight of a piece of onion and a spoon of
/// oil.
Future<FoodCatalogue> gymFoods(String language) => exampleFoods(
  language,
  more: {'Chicken breast': example.chicken, 'Broccoli': example.broccoli},
  weights: KitchenWeights.parse(
    [
      'macromamba-kitchen-weights\t1\t2\tmade up',
      'code\tunit\tgrams\torigin',
      'X000003\tpiece\t80\town',
      'X000004\ttablespoon\t13.5\town',
    ].join('\n'),
  ),
);

NewIngredient _basic(int code, String name, Nutrients food, double grams) => (
  foodSource: 'basic',
  foodKey: 'X${'$code'.padLeft(6, '0')}',
  foodName: name,
  per100Grams: food,
  grams: grams,
);

final jam = Nutrients({Nutrient.fat: Amount.known(10)});

/// The prep of docs/BUILD_PLAN.md section 6 for 14 portions.
const prep = 'Rice with chicken';

/// A meal in the pot, 20 recipes, one of them with something unknown, and
/// two pots and the days of [startOnThursday]. Nobody has touched the switch if
/// [isOn] is null.
Future<CookingTester> startGym(
  WidgetTester tester, {
  bool? isOn = true,
  Size size = pictureScreen,
  double text = 1,
  String language = 'en',
}) async {
  final app = await startOnThursday(
    tester,
    prepare: (db) async {
      await eatInPictures(db);
      await DayStore(db).add(Eaten.number('Restaurant', 700), (
        day: '2026-12-29',
        time: '19:00',
      ));
      await DayStore(db).add(
        Eaten.food(
          source: 'basic',
          key: 'X000003',
          name: 'Onion',
          per100Grams: example.onion,
          grams: 160,
          entered: Entered(KitchenUnit.piece, KitchenCount.of(2)!),
        ),
        (day: '2026-12-31', time: '10:00'),
      );
      await OwnFoodStore(db).add('Quark, my own', example.skyr);
      final meals = OpenMealStore(db);
      Future<OpenMeal> put(List<(NewIngredient, Entered?)> its) async {
        var meal = await meals.start(its.first.$1, entered: its.first.$2);
        for (final (food, entered) in its.skip(1)) {
          meal = await meals.add(meal.id, food, entered: entered);
        }
        return meal;
      }

      final prepared = await put([
        (_basic(9, 'Chicken breast', example.chicken, 2000), null),
        (_basic(5, 'Rice, dry', example.rice, 1200), null),
        (_basic(10, 'Broccoli', example.broccoli, 1500), null),
        (_basic(4, 'Oil', example.oil, 60), null),
      ]);
      await meals.setDivision(prepared.id, (portions: 14, mealsPerDay: 2));
      await RecipeStore(db).save(prepared.id, prep);
      for (var i = 0; i < 14; i++) {
        final meal = await put([
          (_basic(0, 'Minced beef', example.beef, 111.1 + i * 37), null),
          (
            _basic(3, 'Onion', example.onion, 80.0 * (i + 1)),
            Entered(KitchenUnit.piece, KitchenCount.of(i + 1)!),
          ),
          if (i == 13) (_basic(6, 'Mystery jam', jam, 50), null),
        ]);
        await meals.setDivision(meal.id, (portions: i + 1, mealsPerDay: null));
        await RecipeStore(db).save(meal.id, 'Stew ${i + 1}');
      }
      // Stays in the pot.
      final open = await put([
        (_basic(5, 'Rice, dry', example.rice, 1200), null),
        (
          _basic(3, 'Onion', example.onion, 160),
          Entered(KitchenUnit.piece, KitchenCount.of(2)!),
        ),
        (_basic(9, 'Chicken breast', example.chicken, 2000), null),
      ]);
      await meals.setDivision(open.id, (portions: 14, mealsPerDay: null));
    },
  );
  if (isOn != null) await setGym(app, isOn);
  await app.restart(
    openFoods: gymFoods,
    size: size,
    text: text,
    language: language,
  );
  return app;
}

Future<void> setGym(CookingTester app, bool isOn) => app.tester.runAsync(
  () => app.store.real.writeSetting(SettingKey.view, isOn ? 'gym' : 'simple'),
);

/// Everything that is stored apart from the settings, as text.
Future<String> storedRows(AppDatabase db) async {
  final all = StringBuffer();
  final tables = await db.select(
    "SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name",
  );
  for (final it in tables) {
    if (it['name'] == 'setting') continue;
    all.writeln('## ${it['name']}');
    // This one is WITHOUT ROWID, and lies in the order of its key.
    final order = it['name'] == 'version' ? '1, 2, 3, 4, 5' : 'rowid';
    for (final row in await db.select(
      'SELECT * FROM "${it['name']}" ORDER BY $order',
    )) {
      all.writeln(row);
    }
  }
  return '$all';
}

/// Opens every page on which the view makes a difference, and calls [at] on
/// each. It changes nothing that is stored, although it opens what could.
Future<void> gymTour(
  CookingTester app,
  AppTexts texts,
  Future<void> Function(String page) at,
) async {
  Finder startsWith(String text) =>
      find.textContaining(RegExp('^${RegExp.escape(text)}'));
  String food(String en, String de, String pl) => switch (texts.localeName) {
    'de' => de,
    'pl' => pl,
    _ => en,
  };
  final onion = food('Onion', 'Zwiebel', 'Cebula');
  final rice = food('Rice, dry', 'Reis, trocken', 'Ryż, suchy');
  Future<void> back([int times = 1]) async {
    for (var i = 0; i < times; i++) {
      await app.systemBack();
    }
  }

  Future<void> open(String recipe) async {
    // Not the one inside the search field.
    final list = find
        .descendant(
          of: find.byType(CustomScrollView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    // Where an earlier tour has left it.
    app.tester.state<ScrollableState>(list).position.jumpTo(0);
    await app.finish();
    await app.tester.scrollUntilVisible(
      find.text(recipe),
      200,
      scrollable: list,
    );
    await app.finish();
    await app.tapText(recipe);
  }

  await at('cook');
  await app.tapText(texts.goOnWithMeal);
  await at('meal');
  await app.tapText(onion);
  await at('ingredient-in-pieces');
  await back();
  await app.tapText(rice);
  await at('ingredient-in-grams');
  await back();
  await app.tapText(texts.cookingForDays);
  await at('days');
  await app.tapText(texts.compareMeals);
  await at('compare');
  await back(2);
  await app.tapText(texts.finishedWeight);
  await app.type('4000');
  await at('finished');
  // Leaving the page would keep the weight.
  await app.type('');
  await back();
  await app.tapText(texts.seeAllValues);
  await at('all-values');
  await back();
  await app.tapText(texts.addFood);
  await app.type(onion);
  await at('search');
  await app.tap(find.text(onion).last);
  await at('amount');
  await back(3);

  await app.tapTab(texts.tabRecipes);
  await at('recipes');
  await open(prep);
  await at('recipe');
  await back();
  await open('Stew 2');
  await app.type('6');
  await at('recipe-scaled');
  await app.tap(find.text(onion).last);
  await at('ingredient-scaled');
  await back(2);

  await app.tapTab(texts.tabDay);
  await at('day');
  // An entry keeps the name of the day it was made.
  await app.tapText('Onion');
  await at('entry-food');
  await back();
  await app.tapText('Skyr with banana');
  await at('entry-portion');
  await back();
  await app.tapText(texts.ateSomething);
  await at('what-did-you-eat');
  await back();
  await app.tapText(texts.cookedAhead);
  await at('pots');
  await back();
  await app.tapLabel(texts.dayBefore);
  await app.tapLabel(texts.dayBefore);
  await at('earlier-day');
  await app.tapLabel(texts.weeks);
  await at('weeks');
  await app.tapLabel(texts.weekBefore);
  await at('weeks-last');
  await back();
  await back();

  await app.tapTab(texts.tabMore);
  await app.tap(startsWith(texts.myFoods).first);
  await at('my-foods');
  await app.tapText('Quark, my own');
  await at('food');
  await back(2);
  await app.tapText(texts.settingsTitle);
  await at('settings');
  await back();
}
