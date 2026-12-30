// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:ui' show PictureRecorder;

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/widgets/app_box.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';

/// The four charts of a meal (D-024), each drawn from the same numbers.
void main() {
  setUpAll(loadFont);

  // 1 g of fat has 9 kcal, the others 4.
  EnergyShares shares(double carbs, double fat, double protein) =>
      EnergyShares.of(
        carbs: Amount.known(carbs / 4),
        fat: Amount.known(fat / 9),
        protein: Amount.known(protein / 4),
      );

  Future<void> pump(
    WidgetTester tester,
    MealChart chart,
    EnergyShares shares, {
    AppColors colors = AppColors.light,
    String language = 'en',
    double width = 350,
    double text = 1,
    (String, String, String) amounts = ('64 g', '24 g', '36 g'),
  }) async {
    setScreen(tester, size: Size(width, 900), text: text);
    await tester.pumpWidget(
      inApp(
        Scaffold(
          body: AppBox(
            isHero: true,
            children: [
              MealChartView(
                chart,
                shares: shares,
                carbs: amounts.$1,
                fat: amounts.$2,
                protein: amounts.$3,
              ),
            ],
          ),
        ),
        colors: colors,
        language: language,
      ),
    );
    expectNothingCutOff(tester);
  }

  Finder chartOnPage() => find.byType(MealChartView);

  /// The largest picture of the chart; the others are dots and strips. Drawn
  /// four times as large, so that the soft edges hardly count.
  Future<Map<Color, int>> drawing(WidgetTester tester) async {
    final paint = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: chartOnPage(),
            matching: find.byType(CustomPaint),
          ),
        )
        .reduce((a, b) => a.size.longestSide > b.size.longestSide ? a : b);
    final recorder = PictureRecorder();
    final size = paint.size * 4;
    paint.painter!.paint(Canvas(recorder)..scale(4), paint.size);
    final image = recorder.endRecording().toImageSync(
      size.width.ceil(),
      size.height.ceil(),
    );
    final bytes = (await tester.runAsync(image.toByteData))!;
    image.dispose();
    final seen = <Color, int>{};
    for (var i = 0; i < bytes.lengthInBytes; i += 4) {
      final color = Color.fromARGB(
        bytes.getUint8(i + 3),
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
      seen[color] = (seen[color] ?? 0) + 1;
    }
    return seen;
  }

  Map<Macro, Color> colorOf(AppColors colors) => {
    for (final macro in Macro.values) macro: macro.color(colors, onHero: true),
  };

  /// What part of the coloured area each of the three has. The marks of its
  /// pattern belong to it: a dot in every 11 x 11, a stripe of 2 in every 9.
  Future<List<double>> drawnShares(
    WidgetTester tester,
    AppColors colors,
  ) async {
    final seen = await drawing(tester);
    final areas = [
      for (final MapEntry(key: macro, value: color) in colorOf(colors).entries)
        (seen[color] ?? 0) /
            switch (macro) {
              Macro.carbs => 1,
              Macro.fat => 1 - math.pi * 2.2 * 2.2 / 121,
              Macro.protein => 1 - 2 / 9,
            },
    ];
    final whole = areas.reduce((a, b) => a + b);
    return [for (final area in areas) area / whole];
  }

  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final chart in [MealChart.bar, MealChart.plate, MealChart.bowl]) {
      testWidgets('${chart.name}: each part is as large as its share, '
          '${colors.brightness.name}', (tester) async {
        for (final (a, b, c) in [
          (41.0, 35.0, 24.0),
          (10.0, 20.0, 70.0),
          (70.0, 20.0, 10.0),
          (20.0, 70.0, 10.0),
          (60.0, 0.0, 40.0),
          (0.0, 100.0, 0.0),
        ]) {
          // So narrow that the bar is one picture without names.
          await pump(
            tester,
            chart,
            shares(a, b, c),
            colors: colors,
            width: 270,
          );
          final drawn = await drawnShares(tester, colors);
          for (final (index, right) in [a, b, c].indexed) {
            expect(
              drawn[index],
              // The gaps between the parts take a little of the small ones.
              closeTo(right / 100, 0.03),
              reason: '$a, $b, $c: ${Macro.values[index].name}',
            );
            if (right == 0) expect(drawn[index], 0);
          }
        }
      });
    }
  }

  testWidgets('bar: the named parts are as wide as their shares', (
    tester,
  ) async {
    await pump(tester, MealChart.bar, shares(41, 35, 24));
    final wide = [
      for (final macro in Macro.values)
        tester.getSize(find.byKey(ValueKey(macro))).width,
    ];
    final whole = wide.reduce((a, b) => a + b);
    expect(wide[0] / whole, closeTo(0.41, 0.001));
    expect(wide[1] / whole, closeTo(0.35, 0.001));
    expect(wide[2] / whole, closeTo(0.24, 0.001));
    // Name and amount stand on their own part.
    for (final (macro, name, amount) in [
      (Macro.carbs, 'Carbs', '64 g'),
      (Macro.fat, 'Fat', '24 g'),
      (Macro.protein, 'Protein', '36 g'),
    ]) {
      final part = tester.getRect(find.byKey(ValueKey(macro)));
      for (final text in [name, amount]) {
        final place = tester.getRect(find.text(text));
        expect(part.contains(place.topLeft), isTrue, reason: text);
        expect(part.contains(place.bottomRight), isTrue, reason: text);
      }
    }
  });

  testWidgets('bar: all names move below if one does not fit', (tester) async {
    bool isNamed() =>
        find.byKey(const ValueKey(Macro.carbs)).evaluate().isNotEmpty;
    int dots() => find.byType(MacroDot).evaluate().length;
    void expectBelow() {
      expect(isNamed(), isFalse);
      expect(dots(), 3);
      for (final text in ['Carbs', 'Fat', 'Protein', '64 g', '24 g', '36 g']) {
        expect(find.text(text), findsOneWidget);
      }
    }

    await pump(tester, MealChart.bar, shares(41, 35, 24));
    expect(isNamed(), isTrue);
    expect(dots(), 0);
    for (final (a, b, c) in [
      (0.2, 60.0, 39.8), // a tiny share
      (60.0, 0.0, 40.0), // none
    ]) {
      await pump(tester, MealChart.bar, shares(a, b, c));
      expectBelow();
    }
    await pump(tester, MealChart.bar, shares(41, 35, 24), text: 2);
    expectBelow();
    await pump(tester, MealChart.bar, shares(41, 35, 24), width: 230);
    expectBelow();
  });

  testWidgets('the word Kohlenhydrate fits on a bar of usual width', (
    tester,
  ) async {
    await pump(tester, MealChart.bar, shares(41, 35, 24), language: 'de');
    expect(find.byKey(const ValueKey(Macro.carbs)), findsOneWidget);
  });

  for (final chart in MealChart.values) {
    testWidgets('${chart.name}: a tiny share is there, no share is not', (
      tester,
    ) async {
      final color = colorOf(AppColors.light);
      await pump(tester, chart, shares(1.2, 60, 38.8), width: 270);
      final seen = await drawing(tester);
      expect(seen[color[Macro.carbs]], isNotNull);
      await pump(tester, chart, shares(0, 60, 40), width: 270);
      expect((await drawing(tester))[color[Macro.carbs]], isNull);
      // But its amount is.
      expect(find.text('64 g'), findsOneWidget);
    });

    testWidgets('${chart.name}: words instead of parts', (tester) async {
      final none = Amount.known(0);
      const traces = Amount.traces();
      final color = colorOf(AppColors.light).values;
      const from = 'The calories come from';
      for (final (what, line, words) in [
        (const SharesUnknown(), true, 'Shares unknown'),
        // At least is not enough for a share.
        (
          EnergyShares.of(
            carbs: Amount.known(5),
            fat: Amount.atLeast(3),
            protein: Amount.known(5),
          ),
          true,
          'Shares unknown',
        ),
        (
          EnergyShares.of(carbs: none, fat: none, protein: none),
          false,
          'No carbs, fat or protein',
        ),
        (
          EnergyShares.of(carbs: none, fat: traces, protein: none),
          false,
          'Only traces of carbs, fat or protein',
        ),
      ]) {
        for (final width in [270.0, 350.0]) {
          await pump(
            tester,
            chart,
            what,
            width: width,
            amounts: ('at least 64 g', 'unknown', '36 g'),
          );
          expect(find.text(words), findsOneWidget);
          expect(find.text(from), line ? findsOneWidget : findsNothing);
          for (final text in ['at least 64 g', 'unknown', '36 g']) {
            expect(find.text(text), findsOneWidget);
          }
          // No part anywhere but the dots beside the names.
          for (final seen in await pixels(tester, chartOnPage())) {
            final area = [for (final it in color) seen[it]?.length ?? 0]
                .reduce((a, b) => a + b);
            expect(area, lessThanOrEqualTo(14 * 14));
          }
        }
      }
      await pump(tester, chart, shares(41, 35, 24));
      expect(find.text(from), findsOneWidget);
      expect(find.text('Shares unknown'), findsNothing);
    });
  }

  for (final language in ['de', 'en', 'pl']) {
    testWidgets('every width and text size, $language', (tester) async {
      for (final chart in MealChart.values) {
        for (final width in [280.0, 320.0, 350.0, 420.0, 800.0]) {
          for (final text in [1.0, 1.3, 1.5, 2.0]) {
            for (final it in [shares(41, 35, 24), const SharesUnknown()]) {
              await pump(
                tester,
                chart,
                it,
                language: language,
                width: width,
                text: text,
                amounts: ('1.234 g', '24 g', '36 g'),
              );
            }
          }
        }
      }
    });
  }
}
