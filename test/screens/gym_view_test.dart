// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'gym_harness.dart';
import 'week_harness.dart';

/// All texts on the page in front, in their order.
String _shown() => find
    .byType(RichText)
    .evaluate()
    .map((it) => (it.renderObject! as RenderParagraph).text.toPlainText())
    .join(' | ')
    .replaceAll('\u00a0', ' ');

/// What a screen reader says on it, in its order.
String _spoken(WidgetTester tester) {
  final all = <String>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (!data.flagsCollection.isHidden) all.add(data.label);
    node
        .debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)
        .forEach(visit);
  }

  visit(
    tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  return all
      .where((it) => it.isNotEmpty)
      .join(' | ')
      .replaceAll('\u00a0', ' ')
      .replaceAll('\n', ' ');
}

/// Another way of saying who the view is for.
final _gymWords = RegExp(
  r'\b(gym|train|trainier|trenuj|workout|muscle|muskel|mięś|macros?\b|makro)',
  caseSensitive: false,
);

void main() {
  setUpAll(loadFont);

  for (final language in ['en', 'de', 'pl']) {
    testWidgets('the simple view counts at first, leads with the calories and '
        'has no gym wording, $language', (tester) async {
      final texts = lookupAppTexts(Locale(language));
      final app = await startGym(tester, isOn: null, language: language);
      var pages = 0;
      await gymTour(app, texts, (page) async {
        pages++;
        final all = '${_shown()} ${_spoken(tester)}'.replaceAll(
          texts.gymTitle,
          '',
        );
        expect(all, isNot(matches(_gymWords)), reason: page);
        // "44 g protein, 524 kcal", which only the gym view says.
        final words = RegExp(
          '\\d g ${texts.proteinUnit}[,| ]+[\\d.,\\s]+ kcal',
        );
        if (page != 'settings') {
          expect(all, isNot(matches(words)), reason: page);
          expect(find.text('+\u00a010'), findsNothing, reason: page);
        }
      });
      expect(pages, 25);
    });
  }

  /// What each page shows, in this order, and what is said, in this order.
  const pages = <String, List<String>>{
    'cook': ['562 g protein, 6,348 kcal'],
    'meal': ['40 g', 'protein', '453', 'kcal', 'Carbs', 'Fat', 'Protein'],
    'ingredient-in-pieces': ['Grams', '1 piece', '2 g protein', '48 kcal'],
    'ingredient-in-grams': ['90 g protein', '4,200 kcal'],
    'days': ['One portion', '40 g protein', '453 kcal', 'Per day'],
    'compare': [
      '562 g protein, 6,348 kcal',
      'For 14 days, 40 g protein, 453 kcal per day',
      '1 meal a day',
      '40 g protein',
      '453 kcal',
      '2 meals a day',
      '20 g protein',
      '227 kcal',
    ],
    'finished': ['14.0 g', 'protein', '159', 'kcal', '56 g protein, 635 kcal'],
    'search': ['1.2 g protein, 30 kcal per 100 g'],
    'amount': ['Grams', '1 piece', '1.2 g protein, 30 kcal per 100 g'],
    'recipes': ['Chicken with rice', '43 g protein, 524 kcal per portion'],
    'recipe': ['44 g', 'protein', '524', 'kcal', '88 g protein, 1,049 kcal'],
    'recipe-scaled': ['16 g', 'protein', '181', 'kcal', '95 g protein, 1,086'],
    'ingredient-scaled': ['Grams', '1 piece', '16 g protein, 181 kcal'],
    'day': ['62 g', 'protein', '914', 'kcal', '23 g protein', '238 kcal'],
    'entry-food': ['Grams', '1 piece', '2 g protein', '48 kcal'],
    'entry-portion': ['23 g protein', '238 kcal'],
    'what-did-you-eat': [
      '160 g, 2 g protein, 48 kcal',
      '37 g protein, 628 kcal per portion',
    ],
    'pots': ['43 g protein, 524 kcal per portion'],
    'earlier-day': ['At least 132 g protein', '2,905', 'kcal', '700 kcal'],
    'weeks': [
      '112 g',
      'protein',
      '2,197',
      'kcal',
      'Protein: over 2 days.',
      'Calories: over 3 days.',
    ],
    'weeks-last': ['132 g', 'protein', '2,201', 'kcal', 'Over 5 of 7 days'],
    'my-foods': ['11.0 g protein, 63 kcal per 100 g'],
  };

  testWidgets('with the switch on, protein leads and the calories follow, '
      'shown and spoken', (tester) async {
    final app = await startGym(tester);
    final left = {...pages.keys};
    void expectOrder(String all, List<String> parts, String page) {
      var at = 0;
      for (final it in parts) {
        final found = all.toLowerCase().indexOf(it.toLowerCase(), at);
        expect(found, isNonNegative, reason: '$page: "$it" in: $all');
        at = found + it.length;
      }
    }

    await gymTour(app, lookupAppTexts(const Locale('en')), (page) async {
      final parts = pages[page];
      if (parts == null) return;
      left.remove(page);
      expectOrder(_shown(), parts, page);
      expectOrder(_spoken(tester), parts, '$page, spoken');
    });
    expect(left, isEmpty);
  });

  testWidgets('the switch changes the view at once and back, and it stays '
      'after a restart', (tester) async {
    final app = await startGym(tester, isOn: false);
    Future<void> flip() async {
      await app.tapTab('More');
      await app.tapText('Settings');
      await app.tapText('I train and count exactly');
      await app.systemBack();
      await app.tapTab('Cook');
    }

    expect(find.text('3 foods, 6,348 kcal so far'), findsOneWidget);
    await flip();
    expect(_shown(), contains('3 foods, 562 g protein, 6,348 kcal so far'));
    await app.restart(openFoods: gymFoods);
    expect(_shown(), contains('3 foods, 562 g protein, 6,348 kcal so far'));
    await flip();
    expect(find.text('3 foods, 6,348 kcal so far'), findsOneWidget);
    await app.restart(openFoods: gymFoods);
    expect(find.text('3 foods, 6,348 kcal so far'), findsOneWidget);
  });

  testWidgets('the comparison is one tap away, and leaves the meal alone', (
    tester,
  ) async {
    final app = await startGym(tester);
    await app.tapText('Go on with your meal');
    final before = app.store.writes;
    await app.tapText('Compare 1, 2 or 3 meals a day');
    expect(_shown(), contains('For 14 days'));
    await app.systemBack();
    expect(find.text('My meal'), findsOneWidget);
    expect(app.store.writes, before);
    await app.tapText('Compare 1, 2 or 3 meals a day');
    await app.tapText('2 meals a day');
    await app.tapText('Take 28 portions');
    expect(_shown(), contains('One of 28 portions has'));
  });

  for (final (size, text) in [(pictureScreen, 1.0), (smallScreen, 2.0)]) {
    testWidgets('the recipes stand still while their numbers are read, '
        '${size.width.round()} at ${(text * 100).round()} %', (tester) async {
      final app = await startGym(tester, size: size, text: text);
      // The first page opens with nothing read yet.
      await tester.runAsync(
        () => app.store.real.writeSetting(SettingKey.start, 'recipes'),
      );
      await tester.pumpWidget(
        MacromambaApp(
          key: UniqueKey(),
          openFoods: gymFoods,
          now: app.now,
          openStore: ({WhenLost whenLost = WhenLost.report}) async => app.store,
        ),
      );
      final row = find.text('Chili con carne');
      final places = <Offset>{};
      var withoutNumbers = 0;
      for (var i = 0; i < 2000 && (i < 3 || app.store.underWay > 0); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 1)),
        );
        await tester.pump();
        if (row.evaluate().isEmpty) continue;
        places.add(tester.getTopLeft(row));
        if (find.textContaining('…').evaluate().isNotEmpty) withoutNumbers++;
      }
      await app.finish();
      places.add(tester.getTopLeft(row));
      expect(withoutNumbers, isPositive);
      expect(_shown(), contains('37 g protein, 628 kcal per portion'));
      expect(places, hasLength(1));
    });
  }

  group('an amount', () {
    Future<CookingTester> open(WidgetTester tester, {bool isOn = true}) async {
      final app = CookingTester(tester);
      await app.start(openFoods: kitchenFoods);
      await setGym(app, isOn);
      await app.restart(openFoods: kitchenFoods);
      return app;
    }

    Future<void> addOnion(CookingTester app) async {
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
    }

    testWidgets('begins with grams, and pieces are one tap away', (
      tester,
    ) async {
      final app = await open(tester);
      await addOnion(app);
      expect(find.text('In grams'), findsOneWidget);
      await app.tapText('1 piece');
      expect(find.text('Pieces'), findsOneWidget);
      await app.tapText('Grams');
      expect(find.text('In grams'), findsOneWidget);
    });

    testWidgets('begins with pieces in the simple view, and grams are one tap '
        'away', (tester) async {
      final app = await open(tester, isOn: false);
      await addOnion(app);
      expect(find.text('Pieces'), findsOneWidget);
      await app.tapText('Grams');
      expect(find.text('In grams'), findsOneWidget);
    });

    testWidgets('grows by 10, 100 and 500 g, and nothing moves under the '
        'finger', (tester) async {
      final app = await open(tester);
      await addOnion(app);
      Finder add(String amount) => find.text('+\u00a0$amount');
      Map<String, Offset> places() => {
        for (final it in ['10', '100', '500']) it: tester.getTopLeft(add(it)),
      };
      await app.tap(add('100'));
      final before = places();
      for (final it in ['100', '500', '10']) {
        await app.tap(add(it));
        expect(places(), before);
      }
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).controller.text,
        '710',
      );
      final chips = [
        for (final it in ['Grams', '1 piece']) tester.getTopLeft(find.text(it)),
      ];
      await app.tapText('1 piece');
      expect([
        for (final it in ['Grams', '1 piece']) tester.getTopLeft(find.text(it)),
      ], chips);
    });

    testWidgets('that was entered in pieces stays so when it is only looked '
        'at', (tester) async {
      final app = await startGym(tester);
      final before = await tester.runAsync(() => storedRows(app.store.real));
      await app.tapText('Go on with your meal');
      await app.tapText('Onion');
      expect(find.text('160'), findsOneWidget);
      await app.tapText('1 piece');
      expect(find.text('2'), findsOneWidget);
      await app.tapText('Grams');
      await app.tapText('Save');
      expect(await tester.runAsync(() => storedRows(app.store.real)), before);
    });

    testWidgets('that is typed the same is stored the same', (tester) async {
      final rows = <Object?>[];
      for (final isOn in [false, true]) {
        final app = await open(tester, isOn: isOn);
        await addOnion(app);
        await app.tapText('Grams');
        await app.type('120');
        await app.tapText('Put it in the pot');
        await app.tapText('Add a food');
        await app.choose('Butter');
        await app.tapText('1 slice');
        await app.type('3');
        await app.tapText('Put it in the pot');
        rows.add(
          await tester.runAsync(
            () => app.store.real.select(
              'SELECT food_key, food_name, nutrients, amount, unit, grams '
              'FROM recipe_ingredient ORDER BY position',
            ),
          ),
        );
        await tester.pumpWidget(const SizedBox());
      }
      expect((rows.first! as List<Object?>).length, 2);
      expect('${rows.last}', '${rows.first}');
    });
  });

  group('protein that is', () {
    Future<CookingTester> eaten(
      WidgetTester tester,
      Map<String, Nutrients> foods,
    ) async {
      final app = CookingTester(tester)..now = () => DateTime(2026, 12, 31, 13);
      await app.start();
      await tester.runAsync(() async {
        for (final MapEntry(key: name, value: values) in foods.entries) {
          for (final day in ['2026-12-30', '2026-12-31']) {
            await eatFood(app.store.real, name, values, day, '10:00');
          }
        }
      });
      await setGym(app, true);
      await app.restart();
      await app.tapTab('My day');
      return app;
    }

    void expectNoZero(WidgetTester tester) {
      for (final all in [_shown(), _spoken(tester)]) {
        expect(all, isNot(matches(RegExp(r'(^|[^\d.,])0(\.0)? g'))));
      }
    }

    testWidgets('unknown is never a zero', (tester) async {
      final app = await eaten(tester, {'Mystery bread': dish(250, 40, 3)});
      expect(_shown(), contains('Protein unknown | 250 | kcal'));
      expectNoZero(tester);
      await app.tapLabel('Weeks');
      expect(_shown(), contains('Protein unknown'));
      expectNoZero(tester);
      await app.systemBack();
      await app.tapText('I ate something');
      expect(_shown(), contains('100 g, protein unknown, 250 kcal'));
      expectNoZero(tester);
    });

    testWidgets('partly unknown is "at least"', (tester) async {
      final app = await eaten(tester, {
        'Mystery bread': dish(250, 40, 3),
        'Quark': dish(100, 4, 1, 20),
      });
      expect(_shown(), contains('At least 20 g protein | 350 | kcal'));
      await app.tapLabel('Weeks');
      expectNoZero(tester);
      expect(_spoken(tester).toLowerCase(), contains('at least 20 g'));
    });

    testWidgets('only traces is said so', (tester) async {
      await eaten(tester, {
        'Tea': Nutrients({
          Nutrient.calories: Amount.known(1),
          Nutrient.protein: const Amount.traces(),
        }),
      });
      expect(_shown(), contains('Traces of protein'));
      expectNoZero(tester);
    });

    testWidgets('unknown in one ingredient is "at least" in the recipe', (
      tester,
    ) async {
      final app = await startGym(tester);
      await app.tapTab('Recipes');
      await app.type('Stew 14');
      expect(_shown(), contains('at least'));
      await app.tap(find.text('Stew 14').last);
      expect(_shown(), matches(RegExp(r'At least \d+ g protein')));
      expect(_shown(), contains('Protein unknown, calories unknown'));
      expectNoZero(tester);
    });

    testWidgets('not there because only the calories were given makes the day '
        '"at least"', (tester) async {
      final app = await eaten(tester, {'Quark': dish(100, 4, 1, 20)});
      await tester.runAsync(
        () => DayStore(
          app.store.real,
        ).add(Eaten.number('Pizza', 900), (day: '2026-12-31', time: '12:00')),
      );
      await app.restart();
      await app.tapTab('My day');
      expect(_shown(), contains('At least 20 g protein | 1,000 | kcal'));
      expectNoZero(tester);
    });
  });

  testWidgets('a value of the switch from another version is the simple view', (
    tester,
  ) async {
    final app = await startGym(tester, isOn: false);
    await tester.runAsync(
      () => app.store.real.writeSetting(SettingKey.view, 'future'),
    );
    await app.restart(openFoods: gymFoods);
    expect(find.text('3 foods, 6,348 kcal so far'), findsOneWidget);
  });
}
