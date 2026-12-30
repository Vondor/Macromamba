// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';

/// The pages with a chart, with each of the four (D-024), and the page that
/// chooses it. The other pages are in cook_layout_test.dart.
void main() {
  setUpAll(loadFont);

  String chartName(AppTexts texts, MealChart chart) => switch (chart) {
    MealChart.bar => texts.chartBar,
    MealChart.plate => texts.chartPlate,
    MealChart.bowl => texts.chartBowl,
    MealChart.snake => texts.chartSnake,
  };

  MealChartView shown(WidgetTester tester) =>
      tester.widget(find.byType(MealChartView));

  List<String> amounts(MealChartView it) => [it.carbs, it.fat, it.protein];

  /// From the first page to the choice and back to it.
  Future<void> choose(
    CookingTester app,
    AppTexts texts,
    MealChart chart, {
    Future<void> Function()? check,
  }) async {
    await app.tap(find.text(texts.tabMore).last);
    await app.tapText(texts.settingsTitle);
    await app.tapText(texts.chartTitle);
    await app.tap(find.widgetWithText(ChoiceRow, chartName(texts, chart)));
    await check?.call();
    await app.systemBack();
    await app.systemBack();
    await app.tapText(texts.tabCook);
  }

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('every chart fits 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = CookingTester(tester);
          final texts = lookupAppTexts(Locale(language));
          final (beef, onion, jam) = {
            'de': ('Hackfleisch', 'Zwiebel', 'Rätselmarmelade'),
            'en': ('Minced beef', 'Onion', 'Mystery jam'),
            'pl': ('Mięso mielone', 'Cebula', 'Dżem zagadka'),
          }[language]!;
          Future<void> put(String food, String grams) async {
            await app.type(food);
            await app.tap(find.byType(AppRow).first);
            await app.type(grams);
            await app.tap(find.byType(AppButton).last);
          }

          await app.start(size: smallScreen, text: text, language: language);
          await app.tapLabel(texts.searchLabel);
          await put(beef, '500');
          await app.tapText(texts.addFood);
          await put(onion, '900');
          expect(shown(tester).chart, MealChart.bar);
          final known = amounts(shown(tester));
          await app.systemBack();

          for (final chart in MealChart.values) {
            await choose(
              app,
              texts,
              chart,
              check: () =>
                  expectPageFits(tester, 'choice ${chart.name}', text: text),
            );
            await app.tapText(texts.goOnWithMeal);
            expect(shown(tester).chart, chart);
            // Another chart changes no number.
            expect(amounts(shown(tester)), known);
            await expectPageFits(tester, 'meal ${chart.name}', text: text);
            await app.systemBack();
          }

          await app.tapText(texts.goOnWithMeal);
          await app.tapText(texts.addFood);
          await put(jam, '100');
          await app.systemBack();
          for (final chart in MealChart.values) {
            await choose(app, texts, chart);
            await app.tapText(texts.goOnWithMeal);
            expect(find.text(texts.sharesUnknown), findsOneWidget);
            await expectPageFits(
              tester,
              'meal at least ${chart.name}',
              text: text,
            );
            await app.systemBack();
          }
        });
      }
    }
  }

  testWidgets('the page of a recipe has the same chart', (tester) async {
    final app = CookingTester(tester);
    final texts = lookupAppTexts(const Locale('en'));
    await app.start();
    await app.cook(chili);
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    await app.systemBack();
    for (final chart in MealChart.values) {
      await choose(app, texts, chart);
      await app.tap(find.text('Recipes').last);
      await app.tapText('Chili');
      expect(shown(tester).chart, chart);
      expectNothingCutOff(tester);
      await app.systemBack();
    }
  });
}
