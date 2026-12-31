// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/bin_page.dart';
import 'package:macromamba/screens/delete_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/widgets/app_rows.dart';

import '../widgets/harness.dart';
import 'bin_harness.dart';
import 'cook_harness.dart';

void main() {
  setUpAll(loadFont);

  List<String> rows(WidgetTester tester) => [
    for (final it in tester.widgetList<AppRow>(find.byType(AppRow)))
      [it.title, ?it.text].join(' | '),
  ];

  Future<void> openBin(CookingTester app) async {
    await app.tapText('More');
    await app.tapText('Bin');
    expect(find.byType(BinPage), findsOneWidget);
  }

  testWidgets('a deleted recipe is in the bin, also after a restart, and comes '
      'back whole', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Minced beef': 500, 'Onion': 160});
    await app.setPortions(4);
    await app.tapText('Finished weight');
    await app.type('600');
    await app.tapText('Done');
    await app.tapText('Save');
    await app.type('Chili');
    await app.tapText('Save');
    final before = rows(tester);
    expect(before, contains(startsWith('Finished weight | 600 g')));

    await app.tapLabel('More for this recipe');
    expect(find.text('You can get it back for 4 weeks.'), findsOneWidget);
    await app.tapText('Delete');
    expect(find.text('Delete this recipe?'), findsOneWidget);
    expect(
      find.text(
        'You can bring it back for 4 weeks. You’ll find it in the bin, '
        'under More.',
      ),
      findsOneWidget,
    );
    await app.tapText('Keep it');
    await app.tapText('Delete');
    await app.tapText('Delete');
    expect(find.byType(RecipePage), findsNothing);
    expect(find.text('No recipes yet'), findsOneWidget);
    expect(find.text('Deleted. It’s in the bin, under More.'), findsOneWidget);

    await app.restart();
    await openBin(app);
    expect(rows(tester), ['Chili | 4 portions\nGone in 28 days']);
    await app.tapText('Bring back');
    expect(rows(tester), ['Chili: back in your recipes']);
    expect(find.text('Empty the bin now'), findsNothing);
    await app.systemBack();
    await app.tapText('Recipes');
    await app.tapText('Chili');
    expect(rows(tester), before);
    await app.systemBack();
    await openBin(app);
    expect(find.text('The bin is empty'), findsOneWidget);
  });

  testWidgets('lists everything with its time, and is read out in that '
      'order', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.fillBin();
    await openBin(app);
    expect(rows(tester), [
      'Tuna salad | 2 portions\nGone in 27 days',
      'Cheesecake | 2 portions\nGone in 12 days',
      'Food “Old muesli” | Gone in 3 days',
      'Unfinished meal: Minced beef and 1 more | Gone soon',
    ]);
    expect(
      [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          if (node.label.isNotEmpty) node.label,
      ],
      [
        'Back',
        'Bin',
        'Everything here disappears for good after 4 weeks.',
        'Tuna salad\n2 portions\nGone in 27 days\nBring back',
        'Cheesecake\n2 portions\nGone in 12 days\nBring back',
        'Food “Old muesli”\nGone in 3 days\nBring back',
        'Unfinished meal: Minced beef and 1 more\nGone soon\nBring back',
        'Empty the bin now',
      ],
    );
    expect(
      tester.getSemantics(find.text('Tuna salad')),
      isSemantics(isButton: true, hasTapAction: true),
    );
  });

  testWidgets('names of foods are in the language of the app', (tester) async {
    final app = CookingTester(tester);
    await app.start(language: 'de');
    await app.fillBin();
    await app.tapText('Mehr');
    await app.tapText('Papierkorb');
    expect(
      rows(tester).last,
      'Angefangenes Essen: Hackfleisch und 1 weitere Zutat | Bald weg',
    );
  });

  testWidgets('an own food is in the search again', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.fillBin();
    await openBin(app);
    await app.tapText('Food “Old muesli”');
    expect(rows(tester)[2], 'Old muesli: back in My foods');
    await app.systemBack();
    await app.tapText('My foods');
    expect(find.text('Old muesli'), findsOneWidget);
  });

  testWidgets('an unfinished meal and the open one change places', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Rice, dry': 250});
    await app.systemBack();
    await app.tapLabel('Search for a food');
    await app.pick('Minced beef', 500);
    await app.systemBack();
    await openBin(app);
    expect(rows(tester), [
      'Unfinished meal: Rice, dry | Gone in 28 days\n'
          'Your open meal then comes in here.',
    ]);
    await app.tapText('Bring back');
    expect(rows(tester), [
      'Unfinished meal: Minced beef | Gone in 28 days\n'
          'Your open meal then comes in here.',
      'Rice, dry: back in Cook',
    ]);
    expect(await app.stored(), ['Rice, dry 250']);
    // And back again.
    await app.tapText('Bring back');
    expect(rows(tester), [
      'Minced beef: back in Cook',
      'Unfinished meal: Rice, dry | Gone in 28 days\n'
          'Your open meal then comes in here.',
    ]);
    expect(await app.stored(), ['Minced beef 500']);
  });

  testWidgets('a quick second tap on “Bring back” brings nothing else '
      'back', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Rice, dry': 250});
    await app.systemBack();
    await app.tapLabel('Search for a food');
    await app.pick('Minced beef', 500);
    await app.systemBack();
    await openBin(app);
    final place = tester.getCenter(find.text('Bring back'));
    await tester.tapAt(place);
    await app.finish();
    // The meal that was open stands there now.
    expect(tester.getRect(find.byType(AppRow).first).contains(place), isTrue);
    expect(rows(tester).first, startsWith('Unfinished meal: Minced beef'));
    await tester.tapAt(place);
    await app.finish();
    expect(await app.stored(), ['Rice, dry 250']);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(place);
    await app.finish();
    expect(await app.stored(), ['Minced beef 500']);
  });

  testWidgets('a quick second tap on “Delete” does not answer the '
      'question', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Rice, dry': 250});
    await app.tapText('Save');
    await app.type('Rice');
    await app.tapText('Save');
    await app.tapLabel('More for this recipe');
    await app.tapText('Delete');
    expect(find.byType(DeletePage), findsOneWidget);
    // Wherever the first one was.
    final delete = tester.getCenter(find.text('Delete'));
    await app.tapText('Keep it');
    await tester.tap(find.text('Delete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tapAt(delete);
    await app.finish();
    expect(find.byType(DeletePage), findsOneWidget);
    await app.tapText('Delete');
    expect(find.text('No recipes yet'), findsOneWidget);
  });

  testWidgets('emptying asks first and says how many go; two quick taps do '
      'nothing more', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Rice, dry': 250});
    await app.systemBack();
    await app.fillBin();
    await app.restart();
    // The one whose time was over has gone at the start; the meal that was
    // open is there now.
    await openBin(app);
    expect(rows(tester), hasLength(4));
    final empty = find.text('Empty the bin now');
    final place = tester.getCenter(empty);
    await tester.tapAt(place);
    await tester.pump(const Duration(milliseconds: 20));
    await tester.tapAt(place);
    await app.finish();
    expect(
      find.text('4 things will be gone for good. You can’t undo that.'),
      findsOneWidget,
    );
    // The safe button stands where the other one was.
    await tester.tapAt(place);
    await app.finish();
    expect(rows(tester), hasLength(4));

    await app.tapText('Tuna salad');
    await app.tapText('Empty the bin now');
    expect(
      find.text('3 things will be gone for good. You can’t undo that.'),
      findsOneWidget,
    );
    app.store.problem = StoreProblem.other;
    await app.tapText('Empty the bin');
    expect(find.text('Empty the bin?'), findsOneWidget);
    app.store.problem = null;
    final writing = app.store.slowly = Completer<void>();
    await tester.tap(find.text('Empty the bin'));
    await tester.pump();
    await tester.tap(find.text('Empty the bin'));
    writing.complete();
    app.store.slowly = null;
    await app.finish();
    expect(find.text('The bin is empty'), findsOneWidget);
    expect(find.byType(AppRow), findsNothing);
    await app.systemBack();
    await app.tapText('Recipes');
    expect(rows(tester).single, startsWith('Tuna salad'));
    await app.tapText('Cook');
    // There is no way back to a meal that was erased.
    expect(find.textContaining('Back to the meal before'), findsNothing);
    await app.restart();
    await openBin(app);
    expect(find.text('The bin is empty'), findsOneWidget);
  });

  testWidgets('one thing is one', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook(const {'Rice, dry': 250});
    await app.systemBack();
    await app.tapLabel('Search for a food');
    await app.pick('Onion', 1);
    await app.systemBack();
    await openBin(app);
    await app.tapText('Empty the bin now');
    expect(
      find.text('1 thing will be gone for good. You can’t undo that.'),
      findsOneWidget,
    );
  });

  testWidgets('a store that fails brings nothing back and says so there', (
    tester,
  ) async {
    final app = CookingTester(tester);
    await app.start();
    await app.fillBin();
    app.store.readProblem = StoreProblem.other;
    await openBin(app);
    expect(find.textContaining('We can’t read that right now'), findsOneWidget);
    expect(find.text('The bin is empty'), findsNothing);
    app.store.readProblem = null;
    await app.tapText('Try again');
    app.store.problem = StoreProblem.other;
    await app.tapText('Cheesecake');
    expect(rows(tester), hasLength(4));
    expect(find.textContaining('back in'), findsNothing);
    expect(find.byType(AppNote), findsOneWidget);
    app.store.problem = null;
    await app.tapText('Cheesecake');
    expect(find.text('Cheesecake: back in your recipes'), findsOneWidget);
    expect(find.byType(AppNote), findsNothing);
  });
}
