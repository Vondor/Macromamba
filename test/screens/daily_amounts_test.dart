// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/daily_comparison.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/daily_amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/daily_words.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/nutrient_names.dart';
import 'package:macromamba/screens/nutrient_day_page.dart';
import 'package:macromamba/screens/nutrients_page.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:macromamba/widgets/day_bar.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'daily_meals.dart';

/// A portion beside the amounts for a day (D-027). The rules are tested in
/// test/domain/nutrition/daily_amount_test.dart.
void main() {
  setUpAll(loadFont);

  String plain(String text) => text.replaceAll('\u00a0', ' ');

  Future<void> show(
    WidgetTester tester,
    OpenMeal meal, {
    String language = 'en',
    AppColors colors = AppColors.light,
    Size size = const Size(390, 6000),
    double text = 1,
    bool isOn = true,
  }) async {
    setScreen(tester, size: size, text: text);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      DailyComparison(
        isOn,
        child: inApp(
          NutrientsPage.ofRecipe(meal),
          language: language,
          colors: colors,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  List<String> spoken(WidgetTester tester) => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      if (node.getSemanticsData().label case final label when label.isNotEmpty)
        plain(label),
  ];

  String row(WidgetTester tester, String name) =>
      spoken(tester).singleWhere((it) => it.startsWith('$name, '));

  List<String> texts(WidgetTester tester) => [
    for (final it in tester.widgetList<AppText>(find.byType(AppText)))
      plain(it.text),
  ];

  Future<void> open(WidgetTester tester, String name) async {
    await tester.tap(find.text(name).last);
    await tester.pumpAndSettle();
    expect(find.byType(NutrientDayPage), findsOneWidget);
  }

  const everyDay =
      'This matters if you eat about that much every day for a long time, not '
      'for a single meal.';

  final mixedFoods = {
    'Stew': dayTimes(0.5, {
      Nutrient.vitaminC: Amount.known(86),
      Nutrient.vitaminD: Amount.known(0.74),
      Nutrient.vitaminB12: Amount.known(5.4),
      Nutrient.vitaminK: Amount.known(0),
      Nutrient.vitaminE: const Amount.traces(),
      Nutrient.iodine: const Amount.unknown(),
      Nutrient.iron: Amount.known(4.9),
      Nutrient.folate: Amount.known(20),
      Nutrient.magnesium: Amount.known(75),
      Nutrient.zinc: Amount.known(62),
      Nutrient.salt: Amount.known(2.3),
      Nutrient.saturatedFat: Amount.known(25),
      Nutrient.calories: Amount.known(461),
    }),
    'Table salt': dayTimes(0, {
      Nutrient.iron: const Amount.unknown(),
      Nutrient.folate: const Amount.unknown(),
      Nutrient.iodine: const Amount.unknown(),
    }),
  };
  final mixed = mealOf(mixedFoods);

  testWidgets('each row is one sentence with the right words', (tester) async {
    await show(tester, mixed);
    for (final sentence in [
      'Calories, 461 kcal, 23% of 2,000 kcal',
      'Carbs, 5 g',
      'of which sugar, 5 g',
      'of which saturated, 25 g, more than the daily limit',
      'Protein, 25 g, 50% of 50 g',
      'Salt, 2.3 g, 46% of the daily limit',
      'Vitamin C, 86 mg, a good part of a day',
      'Vitamin D, 0.74 µg, a little',
      'Vitamin B12, 5.4 µg, a day’s worth',
      'Vitamin K, 0 µg, none',
      'Vitamin E, traces',
      'Iodine, unknown',
      'Iron, at least 4.9 mg, at least a good part of a day',
      'Folate (B9), at least 20 µg, maybe more',
      'Magnesium, 75 mg, some',
      'Zinc, 62 mg, above the upper limit of 25 mg',
    ]) {
      expect(spoken(tester), contains(sentence));
    }
  });

  /// What stands between the title and the first row.
  List<String> summary(WidgetTester tester) {
    final all = spoken(tester);
    return all.sublist(3, all.indexWhere((it) => it.startsWith('Calories')));
  }

  testWidgets('the summary has every warning, and first', (tester) async {
    await show(tester, mealOf(mixedFoods, portions: 2));
    expect(summary(tester), [
      'Above the upper limit\nZinc\n$everyDay',
      'Little or none of\nVitamin E, Vitamin K, Vitamin D, Magnesium',
    ]);

    await show(
      tester,
      mealOf({
        'Pizza': dayTimes(0.5, {
          Nutrient.salt: Amount.known(9),
          Nutrient.saturatedFat: Amount.known(21),
          Nutrient.vitaminB12: Amount.known(5),
          Nutrient.vitaminD: Amount.known(0),
        }),
      }, portions: 2),
    );
    // Half of it is below both limits.
    expect(summary(tester), ['Little or none of\nVitamin D']);
    await show(
      tester,
      mealOf({
        'Pizza': dayTimes(0.5, {
          Nutrient.salt: Amount.known(18),
          Nutrient.saturatedFat: Amount.known(42),
          Nutrient.vitaminB12: Amount.known(10),
          Nutrient.vitaminD: Amount.known(0),
        }),
      }, portions: 2),
    );
    expect(summary(tester), [
      'More than the daily limit\nSalt, Saturated fat\n$everyDay',
      'A day’s worth of\nVitamin B12',
    ]);

    await show(tester, mealOf({'Too much': dayTimes(18)}, portions: 2));
    expect(summary(tester), [
      'Above the upper limit\n'
          'Vitamin B6, Vitamin D, Calcium and 2 more',
      'More than the daily limit\nSaturated fat, Salt',
      'Maybe above the upper limit\nVitamin A\n'
          'It depends on how much of the vitamin A comes from liver or other '
          'foods from animals.\n$everyDay',
    ]);
  });

  testWidgets('much vitamin A gets a caution instead of a tick', (
    tester,
  ) async {
    await show(tester, mealOf({'Liver': dayTimes(5)}, portions: 1));
    expect(
      row(tester, 'Vitamin A'),
      'Vitamin A, 3,750 µg, maybe above the upper limit',
    );
    await open(tester, 'Vitamin A');
    final all = texts(tester).join('\n');
    expect(all, contains('Maybe above the upper limit. It depends on'));
    expect(all, contains('3,000 µg a day. It counts only the form'));
    expect(all, contains('above all in liver'));
    expect(all, contains('Overview on Tolerable Upper Intake Levels'));
    // Without much of it there is still the note, but no warning.
    await show(tester, mixed);
    await open(tester, 'Vitamin A');
    final less = texts(tester).join('\n');
    expect(less, contains('It counts only the form'));
    expect(less, isNot(contains('Maybe above')));
  });

  testWidgets('a whole pot as one portion is explained', (tester) async {
    const pot =
        'This is the whole pot as one portion. Cooking for more? Set the '
        'portions.';
    await show(tester, mixed);
    expect(spoken(tester)[3], pot);
    await open(tester, 'Zinc');
    expect(texts(tester), contains(pot));
    await show(tester, mealOf(mixedFoods, portions: 2));
    expect(find.text(pot), findsNothing);
    await show(tester, mixed, isOn: false);
    expect(find.text(pot), findsNothing);
  });

  testWidgets('without anything to say there is no summary', (tester) async {
    for (final foods in [
      {'Half': dayTimes(0.5)},
      // Little of everything: a list of 21 would help nobody.
      {'Water': dayTimes(0.1)},
      {'Mystery': Nutrients({})},
    ]) {
      await show(tester, mealOf(foods, portions: 1));
      // Only the words about the whole pot.
      expect(summary(tester), hasLength(1));
      expect(find.text('A day’s worth of'), findsNothing);
      expect(find.text('Little or none of'), findsNothing);
    }
  });

  testWidgets('only what is compared has a bar', (tester) async {
    await show(tester, mealOf({'Mystery': Nutrients({})}));
    expect(find.byType(DayBar), findsNothing);
    await show(tester, mealOf({'Half': dayTimes(0.5)}));
    expect(find.byType(DayBar), findsNWidgets(DailyAmount.all.length));
  });

  testWidgets('a full bar of a limit does not look like one of a goal', (
    tester,
  ) async {
    for (final colors in [AppColors.light, AppColors.dark]) {
      Color fill(Nutrient nutrient, double value) => DayBar.fillColor(
        colors,
        DayComparison.of(nutrient, Amount.known(value))!,
      );
      expect(fill(Nutrient.vitaminC, 200), colors.accent);
      expect(fill(Nutrient.salt, 9), colors.muted);
      expect(fill(Nutrient.saturatedFat, 9), colors.muted);
      expect(fill(Nutrient.calories, 9000), colors.muted);
      expect(fill(Nutrient.zinc, 26), colors.warning);
      expect(fill(Nutrient.protein, 90), colors.muted);
      expect(fill(Nutrient.vitaminA, 1000), colors.accent);
      expect(fill(Nutrient.vitaminA, 9000), colors.muted);
    }
    await show(tester, mixed);
    final over = tester.widget<AppText>(
      find.widgetWithText(AppText, 'more than the daily limit'),
    );
    expect(over.color, AppColors.light.warning);
  });

  testWidgets('the bar is as long as the share, stripes follow “at least”', (
    tester,
  ) async {
    const fill = AppColors.light;
    Future<(double, int)> drawn(Amount amount, {double width = 200}) async {
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        inApp(
          Center(
            child: SizedBox(
              width: width,
              child: DayBar(
                DayComparison.of(Nutrient.biotin, amount)!,
                height: 20,
              ),
            ),
          ),
        ),
      );
      final places =
          (await pixels(tester, find.byType(DayBar))).single[fill.accent] ??
          const [];
      // The middle line, so that round ends and the frame do not matter.
      final line = [
        for (final it in places)
          if (it.dy == 10) it.dx,
      ]..sort();
      var solid = 0;
      while (solid < line.length - 1 && line[solid + 1] - line[solid] == 1) {
        solid++;
      }
      return (line.isEmpty ? 0.0 : line[solid] + 1, line.length - solid - 1);
    }

    for (final (amount, end) in [
      (Amount.known(0), 0),
      (Amount.known(0.01), 4),
      (Amount.known(10), 50),
      (Amount.known(20), 100),
      // Not full before it is all.
      (Amount.known(39.8), 180),
      (Amount.known(40), 199),
      (Amount.known(4000), 199),
    ]) {
      final (solid, more) = await drawn(amount);
      expect(solid, closeTo(end, 1.5), reason: '$amount');
      expect(more, lessThanOrEqualTo(0), reason: '$amount');
    }
    final (solid, more) = await drawn(Amount.atLeast(20));
    expect(solid, closeTo(100, 3));
    expect(more, greaterThan(5));
    // On a narrow bar the stripes take no larger part of it.
    final (_, few) = await drawn(Amount.atLeast(20), width: 80);
    expect(few, inInclusiveRange(2, 10));
  });

  testWidgets('after a tap: share, for whom, what is missing, source', (
    tester,
  ) async {
    await show(tester, mixed);
    await open(tester, 'Iron');
    expect(texts(tester), [
      'Iron',
      'What’s in one portion',
      'at least 4.9 mg in one portion',
      'at least 30% of 16 mg, the amount for a day',
      'Women need 16 mg until menopause. After it, and for men, 11 mg is '
          'enough.',
      'Why “at least”?',
      'A value is missing for: Table salt.',
      'EFSA, the EU’s food safety authority',
      'Dietary Reference Values for nutrients, Summary report (2017)',
      lookupAppTexts(const Locale('en')).dayAdvice,
    ]);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NutrientDayPage), findsNothing);
  });

  for (final (name, says) in [
    ('Calories', ['23% of 2,000 kcal', 'depends on your body']),
    (
      'Protein',
      ['50% of 50 g', '0.83 g per kg', 'rules for food', 'EFSA, the'],
    ),
    (
      'Salt',
      ['46% of 5 g, the limit for a day', 'less than 5 g', 'World Health'],
    ),
    (
      'of which saturated',
      [
        'Saturated fat',
        '125% of 20 g, the EU’s reference amount for a day',
        'More than the daily limit. $everyDay',
        'food labels',
        'our own choice',
        'EFSA gives no number',
        'Dietary Reference Values',
      ],
    ),
    (
      'Vitamin B1',
      ['50% of 1 mg', '0.1 mg per megajoule', '10 megajoules', '2,400 kcal'],
    ),
    ('Niacin (B3)', ['50% of 16 mg', '1.6 mg per megajoule']),
    ('Vitamin C', ['78% of 110 mg', 'Women need 95 mg']),
    ('Vitamin D', ['5% of 15 µg', 'very little sun', 'Upper limit: 100 µg']),
    ('Vitamin E', ['traces in one', 'Amount for a day: 13 mg', '“Traces”']),
    ('Vitamin K', ['0% of 70 µg', 'K1 and K2 together']),
    (
      'Calcium',
      [
        '50% of 1,000 mg',
        'From 25 on, 950 mg',
        '2,500 mg a day',
        'Overview on',
      ],
    ),
    ('Iodine', ['unknown', 'Amount for a day: 150 µg', 'Stew, Table salt']),
    (
      'Zinc',
      [
        '530% of 11.7 mg', 'Women need 9.3 mg', '600 mg of phytate', //
        'Above the upper limit of 25 mg. $everyDay',
      ],
    ),
  ]) {
    testWidgets('the page about $name says what one has to know', (
      tester,
    ) async {
      await show(tester, mixed);
      await open(tester, name);
      final all = texts(tester).join('\n');
      for (final part in says) {
        expect(all, contains(part));
      }
      expect(all, contains('not medical advice'));
      if (name != 'Zinc') expect(all, isNot(contains('Above the upper')));
    });
  }

  testWidgets('without a number for a day there is nothing to tap', (
    tester,
  ) async {
    await show(tester, mixed);
    for (final name in ['Carbs', 'of which sugar', 'Fat', 'Alcohol']) {
      await tester.tap(find.text(name));
      await tester.pumpAndSettle();
      expect(find.byType(NutrientDayPage), findsNothing, reason: name);
    }
  });

  testWidgets('the sources stand at the end, each with its use', (
    tester,
  ) async {
    await show(tester, mixed);
    final all = texts(tester);
    final end = all.sublist(all.indexOf('Where the daily amounts come from'));
    expect(end, hasLength(11));
    expect(end[2], contains('Vitamins, minerals and fibre, and all upper'));
    expect(end[2], contains('For vitamin B1 and niacin we calculated'));
    expect(end[3], contains('www.efsa.europa.eu'));
    expect(end[5], 'The limit for salt: less than 5 g a day.');
    expect(end[8], contains('saturated fat as a limit is our own choice'));
    expect(end[9], contains('1169/2011'));
    expect(end.last, contains('under 15% of a day is “a little”'));
    // Each source is used for exactly what it says.
    Iterable<Nutrient> of(DailySource source) => [
      for (final it in DailyAmount.all)
        if (it.source == source) it.nutrient,
    ];
    expect(of(DailySource.who), [Nutrient.salt]);
    expect(
      of(DailySource.euLabel),
      unorderedEquals([
        Nutrient.calories, Nutrient.protein, Nutrient.saturatedFat, //
      ]),
    );
  });

  testWidgets('switched off, the page is only a list of amounts', (
    tester,
  ) async {
    await show(tester, mixed, isOn: false);
    expect(find.byType(DayBar), findsNothing);
    expect(row(tester, 'Vitamin C'), 'Vitamin C, 86 mg');
    expect(find.textContaining('EFSA'), findsNothing);
    expect(find.textContaining('healthy adult'), findsNothing);
    await tester.tap(find.text('Vitamin C'));
    await tester.pumpAndSettle();
    expect(find.byType(NutrientDayPage), findsNothing);
  });

  testWidgets('the switch counts at once, is kept, and can fail', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160});
    Future<void> openSettings() async {
      await app.tap(find.text('More').last);
      await app.tapText('Settings');
    }

    Future<void> look(Matcher bars) async {
      await app.tapText('Cook');
      await app.tapText('Go on with your meal');
      await app.tapText('See all values');
      expect(find.byType(DayBar), bars);
      await app.systemBack();
      await app.systemBack();
    }

    await app.systemBack();
    await look(findsWidgets);
    await openSettings();
    await app.tapText('Compare with a day');
    expect(
      await tester.runAsync(() => app.store.real.readSetting(SettingKey.daily)),
      'off',
    );
    await app.systemBack();
    await look(findsNothing);
    await app.restart();
    await look(findsNothing);
    await openSettings();
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Compare with a day');
    await app.systemBack();
    await look(findsWidgets);
  });

  test('every word and note exists in every language, with the numbers', () {
    for (final language in ['de', 'en', 'pl']) {
      final texts = lookupAppTexts(Locale(language));
      for (final day in DailyAmount.all) {
        expect(texts.sourceName(day.source), isNotEmpty);
        final note = texts.dayNote(day) ?? '';
        if (day.women case final women?) {
          expect(note, contains(texts.dayNumber(day.nutrient, women)));
        }
      }
      expect(
        {
          for (final share in [0.0, 0.1, 0.2, 0.5, 1.0])
            for (final amount in [Amount.known, Amount.atLeast])
              if (DayComparison.of(Nutrient.iron, amount(16 * share))
                  case final it?)
                texts.dayWord(it),
        },
        // Five, and four for "at least", which has none for 0.
        hasLength(9),
      );
    }
  });

  test('Polish says it the natural way', () {
    final pl = lookupAppTexts(const Locale('pl'));
    String word(double value) =>
        pl.dayWord(DayComparison.of(Nutrient.vitaminC, Amount.known(value))!);
    expect(word(0), 'nie ma');
    expect(word(50), 'spora część dziennej ilości');
    expect(pl.daySummaryLittle, 'Mało lub nic');
    expect(pl.dayStepsAreOurs('15%', '30%'), contains('„spora część”'));
  });

  testWidgets('the amount and “above” do not contradict each other', (
    tester,
  ) async {
    await show(
      tester,
      mealOf({
        'Seeds': Nutrients({Nutrient.zinc: Amount.known(25.3)}),
      }),
    );
    expect(
      row(tester, 'Zinc'),
      'Zinc, 25 mg, just above the upper limit of 25 mg',
    );
  });

  final states = {
    'mixed': mixed,
    'little': mealOf({'Water': dayTimes(0.1)}),
    'above': mealOf({'Too much': dayTimes(9)}),
    'gaps': mealOf({
      'Something with a long name, raw': dayTimes(1),
      'Mystery jam': Nutrients({}),
    }),
    'unknown': mealOf({'Mystery jam': Nutrients({})}),
  };
  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets(
          'fits 320 x 640, $language-${colors.brightness.name}-$text',
          (tester) async {
            for (final MapEntry(key: name, value: meal) in states.entries) {
              await show(
                tester,
                meal,
                language: language,
                colors: colors,
                size: smallScreen,
                text: text,
              );
              await expectPageFits(tester, name, text: text);
            }
            final texts = lookupAppTexts(Locale(language));
            for (final nutrient in [
              Nutrient.zinc, Nutrient.iron, Nutrient.vitaminB1, //
              Nutrient.calcium, Nutrient.vitaminE, Nutrient.saturatedFat,
              Nutrient.vitaminA, Nutrient.salt,
            ]) {
              await show(
                tester,
                nutrient == Nutrient.vitaminA ? states['above']! : mixed,
                language: language,
                colors: colors,
                size: const Size(320, 9000),
                text: text,
              );
              await open(tester, texts.nutrientName(nutrient));
              setScreen(tester, size: smallScreen, text: text);
              await tester.pumpAndSettle();
              await expectPageFits(tester, '$nutrient', text: text);
            }
          },
        );
      }
    }
  }
}
