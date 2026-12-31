// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/own_foods.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/food_info_page.dart';
import 'package:macromamba/screens/own_food_pages.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/food_names.dart';
import 'package:macromamba/widgets/foods_credit.dart';

import '../widgets/harness.dart';

/// The original name below a translated one, wherever a food is chosen
/// (docs/BUILD_PLAN.md, step M3.7).
void main() {
  late Map<String, FoodCatalogue> catalogues;
  setUpAll(() async {
    await loadFont();
    catalogues = {
      for (final language in ['de', 'en', 'pl'])
        language: await openFoodCatalogue(language),
    };
  });
  FoodCatalogue ready(String language) => catalogues[language]!;

  // A long name without an everyday one, and one with.
  const long = 'X412113';
  const onion = 'G480100';

  String spoken(WidgetTester tester) => [
    for (final node in tester.semantics.simulatedAccessibilityTraversal())
      if (node.label.isNotEmpty) node.label,
  ].join(' / ');

  Widget search({List<String> oftenUsed = const []}) =>
      SearchPage(openFoods: ready, oftenUsed: oftenUsed, onPick: (_, _) {});
  Widget amount(String language, String code) => AmountPage(
    food: ready(language).foods[code]!,
    openFoods: ready,
    ownFoods: OwnFoodPages(OwnFoods(FakeStore())),
    onPut: (_, {entered}) async {},
    onDone: (_) {},
  );
  Widget info(String language, String code) {
    final foods = ready(language);
    final food = foods.foods[code]!;
    return FoodInfoPage(
      name: foods.nameOf(food),
      translation: foods.translationOf(food),
      food: food,
      per100Grams: food.per100Grams,
    );
  }

  test('every translated food has its original name below it', () {
    final texts = lookupAppTexts(const Locale('pl'));
    final foods = ready('pl');
    var translated = 0;
    for (final food in foods.foods.all) {
      final name = foods.translationOf(food);
      if (name == null) continue;
      translated++;
      final lines = [
        foods.nameOf(food),
        ...exactNames(texts, foods, food)!.split('\n'),
      ];
      expect(lines, contains(name), reason: food.code);
      expect(
        lines.last,
        'Tłumaczenie automatyczne z „${food.originalName}”',
        reason: food.code,
      );
      // In the search results the original stands alone.
      expect(
        exactNames(texts, foods, food, inList: true)!.split('\n').last,
        '„${food.originalName}”',
        reason: food.code,
      );
    }
    expect(translated, 7129);
  });

  test('German and English show what they did before', () {
    for (final language in ['de', 'en']) {
      final texts = lookupAppTexts(Locale(language));
      final foods = ready(language);
      for (final food in foods.foods.all) {
        expect(exactNames(texts, foods, food), foods.exactNameOf(food));
      }
    }
  });

  testWidgets('the credit says that the Polish names are our change', (
    tester,
  ) async {
    setScreen(tester, size: const Size(390, 3000));
    for (final (language, said) in [
      ('de', 'Die polnischen Namen hat unsere Software übersetzt'),
      ('en', 'The Polish names were translated by our software'),
      ('pl', 'Polskie nazwy przetłumaczył nasz program'),
    ]) {
      // The page More shows the same part.
      await tester.pumpWidget(
        inApp(
          const SingleChildScrollView(child: FoodsCredit()),
          language: language,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(said), findsOne);
    }
  });

  testWidgets('a search result has only the original, also aloud', (
    tester,
  ) async {
    setScreen(tester, size: pictureScreen);
    await tester.pumpWidget(inApp(search(), language: 'pl'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'cebula');
    await tester.pumpAndSettle();
    expect(spoken(tester), contains('Cebula surowa\n„Speisezwiebel roh”\n'));
    expect(spoken(tester), isNot(contains('Tłumaczenie automatyczne')));
  });

  testWidgets('the page for the amount says it, also aloud', (tester) async {
    setScreen(tester, size: pictureScreen);
    await tester.pumpWidget(inApp(amount('pl', onion), language: 'pl'));
    await tester.pumpAndSettle();
    expect(
      spoken(tester),
      contains('Cebula surowa\nTłumaczenie automatyczne z „Speisezwiebel roh”'),
    );
    // The page behind the i gets the translation too.
    await tester.tap(find.bySemanticsLabel('Skąd są te wartości'));
    await tester.pumpAndSettle();
    expect(find.text('Cebula surowa\nTłumaczenie automatyczne'), findsOne);
    expect(find.text('Speisezwiebel roh'), findsOne);
  });

  testWidgets('"often used" says it where there is no everyday name', (
    tester,
  ) async {
    Future<List<String>> chips(String language) async {
      await tester.pumpWidget(
        inApp(search(oftenUsed: [onion, 'Y441133']), language: language),
      );
      await tester.pumpAndSettle();
      return [
        for (final chip in tester.widgetList<AppChip>(find.byType(AppChip)))
          chip.text,
      ];
    }

    setScreen(tester, size: pictureScreen);
    expect(await chips('pl'), ['Cebula', 'Gulasz barani\n(Hammelgulasch)']);
    expect(await chips('en'), ['Onion', 'Mutton goulash']);
  });

  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final language in ['de', 'en', 'pl']) {
      for (final text in [1.0, 2.0]) {
        testWidgets('long names fit, ${colors.brightness.name}, $language, '
            'text ${(text * 100).round()} %, 320 x 640', (tester) async {
          for (final (page, typed) in [
            (search(oftenUsed: [onion, long]), null),
            (search(), 'Hammelgulasch'),
            (search(), ready(language).nameOf(ready(language).foods[long]!)),
            (amount(language, long), null),
            (amount(language, onion), null),
            (info(language, long), null),
            (info(language, onion), null),
          ]) {
            await tester.pumpWidget(const SizedBox());
            setScreen(tester, size: smallScreen, text: text);
            await tester.pumpWidget(
              inApp(page, colors: colors, language: language),
            );
            await tester.pumpAndSettle();
            if (typed != null) {
              await tester.enterText(find.byType(EditableText), typed);
              await tester.pumpAndSettle();
            }
            expectNothingCutOff(tester);
            setScreen(tester, size: const Size(320, 9000), text: text);
            await tester.pumpAndSettle();
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
            for (final MapEntry(key: pair, value: where) in colorPairs(
              tester,
            ).entries) {
              expect(
                contrast(pair.front, pair.back),
                greaterThanOrEqualTo(pair.isLargeText || pair.isIcon ? 3 : 4.5),
                reason: '$where: $pair',
              );
            }
          }
        });
      }
    }
  }
}
