// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/settings.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/everyday_names.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/nutrient_names.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/finished_page.dart';
import 'package:macromamba/screens/food_info_page.dart';
import 'package:macromamba/screens/ingredient_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/more_page.dart';
import 'package:macromamba/screens/nutrients_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// Everything in a portion, the finished weight and where values come from
/// (step M2.9). The numbers are those of docs/BUILD_PLAN.md section 6, or worked
/// out beside the test.
void main() {
  setUpAll(loadFont);

  String plain(String text) => text.replaceAll(RegExp('[\u00a0\u202f]'), ' ');

  /// The texts of the page in front, from top to bottom.
  List<String> shownTexts(WidgetTester tester) => [
    for (final text in tester.widgetList<AppText>(find.byType(AppText)))
      plain(text.text),
  ];

  /// Everything the screen reader says, in its order.
  List<String> spoken(WidgetTester tester) => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      if (node.getSemanticsData().label case final label when label.isNotEmpty)
        plain(label),
  ];

  Color? colorOf(WidgetTester tester, String text) => tester
      .widgetList<AppText>(find.byType(AppText))
      .singleWhere((it) => plain(it.text) == text)
      .color;

  /// A list of made-up foods with these values. The others are missing, or
  /// [rest].
  OpenFoods made(
    Map<String, Map<Nutrient, String>> foods, {
    String rest = '-',
  }) =>
      (language) => FoodCatalogue.of(
        language,
        BasicFoods.parse(
          [
            'macromamba-foods\t1\t${foods.length}\tmade up',
            [
              'code',
              'name:de',
              for (final it in Nutrient.all) _title(it),
            ].join('\t'),
            for (final (i, MapEntry(key: name, value: values))
                in foods.entries.indexed)
              [
                'X$i',
                name,
                for (final it in Nutrient.all) values[it] ?? rest,
              ].join('\t'),
          ].join('\n'),
        ),
        EverydayNames.parse(
          'macromamba-everyday-names\t1\t0\ncode\tde\ten\tpl',
        ),
      );

  /// The three numbers under the calories.
  List<String> macros(WidgetTester tester) {
    final charts = find.byType(MealChartView);
    if (charts.evaluate().isNotEmpty) {
      final it = tester.widget<MealChartView>(charts);
      return [plain(it.carbs), plain(it.fat), plain(it.protein)];
    }
    final it = tester.widget<MacroNumbers>(find.byType(MacroNumbers));
    return [plain(it.carbs), plain(it.fat), plain(it.protein)];
  }

  String button(WidgetTester tester) =>
      tester.widget<AppButton>(find.byType(AppButton).last).text;

  Future<CookingTester> withChili(WidgetTester tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(chili);
    await app.setPortions(4);
    return app;
  }

  Future<void> openWeight(CookingTester app) async {
    await app.tapText('See all values');
    await app.tapText('Weigh the finished meal');
    expect(find.byType(FinishedPage), findsOneWidget);
  }

  Future<void> weigh(CookingTester app, String typed) async {
    await openWeight(app);
    await app.type(typed);
    await app.tapText('Done');
    expect(find.byType(MealPage), findsOneWidget);
  }

  Future<List<Object?>> storedWeights(CookingTester app) async =>
      (await app.tester.runAsync(
        () async => [
          for (final row in await app.store.real.select(
            'SELECT finished_weight_g FROM recipe WHERE deleted_at IS NULL',
          ))
            row['finished_weight_g'],
        ],
      ))!;

  group('everything in one portion', () {
    testWidgets('of the chili, with what is not known', (tester) async {
      final app = await withChili(tester);
      await app.tapText('See all values');
      expect(shownTexts(tester), [
        'What’s in one portion',
        'One of 4 portions has',
        'Calories', '628 kcal', '31% of 2,000 kcal', //
        'Carbs', '64 g',
        'of which sugar', '6 g',
        'Fat', '24 g',
        'of which saturated', 'unknown',
        'Protein', '36 g', '73% of 50 g', // 36.47
        'Fibre', '7 g', 'some',
        'Salt', '0.7 g', '15% of the daily limit',
        'Alcohol', 'unknown',
        'Vitamins',
        for (final name in [
          'Vitamin A', 'Vitamin B1', 'Vitamin B2', 'Niacin (B3)', //
          'Pantothenic acid (B5)', 'Vitamin B6', 'Biotin (B7)', 'Folate (B9)',
          'Vitamin B12', 'Vitamin C', 'Vitamin D', 'Vitamin E', 'Vitamin K',
        ]) ...[name, 'unknown'],
        'Minerals',
        'Calcium', 'unknown', //
        'Iodine', 'unknown',
        'Iron', 'at least 5.1 mg', 'at least a good part of a day',
        'Magnesium', 'unknown',
        'Phosphorus', 'unknown',
        'Potassium', 'unknown',
        'Zinc', 'unknown',
        _advice,
        'Why “unknown” and “at least”?',
        'Some foods have no value for some of these. We tell you, instead of '
            'counting them as zero.',
        ..._sources,
        'Weigh the finished meal',
      ]);
    });

    testWidgets('is said by the screen reader, in the same order', (
      tester,
    ) async {
      final app = await withChili(tester);
      await app.tapText('See all values');
      // As a very high screen, so that all of it is there.
      setScreen(tester, size: const Size(390, 3000));
      await tester.pumpAndSettle();
      final all = spoken(tester);
      expect(all.take(5), [
        'Back',
        'What’s in one portion',
        'One of 4 portions has',
        'Calories, 628 kcal, 31% of 2,000 kcal',
        'Carbs, 64 g',
      ]);
      expect(all, contains('Salt, 0.7 g, 15% of the daily limit'));
      expect(
        all,
        contains('Iron, at least 5.1 mg, at least a good part of a day'),
      );
      expect(all, contains('Vitamin D, unknown'));
      expect(all.last, 'Weigh the finished meal');
    });

    testWidgets('of a real food, each value beside its name and unit', (
      tester,
    ) async {
      final app = CookingTester(tester);
      final foods = (await tester.runAsync(
        () async => openFoodCatalogue('en'),
      ))!;
      await app.start(openFoods: (_) => foods);
      await app.tapLabel('Search for a food');
      await app.type('Salmon raw');
      await app.tap(find.byType(AppRow).first);
      await app.tapText('Grams');
      await app.type('100');
      await app.tapText('Put it in the pot');
      await app.tapText('See all values');
      // T410100, read from assets/foods/basic-foods.tsv.
      final shown = shownTexts(tester);
      expect(shown.sublist(shown.indexOf('Calories'), shown.indexOf(_advice)), [
        'Calories', '180 kcal', '9% of 2,000 kcal', //
        'Carbs', '0 g',
        'of which sugar', '0 g',
        'Fat', '11 g', // 11.2
        'of which saturated', '2 g', '12% of the daily limit', // 2.398
        'Protein', '20 g', '40% of 50 g', // 19.9
        'Fibre', 'traces',
        'Salt', '0.1 g', '2% of the daily limit', // 0.0798
        'Vitamins',
        'Vitamin A', 'unknown',
        'Vitamin B1', '0.14 mg', 'a little',
        'Vitamin B2', '0.30 mg', 'some',
        'Niacin (B3)', '12 mg', 'a good part of a day', // 12.323
        'Pantothenic acid (B5)', '1.0 mg', 'some',
        'Vitamin B6', '0.55 mg', 'a good part of a day',
        'Biotin (B7)', '4.0 µg', 'a little',
        'Folate (B9)', '54 µg', 'some', // 53.6
        'Vitamin B12', '3.9 µg', 'a good part of a day',
        'Vitamin C', 'traces',
        'Vitamin D', '3.8 µg', 'some',
        'Vitamin E', '1.9 mg', 'a little',
        'Vitamin K', '0.60 µg', 'a little',
        'Minerals',
        'Calcium', '11 mg', 'a little',
        'Iodine', '5.0 µg', 'a little',
        'Iron', '0.24 mg', 'a little',
        'Magnesium', '23 mg', 'a little', // 23.3
        'Phosphorus', '232 mg', 'a good part of a day',
        'Potassium', '396 mg', 'a little',
        'Zinc', '0.32 mg', 'a little',
      ]);
      expect(find.textContaining('“Traces” means'), findsOneWidget);
    });

    const whyNoAlcohol = 'Alcohol is listed from 1\u00a0g per portion.';
    for (final (alcohol, more, shows, isExplained) in [
      ('tr', null, null, true),
      ('0.49', null, null, true),
      ('0.5', null, '1 g', false),
      ('5', null, '5 g', false),
      ('0', null, null, false),
      ('-', null, 'unknown', false),
      ('5', '-', 'at least 5 g', false),
      ('0.4', '-', 'unknown', false),
      ('0.3', '0.3', '1 g', false),
    ]) {
      testWidgets('alcohol $alcohol and $more: $shows', (tester) async {
        final app = CookingTester(tester);
        await app.start(
          openFoods: made({
            'Eins': {Nutrient.alcohol: alcohol},
            'Zwei': {Nutrient.alcohol: ?more},
          }, rest: '12'),
        );
        await app.cook({'Eins': 100, if (more != null) 'Zwei': 100});
        await app.tapText('See all values');
        final shown = shownTexts(tester);
        if (shows == null) {
          expect(shown, isNot(contains('Alcohol')));
        } else {
          expect(shown[shown.indexOf('Alcohol') + 1], shows);
        }
        expect(
          find.textContaining(whyNoAlcohol),
          isExplained ? findsOneWidget : findsNothing,
        );
        // Of a word that is not on the page.
        expect(find.textContaining('“Traces” means'), findsNothing);
      });
    }

    testWidgets('a whole with a gap is at least its part', (tester) async {
      const carbs = Nutrient.carbohydrates;
      const fat = Nutrient.fat;
      for (final (first, second, says) in [
        // 2.6 of 2.6 known: rounded down it would be "at least 2 g".
        (
          {carbs: '2.6', Nutrient.sugar: '2.6', fat: '1', _saturated: '1'},
          {Nutrient.sugar: '0', fat: '1', _saturated: '-'},
          ['at least 3 g', '3 g', '2 g', 'at least 1 g'],
        ),
        (
          {Nutrient.sugar: '1', _saturated: '4'},
          {Nutrient.sugar: '-', _saturated: '0.4'},
          ['at least 1 g', 'at least 1 g', 'at least 4 g', '4 g'],
        ),
        (
          {Nutrient.sugar: '0.2', _saturated: 'tr'},
          {Nutrient.sugar: '0', _saturated: '0'},
          ['unknown', 'less than 1 g', 'unknown', 'traces'],
        ),
        (
          {carbs: '9', Nutrient.sugar: '3', fat: '9', _saturated: '-'},
          {Nutrient.sugar: '3', _saturated: '-'},
          ['at least 9 g', '6 g', 'at least 9 g', 'unknown'],
        ),
      ]) {
        final app = CookingTester(tester);
        await app.start(openFoods: made({'Eins': first, 'Zwei': second}));
        await app.cook({'Eins': 100, 'Zwei': 100});
        final before = macros(tester);
        await app.tapText('See all values');
        final shown = shownTexts(tester);
        expect([
          for (final name in [
            'Carbs', 'of which sugar', 'Fat', 'of which saturated', //
          ])
            shown[shown.indexOf(name) + 1],
        ], says);
        // Nothing but the words of this page changes.
        await app.systemBack();
        expect(macros(tester), before);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('“at least” alone is explained and has the warning colour', (
      tester,
    ) async {
      for (final brightness in Brightness.values) {
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        final app = CookingTester(tester);
        await app.start(
          openFoods: made({
            'Eins': {},
            'Zwei': {Nutrient.zinc: '-'},
          }, rest: '12'),
        );
        await app.cook({'Eins': 100, 'Zwei': 100});
        await app.tapText('See all values');
        expect(find.text('unknown'), findsNothing);
        expect(find.text('Why “unknown” and “at least”?'), findsOneWidget);
        expect(find.textContaining('instead of counting them'), findsOneWidget);
        final colors = brightness == Brightness.dark
            ? AppColors.dark
            : AppColors.light;
        expect(colorOf(tester, 'at least 12 mg'), colors.warning);
        expect(colorOf(tester, '24 kcal'), isNull);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('numbers and words follow the language', (tester) async {
      for (final (language, salt, iron, vitaminD) in [
        ('de', 'Salz, 0,7 g', 'Eisen, mindestens 5,1 mg', 'unbekannt'),
        ('pl', 'Sól, 0,7 g', 'Żelazo, co najmniej 5,1 mg', 'brak danych'),
      ]) {
        final texts = lookupAppTexts(Locale(language));
        final app = await withChili(tester);
        setPhoneLanguages(tester, [Locale(language)]);
        await app.finish();
        await app.tapText(texts.seeAllValues);
        setScreen(tester, size: const Size(390, 3000));
        await tester.pumpAndSettle();
        final all = spoken(tester);
        expect(all, contains(startsWith(salt)));
        expect(all, contains(startsWith(iron)));
        expect(all, contains('${texts.vitamin('D')}, $vitaminD'));
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('explains only words that are there, and alcohol is not listed '
        'where there is none', (tester) async {
      final app = CookingTester(tester);
      await app.start(
        openFoods: made({
          'Alles': {Nutrient.alcohol: '0'},
        }, rest: '12'),
      );
      await app.tapLabel('Search for a food');
      await app.pick('Alles', 100);
      await app.tapText('See all values');
      final shown = shownTexts(tester);
      expect(shown, contains('Zinc'));
      expect(shown, isNot(contains('Alcohol')));
      expect(shown.join(), isNot(contains('unknown')));
      expect(shown.join(), isNot(contains('Traces')));
      expect(shown.last, 'Weigh the finished meal');
    });

    test('every nutrient has a name of its own in every language', () {
      for (final language in ['de', 'en', 'pl']) {
        final texts = lookupAppTexts(Locale(language));
        final names = {for (final it in Nutrient.all) texts.nutrientName(it)};
        expect(names, hasLength(Nutrient.all.length));
      }
      expect(
        () => lookupAppTexts(const Locale('en')).nutrientName(
          const Nutrient('X', NutrientUnit.gram, NutrientRounding.grams),
        ),
        throwsArgumentError,
      );
    });

    testWidgets('follows the portions', (tester) async {
      final app = await withChili(tester);
      await app.setPortions(1);
      await app.tapText('See all values');
      expect(find.text('One portion (the whole pot) has'), findsOneWidget);
      expect(find.text('2,512 kcal'), findsOneWidget);
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
    });
  });

  group('the finished weight', () {
    testWidgets('1,900 g: 132 kcal per 100 g, 529 on a plate', (tester) async {
      final app = await withChili(tester);
      await openWeight(app);
      expect(button(tester), 'Type in the grams');
      expect(find.textContaining('kcal'), findsNothing);
      expect(find.text('Remove the weight'), findsNothing);
      // What it is good for stands above the field, where the keyboard leaves it
      // in sight, and that nobody has to.
      final why = find.textContaining('put any amount on your plate');
      expect(tester.widget<Text>(why).data, startsWith('Only if you like'));
      expect(
        tester.getBottomLeft(why).dy,
        lessThan(tester.getTopLeft(find.byType(TextField)).dy),
      );
      expect(find.textContaining('equal portions'), findsOneWidget);

      await app.type('1900');
      expect(find.text('100 g of it have'), findsOneWidget);
      expect(find.text('132'), findsOneWidget);
      expect(macros(tester), ['13.4 g', '5.0 g', '7.7 g']);
      expect(shownTexts(tester), contains('Put 400 g on your plate?'));
      expect(find.text('That’s 529 kcal'), findsOneWidget);
      setScreen(tester, size: const Size(390, 3000));
      await tester.pumpAndSettle();
      expect(spoken(tester), contains('100 g of it have 132 kcal'));
      expect(
        spoken(tester),
        contains('Put 400 g on your plate?\nThat’s 529 kcal'),
      );
      await app.tapText('Done');

      expect(find.byType(MealPage), findsOneWidget);
      expect(shownTexts(tester), contains('1,900 g, 132 kcal per 100 g'));
      // The portion does not depend on it.
      expect(find.text('628'), findsOneWidget);
      expect(await storedWeights(app), [1900]);
    });

    for (final (typed, says) in [
      (
        '1900',
        'The ingredients weigh 1,585 g, the finished meal 315 g more. That’s '
            'usually water you added. The calories stay the same, but are '
            'spread over more weight.',
      ),
      (
        '1300,5',
        'The ingredients weigh 1,585 g, the finished meal 284.5 g less. '
            'That’s usually water that boiled away. The calories stay the '
            'same, but are packed into less weight.',
      ),
      ('1585', 'The finished meal weighs as much as the ingredients.'),
    ]) {
      testWidgets('is explained rightly for $typed g', (tester) async {
        final app = await withChili(tester);
        await openWeight(app);
        await app.type(typed);
        final note = tester.widget<AppNote>(find.byType(AppNote));
        expect(plain(note.text), says);
      });
    }

    testWidgets('is asked for on the page of the meal, one tap away', (
      tester,
    ) async {
      final app = await withChili(tester);
      await app.tapText('For portions that aren’t the same size');
      expect(find.byType(FinishedPage), findsOneWidget);
      await app.systemBack();
      expect(find.byType(MealPage), findsOneWidget);
      await app.tapText('For portions that aren’t the same size');
      await app.type('1900');
      await app.tapText('Done');
      expect(find.text('1,900 g, 132 kcal per 100 g'), findsOneWidget);
      expect(find.text('For portions that aren’t the same size'), findsNothing);
      // An empty pot has nothing to weigh.
      await app.systemBack();
      await app.cook({'Onion': 160});
      await app.tapText('Onion');
      await app.tapText('Take it out');
      expect(find.text('For portions that aren’t the same size'), findsNothing);
    });

    for (final (size, text) in [
      (const Size(360, 640), 1.0),
      (const Size(320, 640), 1.0),
      (const Size(320, 640), 2.0),
    ]) {
      testWidgets('that is impossible: the warning stands in sight above the '
          'keyboard and no wrong number, $size, text $text', (tester) async {
        final app = CookingTester(tester);
        await app.start();
        await app.cook({'Oil': 169});
        await app.tapText('For portions that aren’t the same size');
        const keyboard = 260.0;
        setScreen(tester, size: size, text: text);
        tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
        await tester.pumpAndSettle();
        await app.type('1');
        await app.type('10');
        final warning = tester.getRect(find.byType(ImpossibleWeight));
        final field = tester.getRect(find.byType(TextField));
        expect(warning.top, greaterThan(field.bottom));
        expect(warning.top - field.bottom, lessThan(40));
        final visible = size.height - keyboard - warning.top;
        // In the largest text all of it is higher than the room there is.
        expect(visible, greaterThan(text == 1 ? warning.height : 150));
        expect(field.top, greaterThanOrEqualTo(0));
        expect(find.textContaining('kcal'), findsNothing);
        await app.type('170');
        expect(find.byType(ImpossibleWeight), findsNothing);
        expect(find.text('100 g of it have'), findsOneWidget);
      });
    }

    for (final typed in ['190', '1,9', '495']) {
      testWidgets('that is impossible gets a hint, but is taken: $typed', (
        tester,
      ) async {
        const hint =
            'That can’t be right: the food weighs more than that even without '
            'any water. Check the weight.';
        final app = await withChili(tester);
        await openWeight(app);
        await app.type(typed);
        expect(find.text(hint), findsOneWidget);
        expect(colorOf(tester, hint), AppColors.light.warning);
        expect(find.textContaining('boiled away'), findsNothing);
        await app.tapText('Done');
        expect(find.text('Finished weight'), findsOneWidget);
        expect(find.text(hint), findsOneWidget);
        expect(colorOf(tester, hint), AppColors.light.warning);
        // Neither does the meal show the number that would be wrong.
        expect(find.textContaining('per 100'), findsNothing);

        await app.tapText('Finished weight');
        expect(find.text(hint), findsOneWidget);
        // 495.77 g without any water.
        await app.type('496');
        expect(find.text(hint), findsNothing);
        expect(find.textContaining('boiled away'), findsOneWidget);
        await app.tapText('Done');
        expect(find.text('Finished weight'), findsOneWidget);
        expect(find.text(hint), findsNothing);
      });
    }

    for (final (typed, says, problem) in [
      ('', 'Type in the grams', null),
      ('0', 'Type in more than 0 g', null),
      ('1.900', 'Check the grams', 'Do you mean 1900 or 1.9?'),
      ('1,900 g', 'Check the grams', 'Do you mean 1900 or 1.9?'),
      ('-5', 'Check the grams', 'Only digits and one comma or point'),
      ('1,9 kg', 'Check the grams', 'Only digits and one comma or point'),
      ('1 90', 'Check the grams', 'Only digits and one comma or point'),
      ('9' * 39, 'Check the grams', 'That number is too long'),
    ]) {
      testWidgets('“$typed” is not taken', (tester) async {
        final app = await withChili(tester);
        await openWeight(app);
        await app.type('5');
        await app.type(typed);
        final writes = app.store.writes;
        expect(button(tester), says);
        if (problem != null) {
          expect(find.textContaining(problem), findsOneWidget);
        }
        expect(find.textContaining('kcal'), findsNothing);
        await app.tap(find.byType(AppButton).last);
        await app.enter();
        expect(find.byType(FinishedPage), findsOneWidget);
        // Nothing is kept by going back.
        await app.systemBack();
        expect(find.byType(NutrientsPage), findsOneWidget);
        expect(app.store.writes, writes);
        expect(await storedWeights(app), [null]);
      });
    }

    for (final (typed, grams, shown) in [
      ('1900 g', 1900, '1,900 g'),
      ('1 900', 1900, '1,900 g'),
      ('1\u00a0900 G', 1900, '1,900 g'),
      ('1900,5', 1900.5, '1,900.5 g'),
      ('250', 250, '250 g'),
    ]) {
      testWidgets('“$typed” is taken, also with the keyboard', (tester) async {
        final app = await withChili(tester);
        await openWeight(app);
        await app.type(typed);
        // Nobody can take 400 g of 250.
        expect(
          find.textContaining('on your plate?'),
          grams < 400 ? findsNothing : findsOneWidget,
        );
        await app.enter();
        expect(find.byType(MealPage), findsOneWidget);
        // 250 g are impossible, so there is no number per 100 g.
        final row = grams < 400 ? '\n$shown\n' : '\n$shown, ';
        expect(shownTexts(tester).join('\n'), contains(row));
        expect(await storedWeights(app), [grams]);
      });
    }

    testWidgets('stays with its meal: restart, portions, another meal', (
      tester,
    ) async {
      final app = await withChili(tester);
      await weigh(app, '1900');
      const row = '1,900 g, 132 kcal per 100 g';
      await app.setPortions(5);
      expect(find.text(row), findsOneWidget);

      await app.restart();
      await app.tapText('Go on with your meal');
      expect(find.text(row), findsOneWidget);
      await app.systemBack();
      await app.cook({'Onion': 160});
      expect(
        find.text('For portions that aren’t the same size'),
        findsOneWidget,
      );
      expect(find.textContaining('after weighing'), findsNothing);
      await weigh(app, '120');
      // 48 / 1.2
      expect(find.text('120 g, 40 kcal per 100 g'), findsOneWidget);

      await app.tapText('Back to the meal before (6 foods)');
      expect(find.text(row), findsOneWidget);
      await app.restart();
      await app.tapText('Go on with your meal');
      expect(find.text(row), findsOneWidget);
      await app.tapText('Back to the meal before (1 food)');
      expect(find.text('120 g, 40 kcal per 100 g'), findsOneWidget);
    });

    testWidgets('can be changed and removed again', (tester) async {
      final app = await withChili(tester);
      await weigh(app, '1900');
      await app.tapText('Finished weight');
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text, '1900');
      expect(find.text('132'), findsOneWidget);
      await app.type('2000');
      await app.tapText('Done');
      // 2,511.55 / 20
      expect(find.text('2,000 g, 126 kcal per 100 g'), findsOneWidget);

      await app.tapText('Finished weight');
      await app.tapText('Remove the weight');
      expect(find.byType(MealPage), findsOneWidget);
      expect(
        find.text('For portions that aren’t the same size'),
        findsOneWidget,
      );
      expect(find.textContaining('per 100 g'), findsNothing);
      // It was the user's wish, so there is nothing to ask.
      expect(find.textContaining('after weighing'), findsNothing);
      expect(await storedWeights(app), [null]);
      await app.restart();
      await app.tapText('Go on with your meal');
      expect(
        find.text('For portions that aren’t the same size'),
        findsOneWidget,
      );
    });

    testWidgets('no longer counts after any change of the pot, and the page '
        'says so', (tester) async {
      final app = await withChili(tester);
      const outdated =
          'You changed the pot after weighing it, so the 1,900 g no longer '
          'count.';
      for (final (name, change) in <(String, Future<void> Function())>[
        (
          'another amount',
          () async {
            await app.tapText('Minced beef');
            await app.type('400');
            await app.tapText('Save');
          },
        ),
        (
          'taken out',
          () async {
            await app.tapText('Oil');
            await app.tapText('Take it out');
          },
        ),
        ('put back', () => app.tapText('Put it back')),
        (
          'one more',
          () async {
            await app.tapText('Add a food');
            await app.pick('Mystery jam', 10);
          },
        ),
      ]) {
        await weigh(app, '1900');
        expect(find.text('Finished weight'), findsOneWidget, reason: name);
        await change();
        expect(find.text('Finished weight'), findsNothing, reason: name);
        expect(find.textContaining('per 100 g'), findsNothing, reason: name);
        expect(shownTexts(tester), contains(outdated), reason: name);
        expect(await storedWeights(app), [null], reason: name);
      }
      // Neither does a restart bring it back.
      await app.restart();
      await app.tapText('Go on with your meal');
      expect(
        find.text('For portions that aren’t the same size'),
        findsOneWidget,
      );
    });

    testWidgets('counts again by itself once the pot is as it was', (
      tester,
    ) async {
      final app = await withChili(tester);
      await weigh(app, '1900');
      const row = '1,900 g, 132 kcal per 100 g';
      await app.tapText('Minced beef');
      await app.type('400');
      await app.tapText('Save');
      expect(find.text(row), findsNothing);
      expect(find.textContaining('after weighing'), findsOneWidget);
      await app.tapText('Minced beef');
      await app.type('500');
      await app.tapText('Save');
      expect(find.text(row), findsOneWidget);
      expect(find.textContaining('after weighing'), findsNothing);
      expect(await storedWeights(app), [1900]);

      await app.tapText('Oil');
      await app.tapText('Take it out');
      expect(find.text(row), findsNothing);
      await app.tapText('Put it back');
      expect(find.text(row), findsOneWidget);
      await app.restart();
      await app.tapText('Go on with your meal');
      expect(find.text(row), findsOneWidget);
    });

    testWidgets('is not offered for a pot that was emptied', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await weigh(app, '150');
      await app.tapText('Onion');
      await app.tapText('Take it out');
      await app.tapText('Add a food');
      await app.pick('Oil', 20);
      expect(find.textContaining('Still'), findsNothing);
      expect(find.textContaining('after weighing'), findsNothing);
    });

    testWidgets('counts again if the user says it is still right', (
      tester,
    ) async {
      final app = await withChili(tester);
      await weigh(app, '1900');
      await app.tapText('Minced beef');
      await app.type('400');
      await app.tapText('Save');
      app.store.problem = StoreProblem.other;
      await app.tapText('Still 1,900 g');
      expect(find.textContaining('We couldn’t save that'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Still 1,900 g');
      // (2,511.55 - 212) / 19
      expect(find.text('1,900 g, 121 kcal per 100 g'), findsOneWidget);
      expect(find.textContaining('after weighing'), findsNothing);
      expect(await storedWeights(app), [1900]);

      // Or it is weighed again.
      await app.tapText('Onion');
      await app.tapText('Take it out');
      await app.tapText('Weigh again');
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      await app.type('1700');
      await app.tapText('Done');
      expect(find.textContaining('after weighing'), findsNothing);
      expect(await storedWeights(app), [1700]);
    });

    testWidgets('of another meal is never offered', (tester) async {
      final app = await withChili(tester);
      await app.systemBack();
      await app.cook({'Onion': 160, 'Oil': 20});
      await weigh(app, '150');
      await app.tapText('Oil');
      await app.tapText('Take it out');
      expect(find.text('Still 150 g'), findsOneWidget);
      await app.tapText('Back to the meal before (6 foods)');
      expect(find.textContaining('Still'), findsNothing);
    });

    testWidgets('looking at an ingredient does not take it away', (
      tester,
    ) async {
      final app = await withChili(tester);
      await weigh(app, '1900');
      await app.tapText('Onion');
      await app.tapText('Save');
      expect(find.text('Finished weight'), findsOneWidget);
    });

    testWidgets('is kept by going back, and waits while it is stored', (
      tester,
    ) async {
      final app = await withChili(tester);
      await openWeight(app);
      await app.type('1900');
      final slowly = app.store.slowly = Completer();
      await app.systemBack();
      await app.systemBack();
      await app.tapLabel('Back');
      await tester.tap(find.text('Done'), warnIfMissed: false);
      expect(find.byType(FinishedPage), findsOneWidget);
      final writes = app.store.writes;
      app.store.slowly = null;
      slowly.complete();
      await app.finish();
      expect(app.store.writes, writes);
      expect(find.byType(NutrientsPage), findsOneWidget);
      expect(await storedWeights(app), [1900]);
    });

    testWidgets('that cannot be stored says so and holds nobody back', (
      tester,
    ) async {
      final app = await withChili(tester);
      await openWeight(app);
      await app.type('1900');
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Done');
      expect(find.byType(FinishedPage), findsOneWidget);
      expect(find.textContaining('Your phone is full'), findsOneWidget);
      expect(find.text('1900'), findsOneWidget);
      await app.systemBack();
      expect(find.byType(NutrientsPage), findsOneWidget);
      expect(await storedWeights(app), [null]);
      await app.systemBack();
      expect(
        find.text('For portions that aren’t the same size'),
        findsOneWidget,
      );
    });

    testWidgets('gives no number where a value is missing', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Mystery jam': 50, 'Onion': 160});
      await openWeight(app);
      await app.type('400');
      // 48 kcal in 400 g; fat 5.32 g.
      expect(find.text('at least 12\u00a0kcal'), findsOneWidget);
      expect(macros(tester), ['at least 2.0 g', '1.3 g', 'at least 0.4 g']);
      expect(find.text('That’s at least 48\u00a0kcal'), findsOneWidget);
      await app.tapText('Done');
      expect(
        find.text('400 g, at least 12\u00a0kcal per 100 g'),
        findsOneWidget,
      );
      await app.tapText('Onion');
      await app.tapText('Take it out');
      await app.tapText('Still 400 g');
      expect(find.text('400 g, calories unknown'), findsOneWidget);
      await app.tapText('Finished weight');
      expect(find.text('100 g of it have'), findsOneWidget);
      expect(find.text('unknown'), findsWidgets);
      expect(find.textContaining('on your plate?'), findsNothing);
    });

    for (final text in [1.0, 2.0]) {
      testWidgets('with the keyboard open field and button are reached, text '
          '${(text * 100).round()} %', (tester) async {
        final app = CookingTester(tester);
        await app.start(size: smallScreen, text: text);
        await app.cook({'Onion': 160});
        await openWeight(app);
        expect(tester.testTextInput.isVisible, isTrue);
        tester.view.viewInsets = const FakeViewPadding(bottom: 260);
        await app.finish();
        const visible = Rect.fromLTWH(0, 0, 320, 380);
        final field = tester.getRect(find.byType(TextField));
        expect(visible.contains(field.center), isTrue, reason: '$field');
        await app.type('120');
        await tester.ensureVisible(find.text('Done'));
        await tester.pumpAndSettle();
        expect(visible.contains(tester.getCenter(find.text('Done'))), isTrue);
        await app.tapText('Done');
        expect(await storedWeights(app), [120]);
      });
    }
  });

  group('where the values come from', () {
    const license = 'CC BY 4.0\nhttps://creativecommons.org/licenses/by/4.0/';

    testWidgets('is one tap from the amount and from the ingredient', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.type('160');
      await app.tapLabel('Where the values come from');
      expect(find.byType(FoodInfoPage), findsOneWidget);
      expect(shownTexts(tester), [
        'Onion',
        'Where the values come from',
        '100 g have',
        '30',
        'kcal',
        'Carbs', '5.0 g', //
        'Fat', '0.2 g',
        'Protein', '1.2 g',
        'The values are for',
        '100 g of what you eat, without waste such as peel or bones',
        'Values from',
        'German food database (BLS), version 4.0, Max Rubner-Institut',
        'What a piece or spoon weighs',
        'Not known yet',
        'Name in the database',
        'Zwiebel',
        'Source',
        'Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), '
            'Version 4.0 — Deutsche Nährstoffdatenbank. Karlsruhe. DOI: '
            '10.25826/Data20251217-134202-0',
        'Licence',
        license,
        'What we changed',
        startsWith('We took 29 of the 138 nutrients'),
        startsWith('Think a value is wrong?'),
        'Copy and change',
      ]);
      await app.systemBack();
      expect(find.byType(AmountPage), findsOneWidget);
      expect(find.text('160'), findsOneWidget);
      await app.tapText('Put it in the pot');

      await app.tapText('Onion');
      await app.type('170');
      await app.tapLabel('Where the values come from');
      expect(find.byType(FoodInfoPage), findsOneWidget);
      expect(find.text('Zwiebel'), findsOneWidget);
      // Per 100 g, whatever is in the pot.
      expect(find.text('30'), findsOneWidget);
      await app.tapLabel('Back');
      expect(find.byType(IngredientPage), findsOneWidget);
      expect(find.text('170'), findsOneWidget);
      expect(await app.stored(), ['Onion 160']);
    });

    testWidgets('an ingredient shows its own copy, not the list of foods', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.cook({'Onion': 160});
      await tester.runAsync(
        () => app.store.real.write((change) async {
          final row = await change.select('SELECT id FROM recipe_ingredient');
          await change.update(
            SyncedTable.recipeIngredient,
            row.single['id']! as String,
            {
              'nutrients': encodeAmounts(
                Nutrients({
                  Nutrient.calories: Amount.known(41),
                  Nutrient.fat: Amount.known(3),
                }),
              ),
            },
          );
        }),
      );
      await app.restart();
      await app.tapText('Go on with your meal');
      await app.tapText('Onion');
      await app.tapLabel('Where the values come from');
      expect(find.byType(FoodInfoPage), findsOneWidget);
      expect(find.text('41'), findsOneWidget);
      expect(find.text('30'), findsNothing);
      expect(macros(tester), ['unknown', '3.0 g', 'unknown']);
    });

    testWidgets('does not open while the food is being put in', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.type('160');
      final slowly = app.store.slowly = Completer();
      await tester.tap(find.text('Put it in the pot'));
      await tester.pump();
      await app.tapLabel('Where the values come from');
      expect(find.byType(FoodInfoPage), findsNothing);
      slowly.complete();
      await app.finish();
      expect(find.byType(MealPage), findsOneWidget);
      expect(await app.stored(), ['Onion 160']);
    });

    testWidgets('says unknown where the food has no value', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapLabel('Search for a food');
      await app.choose('Mystery jam');
      await app.tapLabel('Where the values come from');
      expect(find.text('unknown'), findsNWidgets(3));
      expect(macros(tester), ['unknown', '10.0 g', 'unknown']);
      expect(find.text('Rätselmarmelade'), findsOneWidget);
    });

    testWidgets('names source, original name and licence for real foods, in '
        'all languages', (tester) async {
      setScreen(tester, size: const Size(390, 3000));
      for (final language in ['de', 'en', 'pl']) {
        final foods = (await tester.runAsync(
          () async => openFoodCatalogue(language),
        ))!;
        final texts = lookupAppTexts(Locale(language));
        final all = foods.foods.all.toList();
        for (var i = 0; i < all.length; i += 250) {
          await tester.pumpWidget(
            inApp(
              FoodInfoPage(
                key: UniqueKey(),
                name: foods.nameOf(all[i]),
                translation: foods.translationOf(all[i]),
                food: all[i],
                per100Grams: all[i].per100Grams,
              ),
              language: language,
            ),
          );
          final rows = {
            for (final row in tester.widgetList<AppRow>(find.byType(AppRow)))
              row.title: row.text,
          };
          expect(rows[texts.valuesFrom], contains('Max Rubner-Institut'));
          expect(rows[texts.nameInDatabase], all[i].originalName);
          expect(
            rows[texts.translatedName],
            language == 'pl'
                ? '${foods.translationOf(all[i])}\nTłumaczenie automatyczne'
                : isNull,
          );
          expect(rows[texts.licence], license);
          expect(rows[texts.citation], foods.foods.source);
          expect(tester.takeException(), isNull);
        }
      }
    });

    test('the credit is that of the food file, and each food has an original '
        'name', () async {
      final foods = await openBasicFoods();
      expect(basicFoodsCredit, foods.source);
      expect(foods.nutrients, unorderedEquals(Nutrient.all));
      for (final food in foods.all) {
        expect(food.originalName.trim(), isNotEmpty, reason: food.code);
      }
    });

    testWidgets(
      'a product in a meal credits Open Food Facts, also if it is no longer '
      'among the products',
      (tester) async {
        final app = CookingTester(tester);
        await app.start();
        await app.cook({'Onion': 160});
        await app.tester.runAsync(
          () => app.store.real.write((change) async {
            final id =
                (await change.select('SELECT id FROM recipe_ingredient'))
                        .single['id']!
                    as String;
            await change.update(SyncedTable.recipeIngredient, id, {
              'food_source': 'product',
              'food_key': 'product:2900000000018',
            });
          }),
        );
        await app.restart();
        await app.tapText('Go on with your meal');
        await app.tapText('Onion');
        expect(find.byType(IngredientPage), findsOneWidget);
        await app.tapLabel('Where the values come from');
        expect(find.byType(ProductInfoPage), findsOneWidget);
        expect(find.textContaining(openFoodFactsAddress), findsOneWidget);
        expect(find.textContaining('Max Rubner'), findsNothing);
        await app.tapText('Correct it');
        await app.tapText('Save');
        final food = (await app.tester.runAsync(
          () => app.store.real.select('SELECT barcode, name FROM food'),
        ))!.single;
        expect((food['barcode'], food['name']), ('2900000000018', 'Onion'));
        expect(find.byType(IngredientPage), findsOneWidget);
      },
    );

    testWidgets('the version stands at the bottom of More, also spoken', (
      tester,
    ) async {
      final settings = AppSettings();
      addTearDown(settings.dispose);
      for (final (language, version, says) in [
        ('de', '0.261229.4', 'Version: 0.261229.4'),
        ('en', '0.261229.4', 'Version: 0.261229.4'),
        ('pl', '0.261229.4', 'Wersja: 0.261229.4'),
        // Never an empty place; tools/check-apk.sh refuses such an app.
        ('en', '', 'Version: unknown'),
      ]) {
        setScreen(tester, size: const Size(320, 4000), text: 2);
        await tester.pumpWidget(
          inApp(
            MorePage(key: UniqueKey(), settings: settings, version: version),
            language: language,
          ),
        );
        await tester.pumpAndSettle();
        expect(shownTexts(tester).last, says);
        expect(spoken(tester).last, says);
        expectNothingCutOff(tester);
      }
    });

    testWidgets('stands on the tab More, in each language', (tester) async {
      final settings = AppSettings();
      addTearDown(settings.dispose);
      for (final (language, changed) in [
        ('de', 'Wir haben 29 der 138 Nährstoffe übernommen'),
        ('en', 'We took 29 of the 138 nutrients'),
        ('pl', 'Wzięliśmy 29 z 138 składników'),
      ]) {
        for (final colors in [AppColors.light, AppColors.dark]) {
          for (final text in [1.0, 2.0]) {
            setScreen(tester, size: const Size(320, 4000), text: text);
            await tester.pumpWidget(
              inApp(
                MorePage(key: UniqueKey(), settings: settings),
                colors: colors,
                language: language,
              ),
            );
            await tester.pumpAndSettle();
            expect(find.text(basicFoodsCredit), findsOneWidget);
            expect(find.text(license), findsOneWidget);
            expect(find.textContaining(changed), findsOneWidget);
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
          }
        }
      }
    });
  });
}

const _advice =
    'Compared with daily amounts for healthy adults. Salt and saturated fat are '
    'compared with a limit; the one for saturated fat is our own choice. Other '
    'amounts apply if you’re under 18, pregnant or breastfeeding. This is not '
    'medical advice. Ask a doctor about your own needs.';

const _sources = [
  'Where the daily amounts come from',
  'EFSA, the EU’s food safety authority',
  'Vitamins, minerals and fibre, and all upper limits. For vitamin B1 and '
      'niacin we calculated the day from EFSA’s amount per megajoule.',
  'Dietary Reference Values for nutrients, Summary report (2017)\n'
      'Overview on Tolerable Upper Intake Levels, version 11 (2025)\n'
      'www.efsa.europa.eu',
  'WHO, the World Health Organization',
  'The limit for salt: less than 5 g a day.',
  'Sodium reduction\nwww.who.int',
  'The EU’s rules for food labels',
  'Reference amounts for calories, protein and saturated fat. Treating the one '
      'for saturated fat as a limit is our own choice.',
  'Regulation (EU) 1169/2011, Annex XIII\neur-lex.europa.eu',
  'The words are our own choice: under 15% of a day is “a little”, from 15% '
      '“some”, from 30% “a good part”.',
];

const _saturated = Nutrient.saturatedFat;

String _title(Nutrient nutrient) =>
    '${nutrient.code}[${switch (nutrient.unit) {
      NutrientUnit.kilocalorie => 'kcal',
      NutrientUnit.gram => 'g',
      NutrientUnit.milligram => 'mg',
      NutrientUnit.microgram => 'ug',
    }}]';
