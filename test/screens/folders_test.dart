// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/recipes.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/folder_choice_pages.dart';
import 'package:macromamba/screens/folder_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/recipes_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tools/ci/store_check.dart' show fillWithRecipes, putInFolders;
import '../data/store_helper.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'folder_harness.dart';

const _dots = 'More for your recipes';
const _folderDots = 'More for this folder';
const _asPictured = [
  'Baking: Banana bread, Cheesecake',
  'Meal prep: Chicken with rice, Chili con carne, Overnight oats',
  '-: Lasagne, Pancakes, Potato soup',
];

/// The pages for folders, in the whole app with the real store.
void main() {
  setUpAll(loadFont);

  List<String> shownTexts(WidgetTester tester) => [
    for (final text in tester.widgetList<AppText>(find.byType(AppText)))
      text.text.replaceAll(RegExp('[\u00a0\u202f]'), ' '),
  ];

  Finder saying(String text) => find.textContaining(text);

  /// The page Recipes, with these recipes in these folders.
  Future<CookingTester> open(
    WidgetTester tester, [
    Map<String?, Map<String, int>> folders = pictured,
  ]) async {
    final app = CookingTester(tester);
    await app.start();
    await app.fillFolders(folders);
    await app.restart();
    await app.tapText('Recipes');
    return app;
  }

  /// All that the pages know, to change something behind an open page.
  Recipes recipesOf(WidgetTester tester) => tester
      .widget<RecipesPage>(find.byType(RecipesPage, skipOffstage: false))
      .pages
      .recipes;

  Future<void> behindThePage(
    CookingTester app,
    Future<void> Function(Recipes recipes) change,
  ) async {
    unawaited(change(recipesOf(app.tester)));
    await app.finish();
  }

  Future<void> pick(CookingTester app, List<String> names) async {
    await app.tapLabel(_dots);
    await app.tapText('Put recipes in folders');
    for (final name in names) {
      await app.tapText(name);
    }
  }

  const noFolders = {
    null: {'Lasagne': 640, 'Pancakes': 420},
  };

  group('without folders', () {
    testWidgets(
      'the page of the recipes looks as before, apart from the dots',
      (tester) async {
        final app = await open(tester, noFolders);
        expect(shownTexts(tester), containsAllInOrder(['Recipes', 'Lasagne']));
        expect(app.rows, ['Lasagne', 'Pancakes']);
        expect(app.textOf('Lasagne'), '640 kcal per portion');
        expect(find.text('Without a folder'), findsNothing);
        expect(find.byTooltip(_dots), findsNothing);
        expect(find.bySemanticsLabel(_dots), findsOneWidget);
        // The plus is where it was, at the edge.
        expect(
          tester.getCenter(find.bySemanticsLabel(_dots)).dx,
          lessThan(tester.getCenter(find.bySemanticsLabel('New recipe')).dx),
        );
        await app.type('lasa');
        expect(app.rows, ['Lasagne']);
        expect(app.textOf('Lasagne'), '640 kcal per portion');
      },
    );

    testWidgets('and without recipes there are no dots either', (tester) async {
      final app = CookingTester(tester);
      await app.start();
      await app.tapText('Recipes');
      expect(find.bySemanticsLabel(_dots), findsNothing);
      // The plus, and the button that says the same.
      expect(find.bySemanticsLabel('New recipe'), findsNWidgets(2));
    });
  });

  testWidgets('folders come first, then what is in none; a folder shows its '
      'own', (tester) async {
    final app = await open(tester);
    expect(app.rows, [
      'Baking',
      'Meal prep',
      'Lasagne',
      'Pancakes',
      'Potato soup',
    ]);
    expect(app.textOf('Baking'), '2 recipes');
    expect(app.textOf('Meal prep'), '3 recipes');
    expect(
      shownTexts(tester),
      containsAllInOrder(['Meal prep', 'Without a folder', 'Lasagne']),
    );
    await app.tapText('Meal prep');
    expect(app.rows, [
      'Chicken with rice',
      'Chili con carne',
      'Overnight oats',
    ]);
    expect(app.textOf('Chili con carne'), '628 kcal per portion');
    await app.tapText('Chili con carne');
    expect(find.byType(RecipePage), findsOneWidget);
    await app.systemBack();
    expect(find.byType(FolderPage), findsOneWidget);
    await app.systemBack();
    expect(app.rows, hasLength(5));
  });

  testWidgets(
    'the search finds recipes in every folder and says in which one',
    (tester) async {
      final app = await open(tester);
      await app.type('ch');
      expect(app.rows, ['Cheesecake', 'Chicken with rice', 'Chili con carne']);
      expect(app.textOf('Cheesecake'), 'In Baking, 380 kcal per portion');
      expect(
        app.textOf('Chili con carne'),
        'In Meal prep, 628 kcal per portion',
      );
      await app.type('lasagne');
      expect(app.textOf('Lasagne'), '640 kcal per portion');
      await app.type('zzz');
      expect(app.rows, isEmpty);
      expect(find.text('Without a folder'), findsNothing);
      await app.type('');
      expect(app.rows, hasLength(5));
    },
  );

  group('moving several at once', () {
    testWidgets('makes the folder on the way', (tester) async {
      final app = await open(tester, {
        null: {for (final it in pictured.values) ...it},
      });
      await pick(app, ['Banana bread', 'Cheesecake']);
      await app.tapText('Choose a folder for 2 recipes');
      expect(app.rows, ['No folder', 'New folder']);
      await app.tapText('New folder');
      expect(find.text('The 2 recipes go in there.'), findsOneWidget);
      await app.type('  Baking ');
      await app.tapText('Save');
      expect(find.byType(FolderNamePage), findsNothing);
      expect(find.byType(PickRecipesPage), findsNothing);
      expect(find.text('2 recipes are now in Baking'), findsOneWidget);
      expect(app.rows.first, 'Baking');
      expect(await app.storedFolders(), [
        'Baking: Banana bread, Cheesecake',
        startsWith('-: Chicken with rice, '),
      ]);
      await app.restart();
      await app.tapText('Recipes');
      expect(app.textOf('Baking'), '2 recipes');
    });

    testWidgets(
      'keeps the ticks while searching, and names those out of sight',
      (tester) async {
        final app = await open(tester);
        await pick(app, ['Banana bread', 'Lasagne']);
        expect(app.textOf('Banana bread'), 'In Baking, 290 kcal per portion');
        expect(app.rows, hasLength(8));
        await app.type('ch');
        expect(app.rows, [
          'Cheesecake',
          'Chicken with rice',
          'Chili con carne',
        ]);
        expect(find.text('Also picked: Banana bread, Lasagne'), findsOneWidget);
        await app.tapText('Chili con carne');
        expect(find.text('Choose a folder for 3 recipes'), findsOneWidget);
        await app.type('');
        expect(saying('Also picked'), findsNothing);
        expect(app.rows.where((it) => it.startsWith('x ')), [
          'x Banana bread',
          'x Chili con carne',
          'x Lasagne',
        ]);
        // A tick goes again too.
        await app.tapText('Banana bread');
        await app.tapText('Choose a folder for 2 recipes');
        await app.tapText('Baking');
        expect(await app.storedFolders(), [
          'Baking: Banana bread, Cheesecake, Chili con carne, Lasagne',
          'Meal prep: Chicken with rice, Overnight oats',
          '-: Pancakes, Potato soup',
        ]);
      },
    );

    testWidgets('many out of sight are counted', (tester) async {
      final app = await open(tester);
      await pick(app, ['Banana bread', 'Lasagne', 'Pancakes', 'Potato soup']);
      await app.type('ch');
      expect(saying('Also picked: Banana bread, Lasagne'), findsOneWidget);
      expect(saying('Potato soup'), findsNothing);
    });

    testWidgets('says what is missing without any, and goes on with one', (
      tester,
    ) async {
      final app = await open(tester);
      await pick(app, []);
      await app.tapText('Choose a folder');
      expect(find.text('Tick at least one recipe first.'), findsOneWidget);
      expect(find.byType(WhichFolderPage), findsNothing);
      await app.tapText('Lasagne');
      expect(find.text('Tick at least one recipe first.'), findsNothing);
      await app.tapText('Choose a folder for 1 recipe');
      expect(find.byType(WhichFolderPage), findsOneWidget);
    });

    testWidgets('out of all folders', (tester) async {
      final app = await open(tester);
      await pick(app, ['Cheesecake', 'Chili con carne']);
      await app.tapText('Choose a folder for 2 recipes');
      // They are in two folders, so none is marked.
      expect(find.bySemanticsLabel(RegExp('Now here')), findsNothing);
      await app.tapText('No folder');
      expect(find.text('2 recipes are now without a folder'), findsOneWidget);
      expect(await app.storedFolders(), [
        'Baking: Banana bread',
        'Meal prep: Chicken with rice, Overnight oats',
        '-: Cheesecake, Chili con carne, Lasagne, Pancakes, Potato soup',
      ]);
    });

    testWidgets(
      'going back in the middle keeps the ticks and changes nothing',
      (tester) async {
        final app = await open(tester);
        await pick(app, ['Lasagne', 'Pancakes']);
        final writes = app.store.writes;
        await app.tapText('Choose a folder for 2 recipes');
        await app.tapText('New folder');
        await app.type('Soups');
        await app.tapText('Cancel');
        expect(find.byType(WhichFolderPage), findsOneWidget);
        await app.systemBack();
        expect(app.rows, containsAll(['x Lasagne', 'x Pancakes']));
        await app.systemBack();
        await app.systemBack();
        expect(app.rows, hasLength(5));
        expect(app.store.writes, writes);
        expect(await app.storedFolders(), _asPictured);
      },
    );

    testWidgets('a recipe that is gone meanwhile is not counted', (
      tester,
    ) async {
      final app = await open(tester);
      await pick(app, ['Lasagne', 'Pancakes']);
      await behindThePage(app, (it) => it.delete(it.find('Lasagne').single.id));
      expect(app.rows, isNot(anyElement(endsWith('Lasagne'))));
      await app.tapText('Choose a folder for 1 recipe');
      await app.tapText('Baking');
      expect(
        (await app.storedFolders()).first,
        'Baking: Banana bread, Cheesecake, Pancakes',
      );
    });
  });

  group('the name of a new folder', () {
    Future<CookingTester> openName(WidgetTester tester) async {
      final app = await open(tester);
      await pick(app, ['Lasagne', 'Pancakes']);
      await app.tapText('Choose a folder for 2 recipes');
      await app.tapText('New folder');
      return app;
    }

    testWidgets('can’t be missing or invisible', (tester) async {
      final app = await openName(tester);
      for (final name in ['', '   ', '\u200b\u2060']) {
        await app.type(name);
        await app.tapText('Save');
        expect(find.byType(FolderNamePage), findsOneWidget, reason: '"$name"');
        expect(saying('name'), findsOneWidget);
      }
      expect(await app.storedFolders(), _asPictured);
      await app.type('Dinner');
      expect(saying('name'), findsNothing);
    });

    testWidgets('of one that is there puts them into that one, and says so', (
      tester,
    ) async {
      final app = await openName(tester);
      await app.type('bakıng'.replaceAll('ı', 'i').toUpperCase());
      expect(
        find.text(
          'You already have the folder “Baking”. The 2 recipes go in there.',
        ),
        findsOneWidget,
      );
      await app.tapText('Save');
      expect(find.text('2 recipes are now in Baking'), findsOneWidget);
      expect(await app.storedFolders(), [
        'Baking: Banana bread, Cheesecake, Lasagne, Pancakes',
        _asPictured[1],
        '-: Potato soup',
      ]);
    });

    testWidgets('can have 100 letters, and is shown whole', (tester) async {
      final app = await openName(tester);
      await app.type('Freezer ' * 13);
      await app.enter();
      final name = ('Freezer ' * 13).substring(0, 100).trim();
      expect((await app.storedFolders())[1], '$name: Lasagne, Pancakes');
      expect(find.text(name), findsOneWidget);
      expectNothingCutOff(tester);
      await tester.pump(const Duration(seconds: 9));
      await app.tapText(name);
      expectNothingCutOff(tester);
      expect(app.rows, ['Lasagne', 'Pancakes']);
    });

    testWidgets('two quick taps make one', (tester) async {
      final app = await openName(tester);
      await app.type('Dinner');
      final writes = app.store.writes;
      await app.tapTwice(find.text('Save'), find.text('Dinner').first);
      expect(app.store.writes, writes + 1);
      expect((await app.storedFolders())[1], 'Dinner: Lasagne, Pancakes');
      // The second tap opened nothing of the page that came.
      expect(find.byType(FolderNamePage), findsNothing);
    });
  });

  group('one recipe', () {
    Future<void> toChoice(CookingTester app) async {
      await app.tapText('Meal prep');
      await app.tapText('Chili con carne');
      await app.tapLabel('More for this recipe');
      expect(app.textOf('Put in a folder'), 'Now in Meal prep');
      await app.tapText('Put in a folder');
    }

    testWidgets('moves from its own three dots', (tester) async {
      final app = await open(tester);
      await toChoice(app);
      expect(find.text('Chili con carne'), findsOneWidget);
      expect(app.rows, ['Baking', 'Meal prep', 'No folder', 'New folder']);
      // The mark is read with its row.
      expect(
        tester.getSemantics(find.text('Meal prep')).label,
        allOf(startsWith('Meal prep\n3 recipes'), endsWith('Now here')),
      );
      expect(find.bySemanticsLabel(RegExp('Now here')), findsOneWidget);
      await app.tapText('Baking');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('1 recipe is now in Baking'), findsOneWidget);
      await app.systemBack();
      expect(app.rows, ['Chicken with rice', 'Overnight oats']);
      expect(
        (await app.storedFolders()).first,
        'Baking: Banana bread, Cheesecake, Chili con carne',
      );
    });

    testWidgets('into a new one, or into none', (tester) async {
      final app = await open(tester);
      await toChoice(app);
      await app.tapText('New folder');
      expect(find.text('The recipe goes in there.'), findsOneWidget);
      await app.type('Spicy');
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      await app.tapLabel('More for this recipe');
      expect(app.textOf('Put in a folder'), 'Now in Spicy');
      await app.tapText('Put in a folder');
      await app.tapText('No folder');
      await app.tapLabel('More for this recipe');
      expect(app.textOf('Put in a folder'), isNull);
      await app.tapText('Put in a folder');
      expect(
        tester.getSemantics(find.text('No folder')).label,
        endsWith('Now here'),
      );
      expect(
        (await app.storedFolders()).last,
        '-: Chili con carne, Lasagne, Pancakes, Potato soup',
      );
    });

    testWidgets('is no edit: no version before is kept, and nothing changes', (
      tester,
    ) async {
      final app = await open(tester);
      await app.tapText('Lasagne');
      final before = shownTexts(tester);
      await app.tapLabel('More for this recipe');
      await app.tapText('Put in a folder');
      await app.tapText('Baking');
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(shownTexts(tester), before);
    });

    testWidgets(
      'deleted in a folder: back in the folder, which goes on without '
      'it',
      (tester) async {
        final app = await open(tester);
        await app.tapText('Baking');
        for (final name in ['Cheesecake', 'Banana bread']) {
          await app.tapText(name);
          await app.tapLabel('More for this recipe');
          await app.tapText('Delete');
          await app.tapText('Delete');
          expect(find.byType(FolderPage), findsOneWidget);
          expect(app.rows, isNot(contains(name)));
        }
        expect(find.text('No recipes in here yet'), findsOneWidget);
        await app.systemBack();
        expect(app.textOf('Baking'), '0 recipes');
      },
    );
  });

  group('a folder', () {
    Future<void> toMenu(CookingTester app, [String name = 'Baking']) async {
      await app.tapText(name);
      await app.tapLabel(_folderDots);
    }

    testWidgets('gets another name', (tester) async {
      final app = await open(tester);
      await toMenu(app);
      await app.tapText('Rename');
      await app.type('meal PREP');
      await app.tapText('Save');
      expect(saying('already have a folder'), findsOneWidget);
      // Its own name in capitals is no other one.
      await app.type('BAKING');
      await app.tapText('Save');
      expect(find.byType(FolderPage), findsOneWidget);
      expect(find.text('BAKING'), findsOneWidget);
      await app.tapLabel(_folderDots);
      await app.tapText('Rename');
      await app.type(' ');
      await app.tapText('Save');
      expect(find.byType(FolderNamePage), findsOneWidget);
      await app.type('Cakes');
      await app.tapText('Save');
      expect(app.rows, ['Banana bread', 'Cheesecake']);
      expect(
        (await app.storedFolders()).first,
        'Cakes: Banana bread, Cheesecake',
      );
    });

    testWidgets('gets more recipes, which are not those in it already', (
      tester,
    ) async {
      final app = await open(tester);
      await toMenu(app);
      await app.tapText('Put more recipes in');
      expect(app.rows, hasLength(6));
      expect(app.rows, isNot(contains('Cheesecake')));
      await app.tapText('Put recipes in');
      expect(find.text('Tick at least one recipe first.'), findsOneWidget);
      await app.tapText('Pancakes');
      await app.tapText('Overnight oats');
      await app.tapText('Put 2 recipes in');
      expect(find.byType(PickRecipesPage), findsNothing);
      expect(app.rows, [
        'Banana bread',
        'Cheesecake',
        'Overnight oats',
        'Pancakes',
      ]);
    });

    testWidgets('that has all of them says so', (tester) async {
      final app = await open(tester, {
        'All': {'Lasagne': 640},
      });
      expect(find.text('Without a folder'), findsNothing);
      await toMenu(app, 'All');
      await app.tapText('Put more recipes in');
      expect(
        find.text('All your recipes are in this folder already'),
        findsOneWidget,
      );
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('is deleted without its recipes, and comes back with them', (
      tester,
    ) async {
      final app = await open(tester);
      await toMenu(app, 'Meal prep');
      expect(find.text('The recipes in it stay.'), findsOneWidget);
      await app.tapText('Delete the folder');
      expect(find.text('Delete this folder?'), findsOneWidget);
      expect(
        find.text(
          'Its 3 recipes stay. You’ll find them under Recipes, without a '
          'folder.',
        ),
        findsOneWidget,
      );
      expect(saying('bring the folder back for 4 weeks'), findsOneWidget);
      await app.tap(find.text('Delete the folder').last);
      expect(find.byType(FolderPage), findsNothing);
      expect(
        find.text('Folder deleted. It’s in the bin, under More.'),
        findsOneWidget,
      );
      expect(await app.storedFolders(), [
        _asPictured[0],
        '-: Chicken with rice, Chili con carne, Lasagne, Overnight oats, '
            'Pancakes, Potato soup',
      ]);
      await app.type('chili');
      expect(app.textOf('Chili con carne'), '628 kcal per portion');
      await app.type('');
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();

      await app.tapText('More');
      await app.tapText('Bin');
      expect(saying('Folder “Meal prep”'), findsOneWidget);
      expect(saying('Chili'), findsNothing);
      await app.tap(saying('Folder “Meal prep”'));
      expect(
        find.text('Meal prep: back in your recipes, with 3 recipes'),
        findsOneWidget,
      );
      expect(await app.storedFolders(), _asPictured);
      await app.systemBack();
      await app.tapText('Recipes');
      await app.tapText('Meal prep');
      expect(app.rows, hasLength(3));
    });

    testWidgets('comes back also if another one has its name now', (
      tester,
    ) async {
      final app = await open(tester);
      await toMenu(app);
      await app.tapText('Delete the folder');
      await app.tap(find.text('Delete the folder').last);
      await pick(app, ['Lasagne']);
      await app.tapText('Choose a folder for 1 recipe');
      await app.tapText('New folder');
      await app.type('Baking');
      expect(saying('already have'), findsNothing);
      await app.tapText('Save');
      await app.tapText('More');
      await app.tapText('Bin');
      await app.tap(saying('Folder “Baking”'));
      await app.systemBack();
      await app.tapText('Recipes');
      expect(app.rows.where((it) => it == 'Baking'), hasLength(2));
      expect(
        await app.storedFolders(),
        containsAll(['Baking: Lasagne', _asPictured[0]]),
      );
    });

    testWidgets('that is renamed or deleted behind its open page', (
      tester,
    ) async {
      final app = await open(tester);
      await app.tapText('Baking');
      final id = tester.widget<FolderPage>(find.byType(FolderPage)).id;
      await behindThePage(app, (it) => it.renameFolder(id, 'Cakes'));
      expect(find.text('Cakes'), findsOneWidget);
      await behindThePage(app, (it) => it.deleteFolder(id));
      expect(saying('This folder isn’t there any more.'), findsOneWidget);
      expect(find.bySemanticsLabel(_folderDots), findsNothing);
      expect(find.bySemanticsLabel('New recipe'), findsNothing);
      expect(app.rows, isEmpty);
      await app.systemBack();
      expect(app.rows, contains('Cheesecake'));
    });

    testWidgets('that is gone while recipes are picked for it: another one is '
        'asked for', (tester) async {
      final app = await open(tester);
      await toMenu(app);
      final id = tester
          .widget<FolderPage>(find.byType(FolderPage, skipOffstage: false))
          .id;
      await app.tapText('Put more recipes in');
      await app.tapText('Pancakes');
      await behindThePage(app, (it) => it.deleteFolder(id));
      await app.tap(find.textContaining('recipe in'));
      expect(find.byType(WhichFolderPage), findsOneWidget);
      expect(app.rows, ['Meal prep', 'No folder', 'New folder']);
      await app.tapText('Meal prep');
      expect((await app.storedFolders()).first, contains('Pancakes'));
    });
  });

  group('a meal begun in a folder', () {
    Future<void> begin(CookingTester app) async {
      await app.tapText('Baking');
      await app.tapLabel('New recipe');
      await app.pick('Onion', 100);
    }

    Future<void> saveAs(CookingTester app, String name) async {
      await app.type(name);
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
    }

    testWidgets('is saved there, and the page Save shows that', (tester) async {
      final app = await open(tester);
      await begin(app);
      await app.tapText('Save');
      expect(find.text('It goes in your folder “Baking”.'), findsOneWidget);
      await saveAs(app, 'Onion tart');
      expect(
        (await app.storedFolders()).first,
        'Baking: Banana bread, Cheesecake, Onion tart',
      );
      // The way back leads into it, and from there to all recipes.
      await app.systemBack();
      expect(find.byType(FolderPage), findsOneWidget);
      expect(app.rows, contains('Onion tart'));
      await app.systemBack();
      expect(app.rows.first, 'Baking');
    });

    testWidgets('also after the app was closed, with the name the folder has '
        'then', (tester) async {
      final app = await open(tester);
      await begin(app);
      await app.restart();
      await app.tapText('Recipes');
      await app.tapText('Baking');
      await app.tapLabel(_folderDots);
      await app.tapText('Rename');
      await app.type('Cakes');
      await app.tapText('Save');
      await app.systemBack();
      await app.tapText('Cook');
      await app.tapText('Go on with your meal');
      await app.tapText('Save');
      expect(find.text('It goes in your folder “Cakes”.'), findsOneWidget);
      await saveAs(app, 'Onion tart');
      expect((await app.storedFolders()).first, contains('Onion tart'));
    });

    testWidgets('is in none if the folder is gone', (tester) async {
      final app = await open(tester);
      await begin(app);
      await behindThePage(
        app,
        (it) => it.deleteFolder(it.folderNamed('Baking')!.id),
      );
      await app.tapText('Save');
      expect(saying('It goes in your folder'), findsNothing);
      await saveAs(app, 'Onion tart');
      expect((await app.storedFolders()).last, contains('Onion tart'));
    });

    testWidgets('and one begun elsewhere is in none', (tester) async {
      final app = await open(tester);
      await app.tapLabel('New recipe');
      await app.pick('Onion', 100);
      await app.tapText('Save');
      expect(saying('It goes in your folder'), findsNothing);
      await saveAs(app, 'Onion tart');
      expect((await app.storedFolders()).last, contains('Onion tart'));
    });
  });

  testWidgets('a copy of a recipe is in its folder', (tester) async {
    final app = await open(tester);
    await app.tapText('Baking');
    await app.tapText('Cheesecake');
    await app.tapLabel('More for this recipe');
    await app.tapText('Make a copy');
    expect(
      (await app.storedFolders()).first,
      startsWith('Baking: Banana bread, Cheesecake, Cheesecake'),
    );
  });

  testWidgets('"What did you eat?" still offers the recipes of all folders', (
    tester,
  ) async {
    final app = await open(tester);
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('One of my recipes');
    expect(app.rows, [for (final it in pictured.values) ...it.keys]..sort());
    await app.type('cheese');
    expect(app.rows, ['Cheesecake']);
  });

  group('if the store fails', () {
    testWidgets('moving, making, renaming and deleting say so and change '
        'nothing, and work on another try', (tester) async {
      final app = await open(tester);
      const why = 'couldn’t save';

      await pick(app, ['Lasagne']);
      await app.tapText('Choose a folder for 1 recipe');
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Baking');
      expect(saying(why), findsOneWidget);
      expect(find.byType(WhichFolderPage), findsOneWidget);
      app.store.problem = null;
      await app.tapText('New folder');
      await app.type('Dinner');
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Save');
      expect(saying(why), findsOneWidget);
      expect(find.byType(FolderNamePage), findsOneWidget);
      expect(await app.storedFolders(), _asPictured);
      app.store.problem = null;
      await app.tapText('Save');
      expect(find.byType(FolderNamePage), findsNothing);
      await tester.pump(const Duration(seconds: 9));

      await app.tapText('Dinner');
      await app.tapLabel(_folderDots);
      await app.tapText('Rename');
      await app.type('Supper');
      app.store.problem = StoreProblem.other;
      await app.tapText('Save');
      expect(saying(why), findsOneWidget);
      await app.systemBack();
      await app.tapText('Delete the folder');
      await app.tap(find.text('Delete the folder').last);
      expect(find.text('Delete this folder?'), findsOneWidget);
      expect((await app.storedFolders())[1], 'Dinner: Lasagne');
    });

    testWidgets('nobody leaves while it is stored', (tester) async {
      final app = await open(tester);
      await pick(app, ['Lasagne']);
      await app.tapText('Choose a folder for 1 recipe');
      final slowly = app.store.slowly = Completer<void>();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Baking'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.tap(find.text('Meal prep'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(WhichFolderPage), findsOneWidget);
      slowly.complete();
      await app.finish();
      expect(find.byType(WhichFolderPage), findsNothing);
      expect((await app.storedFolders()).first, endsWith('Lasagne'));
    });

    testWidgets('a folder that is gone from the store is not used', (
      tester,
    ) async {
      final app = await open(tester);
      await pick(app, ['Lasagne']);
      await app.tapText('Choose a folder for 1 recipe');
      await tester.runAsync(() async {
        final folders = FolderStore(app.store.real);
        await folders.delete((await folders.readAll()).first.id);
      });
      await app.tapText('Baking');
      expect(find.byType(WhichFolderPage), findsOneWidget);
      expect(saying('couldn’t save'), findsOneWidget);
      expect((await app.storedFolders()).last, contains('Lasagne'));
    });

    testWidgets('unreadable folders are said on the page, with another try', (
      tester,
    ) async {
      final app = CookingTester(tester);
      await app.start();
      await app.fillFolders();
      await app.restart(prepare: (it) => it.unreadable = 'folder');
      await app.tapText('Recipes');
      expect(find.text('Try again'), findsOneWidget);
      app.store.unreadable = null;
      await app.tapText('Try again');
      expect(find.text('Try again'), findsNothing);
      expect(app.rows, hasLength(5));
    });
  });

  testWidgets('two quick taps tick, move and open once', (tester) async {
    final app = await open(tester);
    await app.tapLabel(_dots);
    // The second tap lands on what stands there on the page that came.
    final row = tester.getCenter(find.text('Put recipes in folders'));
    await tester.tapAt(row);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tapAt(const Offset(195, 400));
    await app.finish();
    expect(find.byType(PickRecipesPage), findsOneWidget);
    expect(app.rows.where((it) => it.startsWith('x ')), isEmpty);

    await app.tapText('Banana bread');
    final writes = app.store.writes;
    await app.tapText('Choose a folder for 1 recipe');
    await app.tapTwice(find.text('Meal prep'), find.text('Meal prep').first);
    expect(app.store.writes, writes + 1);
    expect(find.byType(WhichFolderPage), findsNothing);
  });

  testWidgets('a ticked recipe is read as ticked, and the rows stay put', (
    tester,
  ) async {
    final app = await open(tester);
    await pick(app, []);
    final row = find.text('Cheesecake');
    expect(
      tester.getSemantics(row).label.replaceAll('\u00a0', ' '),
      'Cheesecake\nIn Baking, 380 kcal per portion',
    );
    expect(
      tester.getSemantics(row),
      isSemantics(hasCheckedState: true, isChecked: false, hasTapAction: true),
    );
    final before = tester.getRect(row);
    await app.tapText('Cheesecake');
    expect(
      tester.getSemantics(row),
      isSemantics(hasCheckedState: true, isChecked: true),
    );
    expect(tester.getRect(row), before);
  });

  testWidgets('1,000 recipes in 50 folders: searched, picked and moved without '
      'a wait', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      await app.store.real.close();
      databaseFactory = databaseFactoryFfi;
      await fillWithRecipes(storeFile(app.folder).path);
      final store = await openStore(app.folder);
      await putInFolders(store);
      await store.close();
    });
    await app.start();
    await app.tapText('Recipes');
    expect(app.textOf('Folder 00'), '20 recipes');

    final times = <String, int>{};
    Future<void> timed(String what, Future<void> Function() action) async {
      final watch = Stopwatch()..start();
      await action();
      times[what] = watch.elapsedMilliseconds;
    }

    await timed('search', () => app.type('recipe 0999'));
    expect(app.textOf('Recipe 0999'), startsWith('In Folder 49, '));
    await timed('clear', () => app.type(''));
    await timed('dots', () => app.tapLabel(_dots));
    await timed('list', () => app.tapText('Put recipes in folders'));
    await app.type('recipe 0999');
    await timed('tick', () => app.tapText('Recipe 0999'));
    await timed('folders', () => app.tapText('Choose a folder for 1 recipe'));
    await timed('move', () => app.tapText('Folder 00'));
    await timed('open', () => app.tapText('Folder 00'));
    expect(find.byType(FolderPage), findsOneWidget);
    // On this computer, unoptimised and beside other tests, so no exact limit.
    expect(times.values, everyElement(lessThan(3000)), reason: '$times');
    debugPrint('$times');
  });

  testWidgets('the search finds folders by their name too, above the recipes', (
    tester,
  ) async {
    final app = await open(tester, {
      ...pictured,
      'Bread and rolls': {'Bagels': 250},
    });
    await app.type('bread');
    expect(app.rows, ['Bread and rolls', 'Banana bread']);
    expect(app.textOf('Bread and rolls'), '1 recipe');
    expect(find.bySemanticsLabel('1 folder'), findsOneWidget);
    await app.type('meal PREP');
    expect(app.rows, ['Meal prep']);
    expect(saying('Nothing found'), findsNothing);
    await app.tapText('Meal prep');
    expect(app.rows, hasLength(3));
    await app.systemBack();
    await app.type('zzz');
    expect(saying('Nothing found'), findsOneWidget);
  });

  testWidgets('searching what is in the folder already says so', (
    tester,
  ) async {
    final app = await open(tester);
    await app.tapText('Baking');
    await app.tapLabel(_folderDots);
    await app.tapText('Put more recipes in');
    await app.type('cheesecake');
    expect(find.text('Already in this folder: Cheesecake'), findsOneWidget);
    expect(saying('Nothing found'), findsNothing);
    // Beside what can be picked, too.
    await app.type('ch');
    expect(app.rows, ['Chicken with rice', 'Chili con carne']);
    expect(find.text('Already in this folder: Cheesecake'), findsOneWidget);
    await app.type('zzz');
    expect(saying('Already in'), findsNothing);
    expect(saying('Nothing found'), findsOneWidget);
    await app.type('');
    expect(saying('Already in'), findsNothing);
  });

  testWidgets('a recipe back from the bin says in which folder it is', (
    tester,
  ) async {
    final app = await open(tester);
    await behindThePage(app, (it) async {
      await it.delete(it.find('Cheesecake').single.id);
      await it.delete(it.find('Lasagne').single.id);
    });
    await app.tapText('More');
    await app.tapText('Bin');
    await app.tapText('Cheesecake');
    expect(
      find.text('Cheesecake: back in your folder “Baking”'),
      findsOneWidget,
    );
    await app.tapText('Lasagne');
    expect(find.text('Lasagne: back in your recipes'), findsOneWidget);
  });

  testWidgets('emptying the bin says that the recipes of a folder stay', (
    tester,
  ) async {
    final app = await open(tester);
    await behindThePage(
      app,
      (it) => it.deleteFolder(it.folderNamed('Baking')!.id),
    );
    await app.tapText('More');
    await app.tapText('Bin');
    await app.tapText('Empty the bin now');
    expect(saying('also the recipes of a folder you deleted'), findsOneWidget);
  });

  for (final isLong in [false, true]) {
    for (final (text, keyboard) in [(1.0, 260.0), (2.0, 0.0), (2.0, 260.0)]) {
      testWidgets(
        'with ticks out of sight the button stays in sight: 320 x 640, '
        'text $text, keyboard $keyboard, long names $isLong',
        (tester) async {
          final tail = isLong
              ? ' with roasted vegetables and a lot of cheese'
              : '';
          final names = [
            for (final it in ['Lasagne', 'Pancakes', 'Risotto']) '$it$tail',
          ];
          final app = CookingTester(tester);
          await app.start(size: smallScreen, text: text);
          await app.fillFolders({
            null: {for (final it in names) it: 100, 'Zucchini soup': 5},
          });
          await app.restart(size: smallScreen, text: text);
          await app.tapText('Recipes');
          await pick(app, []);
          final list = find.byType(Scrollable).first;
          for (final name in names) {
            await tester.scrollUntilVisible(
              find.text(name),
              60,
              scrollable: list,
            );
            await app.tapText(name);
          }
          await tester.drag(list, const Offset(0, 9000));
          await tester.pumpAndSettle();
          await app.type('soup');
          tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
          await tester.pumpAndSettle();
          expect(find.text('Also picked: 3'), findsOneWidget);
          expect(
            tester.getRect(find.byType(AppButton)).top + 48,
            lessThan(smallScreen.height - keyboard),
          );
        },
      );
    }
  }

  group('leaving with ticks', () {
    testWidgets('asks from three on', (tester) async {
      final app = await open(tester);
      await pick(app, ['Lasagne', 'Pancakes', 'Potato soup']);
      for (final leave in [app.systemBack, () => app.tapLabel('Back')]) {
        await leave();
        expect(
          find.text(
            'You picked 3 recipes. If you leave now, the ticks are gone.',
          ),
          findsOneWidget,
        );
        await app.tapText('Go on picking');
        expect(app.rows.where((it) => it.startsWith('x ')), hasLength(3));
      }
      await app.systemBack();
      await app.tapText('Don’t move them');
      expect(find.byType(PickRecipesPage), findsNothing);
      expect(app.rows, ['Put recipes in folders', 'Send recipes']);
      expect(await app.storedFolders(), _asPictured);
    });

    testWidgets('does not for two, and not after moving three', (tester) async {
      final app = await open(tester);
      await pick(app, ['Lasagne', 'Pancakes']);
      await app.systemBack();
      expect(app.rows, ['Put recipes in folders', 'Send recipes']);
      await app.tapText('Put recipes in folders');
      for (final name in ['Lasagne', 'Pancakes', 'Potato soup']) {
        await app.tapText(name);
      }
      await app.tapText('Choose a folder for 3 recipes');
      await app.tapText('Baking');
      expect(app.rows, ['Baking', 'Meal prep']);
      expect(saying('ticks are gone'), findsNothing);
    });
  });

  testWidgets('nothing about receiving is to be seen', (tester) async {
    final app = await open(tester);
    void check() {
      for (final text in shownTexts(tester)) {
        expect(text.toLowerCase(), isNot(matches('receiv|someone sent|share')));
      }
    }

    await app.tapLabel(_dots);
    check();
    expect(app.rows, ['Put recipes in folders', 'Send recipes']);
    await app.systemBack();
    await app.tapText('Baking');
    check();
    await app.tapLabel(_folderDots);
    check();
    expect(app.rows, ['Rename', 'Put more recipes in', 'Send this folder']);
    await app.systemBack();
    await app.tapText('Cheesecake');
    await app.tapLabel('More for this recipe');
    check();
  });
}
