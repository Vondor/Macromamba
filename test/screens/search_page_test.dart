// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/often_used.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';

void _nothing(BuildContext context, Food food) {}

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

  Future<void> start(
    WidgetTester tester, {
    FakeStore? store,
    OpenFoods? openFoods,
  }) async {
    setScreen(tester, size: pictureScreen);
    await tester.pumpWidget(
      MacromambaApp(
        openStore: ({WhenLost whenLost = WhenLost.report}) async =>
            store ?? FakeStore(),
        openFoods: openFoods ?? ready,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump();
  }

  Future<void> openSearch(WidgetTester tester) =>
      tap(tester, find.text('Butter, rice, chicken …'));

  List<String> rows(WidgetTester tester) => [
    for (final row in tester.widgetList<AppRow>(find.byType(AppRow))) row.title,
  ];
  List<String> chips(WidgetTester tester) => [
    for (final chip in tester.widgetList<AppChip>(find.byType(AppChip)))
      chip.text,
  ];

  testWidgets('from the first page to a food and back', (tester) async {
    await start(tester);
    expect(find.text('What are you cooking?'), findsOneWidget);
    await openSearch(tester);
    expect(find.text('Add a food'), findsOneWidget);
    // Typing starts without another tap.
    expect(tester.testTextInput.isVisible, isTrue);

    // One frame after the key the foods are there.
    await type(tester, 'butt');
    expect(rows(tester).first, 'Butter');
    expect(find.textContaining('747 kcal per 100 g'), findsWidgets);

    await tap(tester, find.widgetWithText(AppRow, 'Butter').first);
    expect(find.byType(SearchPage), findsNothing);
    // It is not in the pot yet: the next page asks how much.
    expect(find.text('Butter'), findsOneWidget);
    expect(find.text('How much?'), findsOneWidget);
    // Whatever our list takes for "some".
    expect(find.text('We take “some” as'), findsOneWidget);
    expect(find.text('That adds'), findsOneWidget);
  });

  testWidgets('the page hands over the food that was picked', (tester) async {
    setScreen(tester, size: pictureScreen);
    Food? picked;
    await tester.pumpWidget(
      inApp(
        Builder(
          builder: (context) => AppButton(
            'open',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SearchPage(
                  openFoods: ready,
                  oftenUsed: starterFoods,
                  onPick: (context, food) {
                    picked = food;
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tap(tester, find.text('open'));
    await tap(tester, find.widgetWithText(AppChip, 'Onion'));
    expect(picked?.code, 'G480100');

    await tap(tester, find.text('open'));
    await type(tester, 'olive oil');
    await tap(tester, find.widgetWithText(AppRow, 'Olive oil').first);
    expect(picked?.code, 'Q120000');
  });

  testWidgets('each row hands over its own food', (tester) async {
    setScreen(tester, size: pictureScreen);
    final foods = ready('en');
    final expected = foods.find('butter').foods;
    Food? picked;
    await tester.pumpWidget(
      inApp(
        Builder(
          builder: (context) => AppButton(
            'open',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SearchPage(
                  openFoods: ready,
                  oftenUsed: starterFoods,
                  onPick: (context, food) {
                    picked = food;
                    Navigator.of(context).pop();
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (final i in [2, 1]) {
      await tap(tester, find.text('open'));
      await type(tester, 'butter');
      await tap(tester, find.byType(AppRow).at(i));
      expect(picked?.code, expected[i].code);
    }
    // Also one that has to be scrolled to.
    await tap(tester, find.text('open'));
    await type(tester, 'butter');
    final last = find.widgetWithText(AppRow, foods.nameOf(expected[14]));
    await tester.scrollUntilVisible(
      last,
      200,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(last.first);
    await tester.pumpAndSettle();
    await tap(tester, last.first);
    expect(picked?.code, expected[14].code);
  });

  testWidgets('no more than 200 letters can be typed', (tester) async {
    await start(tester);
    await openSearch(tester);
    await type(tester, 'a' * 300);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'a' * 200);
    expect(rows(tester), ['Add it yourself']);
    expect(find.textContaining('Nothing found'), findsOneWidget);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('the typed word is level with the icon, text '
        '${(text * 100).round()} %', (tester) async {
      setScreen(tester, size: smallScreen, text: text);
      await tester.pumpWidget(
        inApp(
          SearchPage(
            openFoods: ready,
            oftenUsed: starterFoods,
            onPick: _nothing,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await type(tester, 'butter');
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.byType(EditableText)).dy,
        closeTo(
          tester
              .getCenter(
                find.descendant(
                  of: find.byType(TextField),
                  matching: find.byType(AppIcon),
                ),
              )
              .dy,
          2,
        ),
      );
    });
  }

  testWidgets('back leads to the first page, with nothing picked', (
    tester,
  ) async {
    await start(tester);
    for (final goBack in [
      () => tester.tap(find.bySemanticsLabel('Back')),
      () => tester.binding.handlePopRoute(),
    ]) {
      await openSearch(tester);
      await type(tester, 'butt');
      await goBack();
      await tester.pumpAndSettle();
      expect(find.byType(SearchPage), findsNothing);
      expect(find.text('What are you cooking?'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
    }
  });

  testWidgets('"often used" starts with the fixed list', (tester) async {
    await start(tester);
    const starters = [
      'Onion',
      'Butter',
      'Rice',
      'Minced beef',
      'Egg',
      'Potatoes',
      'Pasta',
      'Rapeseed oil',
    ];
    expect(chips(tester), starters);
    await openSearch(tester);
    expect(chips(tester), starters);
    // They make room for what is typed.
    await type(tester, 'leek');
    expect(chips(tester), isEmpty);
    expect(rows(tester).first, 'Leek');
  });

  testWidgets('"often used" follows the user', (tester) async {
    await start(
      tester,
      store: FakeStore()
        ..rows = [
          {
            'food_source': 'basic',
            'food_key': 'Q120000',
            'times': 2,
            'last_used': 5,
          },
          {
            'food_source': 'basic',
            'food_key': 'G480100',
            'times': 7,
            'last_used': 1,
          },
          // A food that a newer food file no longer has.
          {
            'food_source': 'basic',
            'food_key': 'gone',
            'times': 9,
            'last_used': 1,
          },
        ],
    );
    expect(chips(tester).take(3), ['Onion', 'Olive oil', 'Butter']);
  });

  testWidgets('foods that are gone take up no place in "often used"', (
    tester,
  ) async {
    await start(
      tester,
      store: FakeStore()
        ..rows = [
          for (var i = 0; i < 9; i++)
            {
              'food_source': 'basic',
              'food_key': 'gone$i',
              'times': 9,
              'last_used': i,
            },
          {
            'food_source': 'basic',
            'food_key': 'Q120000',
            'times': 1,
            'last_used': 1,
          },
        ],
    );
    expect(chips(tester), hasLength(8));
    expect(chips(tester).first, 'Olive oil');
    await openSearch(tester);
    expect(chips(tester), hasLength(8));
  });

  testWidgets('no heading with nothing below it', (tester) async {
    await tester.pumpWidget(
      inApp(
        SearchPage(
          openFoods: ready,
          oftenUsed: const ['gone'],
          onPick: _nothing,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Often used'), findsNothing);
  });

  testWidgets('a store that can’t be read leaves the fixed list', (
    tester,
  ) async {
    await tester.pumpWidget(
      inApp(
        CookPage(
          store: FakeStore()..readProblem = StoreProblem.damaged,
          openFoods: ready,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(chips(tester).first, 'Onion');
  });

  testWidgets('a long list says how to get a shorter one', (tester) async {
    await start(tester);
    await openSearch(tester);
    await type(tester, 'cheese');
    // Rows are built only when they come into sight.
    expect(rows(tester).length, lessThan(20));
    expect(find.textContaining('These are the first'), findsNothing);
    setScreen(tester, size: const Size(390, 4000));
    await tester.pumpAndSettle();
    expect(rows(tester), hasLength(21));
    expect(rows(tester).last, 'Add it yourself');
    expect(find.textContaining('These are the first 20 of '), findsOneWidget);
    await type(tester, 'pistachio');
    expect(find.textContaining('These are the first'), findsNothing);
  });

  testWidgets('nothing found: only what works is offered', (tester) async {
    await start(tester);
    await openSearch(tester);
    await type(tester, 'grandma’s jam');
    expect(find.text('Nothing found for “grandma’s jam”'), findsOneWidget);
    expect(rows(tester), ['Add it yourself']);
    expect(
      [
        for (final button in tester.widgetList<AppButton>(
          find.byType(AppButton),
        ))
          button.text,
      ],
      ['Search for “jam”'],
    );
    expect(find.textContaining('Scan'), findsNothing);
    await tap(tester, find.text('Search for “jam”'));
    expect(rows(tester).first, 'Jam');
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'jam');

    await type(tester, 'xqzvw');
    expect(find.textContaining('Check the spelling'), findsOneWidget);
    expect(find.byType(AppButton), findsNothing);
  });

  testWidgets('foods that can’t be loaded get a page of their own', (
    tester,
  ) async {
    var isBroken = true;
    var attempts = 0;
    await start(
      tester,
      openFoods: (language) async {
        attempts++;
        return isBroken ? throw StateError('made up') : ready(language);
      },
    );
    expect(find.text('We can’t load the foods'), findsOneWidget);
    expect(find.textContaining('restart your phone'), findsOneWidget);
    expect(find.textContaining('Don’t delete the app'), findsOneWidget);
    expect(find.textContaining('Nothing found'), findsNothing);
    expect(find.textContaining('made up'), findsNothing);
    // The other tabs still work.
    await tap(tester, find.text('More'));
    expect(find.text('Settings'), findsOneWidget);
    await tap(tester, find.text('Cook'));

    await tap(tester, find.text('Try again'));
    expect(find.text('We can’t load the foods'), findsOneWidget);
    isBroken = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('What are you cooking?'), findsOneWidget);
    expect(attempts, 3);
  });

  testWidgets('the search page itself can wait, fail and be left', (
    tester,
  ) async {
    setScreen(tester, size: pictureScreen);
    final opening = Completer<FoodCatalogue>();
    await tester.pumpWidget(
      inApp(
        SearchPage(
          openFoods: (_) => opening.future,
          oftenUsed: starterFoods,
          onPick: _nothing,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('Add a food'), findsOneWidget);
    expect(find.text('One moment …'), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('One moment …'), findsOneWidget);
    opening.completeError(StateError('made up'));
    await tester.pumpAndSettle();
    expect(find.text('We can’t load the foods'), findsOneWidget);
    expect(find.bySemanticsLabel('Back'), findsOneWidget);
  });

  testWidgets('another language brings its names', (tester) async {
    Widget page(String language) => inApp(
      CookPage(store: FakeStore(), openFoods: ready),
      language: language,
    );
    await tester.pumpWidget(page('en'));
    await tester.pumpAndSettle();
    expect(chips(tester).first, 'Onion');
    await tester.pumpWidget(page('pl'));
    await tester.pumpAndSettle();
    expect(chips(tester).first, 'Cebula');
  });

  testWidgets('another language changes what is found', (tester) async {
    Widget page(String language) => inApp(
      SearchPage(openFoods: ready, oftenUsed: starterFoods, onPick: _nothing),
      language: language,
    );
    await tester.pumpWidget(page('en'));
    await tester.pumpAndSettle();
    await type(tester, 'mak');
    expect(rows(tester), isNot(contains('Mąka')));
    await tester.pumpWidget(page('pl'));
    await tester.pumpAndSettle();
    expect(rows(tester).take(2), ['Mak', 'Mąka']);
    expect(find.text('mak'), findsOneWidget);
  });

  testWidgets('a late answer for the old language is not shown', (
    tester,
  ) async {
    final openings = {
      for (final language in ['en', 'pl']) language: Completer<FoodCatalogue>(),
    };
    Widget page(String language) => inApp(
      CookPage(
        store: FakeStore(),
        openFoods: (language) => openings[language]!.future,
      ),
      language: language,
    );
    await tester.pumpWidget(page('en'));
    await tester.pump();
    await tester.pumpWidget(page('pl'));
    await tester.pump();
    openings['pl']!.complete(ready('pl'));
    await tester.pumpAndSettle();
    expect(chips(tester).first, 'Cebula');
    openings['en']!.complete(ready('en'));
    await tester.pumpAndSettle();
    expect(chips(tester).first, 'Cebula');
  });

  testWidgets('a Polish name stands above the original one', (tester) async {
    setScreen(tester, size: pictureScreen);
    await tester.pumpWidget(
      inApp(
        SearchPage(openFoods: ready, oftenUsed: starterFoods, onPick: _nothing),
        language: 'pl',
      ),
    );
    await tester.pumpAndSettle();
    // Found by either name.
    for (final typed in ['Gulasz barani', 'Hammelgulasch']) {
      await type(tester, typed);
      expect(rows(tester).first, 'Gulasz barani');
      expect(
        tester.widget<AppRow>(find.byType(AppRow).first).text,
        startsWith('„Hammelgulasch”\n'),
      );
    }
    // The everyday name goes first, and what it is exactly below it.
    await type(tester, 'cebula');
    expect(rows(tester).first, 'Cebula');
    expect(
      tester.widget<AppRow>(find.byType(AppRow).first).text,
      startsWith('Cebula surowa\n„Speisezwiebel roh”\n'),
    );
    // Nothing was translated where the word is the same.
    await type(tester, 'tofu');
    expect(rows(tester).first, 'Tofu');
    expect(
      tester.widget<AppRow>(find.byType(AppRow).first).text,
      isNot(contains('„')),
    );
  });

  testWidgets('the keyboard keeps the field and what is in it', (tester) async {
    // With the keyboard so little is left that the page scrolls as a whole.
    setScreen(tester, size: smallScreen);
    await tester.pumpWidget(
      inApp(
        SearchPage(openFoods: ready, oftenUsed: starterFoods, onPick: _nothing),
      ),
    );
    await tester.pumpAndSettle();
    await type(tester, 'butt');
    final field = tester.state(find.byType(EditableText));
    for (final keyboard in [260.0, 0.0]) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
      expect(tester.state(find.byType(EditableText)), same(field));
      expect((field as EditableTextState).widget.focusNode.hasFocus, isTrue);
      expect(rows(tester).first, 'Butter');
    }
  });

  testWidgets('the screen reader hears how much was found, in order', (
    tester,
  ) async {
    await start(tester);
    expect(
      tester.getSemantics(find.text('Butter, rice, chicken …').first).label,
      'Search for a food',
    );
    await openSearch(tester);
    await type(tester, 'bulgur');
    expect(
      find.semantics.byPredicate(
        (node) =>
            node.getSemanticsData().flagsCollection.isLiveRegion &&
            RegExp(r'^\d+ foods found$').hasMatch(node.label),
      ),
      findsOne,
    );
    final spoken = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ].join(' / ');
    expect(
      spoken,
      matches(
        RegExp(
          r'Back / Add a food / Search for a food[^/]*/ '
          r'Not in the list\? Add it yourself / \d+ foods found / '
          r'Bulgur\n[^/]*kcal per 100 g',
        ),
      ),
    );
  });

  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final language in ['de', 'en', 'pl']) {
      for (final text in [1.0, 2.0]) {
        testWidgets('all pages, ${colors.brightness.name}, $language, text '
            '${(text * 100).round()} %, 320 x 640', (tester) async {
          Future<void> check() async {
            setScreen(tester, size: smallScreen, text: text);
            await tester.pumpAndSettle();
            expectNothingCutOff(tester);
            // On a very high screen, where nothing is half scrolled out.
            setScreen(tester, size: const Size(320, 9000), text: text);
            await tester.pumpAndSettle();
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
          }

          Future<void> show(Widget page) async {
            await tester.pumpWidget(const SizedBox());
            await tester.pumpWidget(
              inApp(page, colors: colors, language: language),
            );
            await check();
          }

          Future<FoodCatalogue> broken(String _) async =>
              throw StateError('made up');
          await show(CookPage(store: FakeStore(), openFoods: ready));
          await show(CookPage(store: FakeStore(), openFoods: broken));
          await show(
            SearchPage(
              openFoods: broken,
              oftenUsed: starterFoods,
              onPick: _nothing,
            ),
          );
          await show(
            SearchPage(
              openFoods: ready,
              oftenUsed: starterFoods,
              onPick: _nothing,
            ),
          );
          for (final typed in [
            'butt',
            'Wurst',
            'cheese',
            'xqzvw jam dżem Marmelade',
            'Donaudampfschifffahrtsgesellschaft',
          ]) {
            await type(tester, typed);
            await check();
          }
          final texts = lookupAppTexts(Locale(language));
          expect(find.text(texts.nothingFoundHint), findsOneWidget);
        });
      }
    }
  }
}
