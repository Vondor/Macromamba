// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/folder_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/send_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'folder_harness.dart';
import 'send_harness.dart';

const _dots = 'More for your recipes';
const _pick = 'Pick a messenger';

void main() {
  setUpAll(loadFont);

  Future<(CookingTester, PhoneFiles)> open(
    WidgetTester tester, {
    Future<void> Function(CookingTester app)? fill,
  }) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await (fill ?? (app) => app.fillPictured())(app);
    await app.restart();
    await app.tapText('Recipes');
    return (app, files);
  }

  /// The menu of a folder, then the page before sending.
  Future<void> toFolder(CookingTester app, [String name = 'Meal prep']) async {
    await app.tapText(name);
    await app.tapLabel('More for this folder');
    await app.tapAndWait('Send this folder', _pick);
  }

  Future<void> toRecipe(CookingTester app, String name) async {
    await app.tapText(name);
    await app.tapLabel('More for this recipe');
    await app.tapAndWait('Send to someone', _pick);
  }

  /// Until the window was asked for [times] times.
  Future<void> waitForWindow(
    CookingTester app,
    PhoneFiles files, [
    int times = 1,
  ]) async {
    for (var i = 0; i < 1000 && files.sent.length < times; i++) {
      await app.tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await app.tester.pump();
    }
    expect(files.sent, hasLength(times));
    await app.finish();
  }

  Future<void> send(
    CookingTester app,
    PhoneFiles files, [
    int times = 1,
  ]) async {
    await app.tapText(_pick);
    await waitForWindow(app, files, times);
  }

  List<String> texts(WidgetTester tester) => [
    for (final it in tester.widgetList<RichText>(find.byType(RichText)))
      it.text.toPlainText().replaceAll('\u00a0', ' '),
  ];

  testWidgets('a whole folder, as in the approved picture', (tester) async {
    final (app, files) = await open(tester);
    await app.tapText('Meal prep');
    await app.tapLabel('More for this folder');
    expect(app.rows, ['Rename', 'Put more recipes in', 'Send this folder']);
    expect(app.textOf('Send this folder'), '3 recipes in one file');
    await app.tapAndWait('Send this folder', _pick);
    expect(texts(tester), [
      'Send this folder',
      'Meal prep',
      '3 recipes in one file',
      'Chicken with rice, Chili con carne, Overnight oats',
      'With all ingredients, amounts and portions',
      'Your own foods in them go along',
      'Protein powder',
      '380 kcal per 100 g, with your weight of 1 tablespoon',
      'Vanilla skyr',
      '72 kcal per 100 g, copied and changed by you',
      'Not in the file',
      'Your other recipes, your diary, your body weight and your target.',
      'Anyone who gets the file can read it.',
      _pick,
      'Cancel',
    ]);
    expect(files.calls, isNot(contains('sendFile')), reason: 'not yet');

    await send(app, files);
    expect(files.sent.single.name, 'Macromamba-Meal-prep.json');
    // What the page has said is what is in the file, no more and no less.
    final file = decodeDataFile(files.sent.single.bytes);
    expect(
      {for (final it in file.recipes) it.name},
      {'Chicken with rice', 'Chili con carne', 'Overnight oats'},
    );
    expect(
      {for (final it in file.foods) it.name},
      {'Protein powder', 'Vanilla skyr'},
    );
    expect(file.folders.single.name, 'Meal prep');
    expect(file.weights.single.unit.name, 'tablespoon');
    expect(file.products, isEmpty);
  });

  testWidgets('one recipe, from its three dots', (tester) async {
    final (app, files) = await open(tester);
    await app.tapText('Meal prep');
    await app.tapText('Chili con carne');
    await app.tapLabel('More for this recipe');
    expect(app.rows, [
      'Rename',
      'Put in a folder',
      'Send to someone',
      'Make a copy',
    ]);
    await app.tapAndWait('Send to someone', _pick);
    expect(texts(tester), [
      'Send this recipe',
      'Chili con carne',
      'With all ingredients, amounts and portions',
      'Not in the file',
      'Your other recipes, your diary, your body weight and your target.',
      'Anyone who gets the file can read it.',
      _pick,
      'Cancel',
    ]);
    await send(app, files);
    final (:name, :bytes) = files.sent.single;
    expect(name, 'Macromamba-Chili-con-carne.json');
    expect(utf8.decode(bytes), isNot(contains('Meal prep')));
    // Nothing says that it was sent: nobody knows.
    expect(find.byType(SendPage), findsOneWidget);
    expect(find.textContaining('sent'), findsNothing);
    await app.tapText('Cancel');
    await app.systemBack();
    expect(find.byType(RecipePage), findsOneWidget);
  });

  testWidgets('scanned packages, and a corrected one with the original', (
    tester,
  ) async {
    final (app, files) = await open(tester, fill: (app) => app.fillScanned());
    await toRecipe(app, 'Trifle');
    expect(
      texts(tester),
      containsAllInOrder([
        'Your own foods in it go along',
        'Oat drink, mine',
        '48 kcal per 100 ml, from Open Food Facts, corrected by you, with '
            'the number on its package',
        'Scanned packages in it go along',
        'Oat bar',
        '400 kcal per 100 g, from Open Food Facts',
        'Oat drink',
        '45 kcal per 100 ml, from Open Food Facts, before your correction',
        'The file also has the number on each package and the month you looked '
            'it up.',
      ]),
    );
    await send(app, files);
    final file = decodeDataFile(files.sent.single.bytes);
    expect(file.products, hasLength(2));
    expect(file.foods.single.copiedFromSource, 'product');
  });

  testWidgets('own foods that are deleted go along and are named, with the '
      'package that one corrected', (tester) async {
    final (app, files) = await open(
      tester,
      fill: (app) => tester.runAsync(() async {
        final foods = OwnFoodStore(app.store.real);
        final drink = await ProductStore(app.store.real)
            .keep('2900000000025', 'Oat drink', ofCalories(45));
        final mine = await foods.add(
          'Oat drink, mine',
          ofCalories(48),
          copyOf: drink,
          barcode: drink.barcode,
        );
        final plain = await foods.add('Bread', ofCalories(250));
        await app.fillWith('Pie', mine);
        await app.fillWith('Toast', plain);
        await foods.delete(mine);
        await foods.delete(plain);
      }),
    );
    await toRecipe(app, 'Pie');
    expect(
      texts(tester),
      containsAllInOrder([
        'Your own foods in it go along',
        'Oat drink, mine',
        '48 kcal per 100 g or 100 ml, from Open Food Facts, corrected by you',
        'Scanned packages in it go along',
        'Oat drink',
        '45 kcal per 100 g or 100 ml, from Open Food Facts, before your '
            'correction',
      ]),
    );
    await send(app, files);
    final file = decodeDataFile(files.sent.single.bytes);
    expect(file.products.single.name, 'Oat drink');

    await app.restart();
    await app.tapText('Recipes');
    await toRecipe(app, 'Toast');
    expect(app.rows, ['Bread']);
    // A recipe has the values of a food that is gone, but not for what they are.
    expect(app.textOf('Bread'), '250 kcal per 100 g or 100 ml');
  });

  testWidgets('a copy of a basic food is only called changed if it is', (
    tester,
  ) async {
    final (app, _) = await open(
      tester,
      fill: (app) => tester.runAsync(() async {
        final beef = (await exampleFoods('en')).foods['X000000']!;
        final copy = await OwnFoodStore(app.store.real)
            .add('My beef', beef.per100Grams, copyOf: beef);
        await app.fillWith('Pie', copy);
      }),
    );
    await toRecipe(app, 'Pie');
    expect(app.textOf('My beef'), endsWith(', copied from our food list'));
  });

  testWidgets('a finished weight and days go along, and the page says so', (
    tester,
  ) async {
    final (app, files) = await open(
      tester,
      fill: (app) => tester.runAsync(() async {
        final food = await OwnFoodStore(app.store.real)
            .add('Bread', ofCalories(250));
        await app.fillWith('Pie', food, finished: 900);
      }),
    );
    await toRecipe(app, 'Pie');
    expect(
      find.text(
        'With all ingredients, amounts, portions, meals a day and the finished '
        'weight',
      ),
      findsOneWidget,
    );
    await send(app, files);
    final recipe = decodeDataFile(files.sent.single.bytes).recipes.single;
    expect((recipe.finishedGrams, recipe.mealsPerDay), (900, 2));
  });

  group('several', () {
    testWidgets('are ticked, also while searching', (tester) async {
      final (app, files) = await open(tester);
      await app.tapLabel(_dots);
      expect(app.rows, ['Put recipes in folders', 'Send recipes']);
      await app.tapText('Send recipes');
      expect(find.text('Go on'), findsOneWidget);
      await app.tapText('Go on');
      expect(find.text('Tick at least one recipe first.'), findsOneWidget);
      await app.tapText('Lasagne');
      await app.type('ch');
      await app.tapText('Chicken with rice');
      await app.tapText('Chili con carne');
      expect(app.rows, [
        'Cheesecake',
        'x Chicken with rice',
        'x Chili con carne',
      ]);
      expect(find.text('Also picked: Lasagne'), findsOneWidget);
      await app.tapAndWait('Go on with 3 recipes', _pick);
      expect(
        texts(tester),
        containsAllInOrder([
          'Send recipes',
          '3 recipes in one file',
          'Chicken with rice, Chili con carne, Lasagne',
        ]),
      );
      await send(app, files);
      expect(files.sent.single.name, 'Macromamba-Recipes-3.json');
      final file = decodeDataFile(files.sent.single.bytes);
      expect(file.recipes, hasLength(3));
      expect(file.folders, isEmpty);

      // The ticks have done what they were for: nobody is asked about them.
      await app.tapText('Cancel');
      expect(find.text('Go on with 3 recipes'), findsOneWidget);
      await app.systemBack();
      expect(find.text('Put recipes in folders'), findsOneWidget);
    });

    testWidgets('are not lost without a question before that', (tester) async {
      final (app, files) = await open(tester);
      await app.tapLabel(_dots);
      await app.tapText('Send recipes');
      for (final it in ['Banana bread', 'Cheesecake', 'Chicken with rice']) {
        await app.tapText(it);
      }
      await app.tapAndWait('Go on with 3 recipes', _pick);
      await app.tapText('Cancel');
      await app.systemBack();
      expect(find.text('Nothing is sent yet'), findsOneWidget);
      await app.tapText('Go on picking');
      expect(find.text('Go on with 3 recipes'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Don’t send them');
      expect(find.text('Put recipes in folders'), findsOneWidget);
      expect(files.sent, isEmpty);
    });
  });

  testWidgets('an empty folder has nothing to send', (tester) async {
    final (app, _) = await open(
      tester,
      fill: (app) => app.fillFolders({
        'Empty': {},
        null: {'Lasagne': 640},
      }),
    );
    await app.tapText('Empty');
    await app.tapLabel('More for this folder');
    expect(app.rows, ['Rename', 'Put more recipes in']);
  });

  testWidgets('60 recipes: what is not in the file stays near the top', (
    tester,
  ) async {
    final names = [for (var i = 0; i < 60; i++) 'Dish ${'$i'.padLeft(2, '0')}'];
    final (app, files) = await open(
      tester,
      fill: (app) => app.fillMany(names, 'Sixty'),
    );
    await toFolder(app, 'Sixty');
    expect(find.text('60 recipes in one file'), findsOneWidget);
    expect(
      find.text('${names.take(10).join(', ')} and 50 more'),
      findsOneWidget,
    );
    expect(app.rows, hasLength(10));
    await app.tapText('Show all recipes');
    expect(find.text(names.join(', ')), findsOneWidget);
    await app.tapText('Show all 60 foods');
    expect(app.rows, hasLength(60));
    expect(find.textContaining('Show all'), findsNothing);
    await send(app, files);
    expect(decodeDataFile(files.sent.single.bytes).recipes, hasLength(60));
  });

  testWidgets('a recipe with changes that are not saved goes without them, and '
      'the page says so', (tester) async {
    final (app, files) = await open(tester);
    await tester.runAsync(() async {
      final recipes = RecipeStore(app.store.real);
      final id = (await recipes.readAll())
          .singleWhere((it) => it.name == 'Lasagne')
          .id;
      final draft = (await recipes.change(id)).draft;
      await OpenMealStore(app.store.real).setFinishedGrams(draft.id, 1234.5);
    });
    await app.restart();
    await app.tapText('Recipes');
    await toRecipe(app, 'Lasagne');
    const note =
        'You began to change a recipe. The file has it without the changes '
        'until you save them.';
    expect(find.text(note), findsOneWidget);
    await send(app, files);
    expect(utf8.decode(files.sent.single.bytes), isNot(contains('1234.5')));

    // Of another one it is nobody's business here.
    await app.restart();
    await app.tapText('Recipes');
    await toRecipe(app, 'Pancakes');
    expect(find.text(note), findsNothing);
  });

  group('while the page is open', () {
    Future<void> behind(
      CookingTester app,
      Future<void> Function(RecipeStore recipes, String chili) act,
    ) => app.tester.runAsync(() async {
      final recipes = RecipeStore(app.store.real);
      final chili = (await recipes.readAll()).singleWhere(
        (it) => it.name == 'Chili con carne',
      );
      await act(recipes, chili.id);
    });

    testWidgets('a recipe changes: it is shown before it is sent', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      await toFolder(app);
      await behind(app, (recipes, id) => recipes.rename(id, 'Chili sin carne'));
      await app.tapText(_pick);
      await app.waitFor(find.textContaining('Something in it has changed'));
      expect(files.sent, isEmpty);
      expect(
        find.text('Chicken with rice, Chili sin carne, Overnight oats'),
        findsOneWidget,
      );
      await send(app, files);
      expect(find.textContaining('has changed'), findsNothing);
      expect(utf8.decode(files.sent.single.bytes), contains('Chili sin carne'));
    });

    testWidgets('one of several is deleted: it does not go along', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      await toFolder(app);
      await behind(app, (recipes, id) => recipes.delete(id));
      await app.tapAndWait(_pick, 'Chicken with rice, Overnight oats');
      expect(files.sent, isEmpty);
      await send(app, files);
      expect(
        utf8.decode(files.sent.single.bytes),
        isNot(contains('Chili con carne')),
      );
    });

    testWidgets('the only one is deleted: nothing is sent', (tester) async {
      final (app, files) = await open(tester);
      await app.tapText('Meal prep');
      await toRecipe(app, 'Chili con carne');
      await behind(app, (recipes, id) => recipes.delete(id));
      await app.tapAndWait(_pick, 'There’s nothing left to send');
      expect(find.text(_pick), findsNothing);
      expect(files.sent, isEmpty);
      await app.tapText('OK');
      expect(find.byType(SendPage), findsNothing);
    });
  });

  group('the window with the apps', () {
    testWidgets('is opened once by two quick taps, and the page stays until it '
        'is closed', (tester) async {
      final (app, files) = await open(tester);
      await toFolder(app);
      files.open = Completer();
      await app.tapTwice(find.text(_pick), find.text(_pick));
      await waitForWindow(app, files);
      await app.systemBack();
      await app.tapText('Cancel');
      expect(find.byType(SendPage), findsOneWidget);
      await app.tapText(_pick);
      expect(files.sent, hasLength(1));

      files.open!.complete();
      await app.finish();
      // Meant for the window that was there a moment ago.
      await tester.tap(find.text('Cancel'));
      await app.finish();
      expect(find.byType(SendPage), findsOneWidget);
      await app.tapText('Cancel');
      expect(find.byType(FolderMenuPage), findsOneWidget);
    });

    testWidgets('closed without an app: all is as before, and it opens again '
        'with the same', (tester) async {
      final (app, files) = await open(tester);
      final stored = await app.storedFolders();
      final writes = app.store.writes;
      await toFolder(app);
      final shown = texts(tester);
      await send(app, files);
      expect(texts(tester), shown);
      await send(app, files, 2);
      expect(files.sent.first.bytes, files.sent.last.bytes);
      expect(files.sent.first.name, files.sent.last.name);
      expect(await app.storedFolders(), stored);
      // Transactions, but only to read: twice before sending, and for the page.
      expect(app.store.writes - writes, 3);
    });

    for (final (code, text) in [
      ('noWindow', 'We found no app on your phone that can send the file.'),
      ('full', 'Your phone is full, so we couldn’t make the file.'),
      ('failed', 'We couldn’t hand over the file.'),
    ]) {
      testWidgets('does not open, $code', (tester) async {
        final (app, files) = await open(tester);
        await toFolder(app);
        files.errors['sendFile'] = PlatformException(code: code);
        await app.tapText(_pick);
        await app.waitFor(find.textContaining(text));
        expect(find.textContaining('Nothing was sent.'), findsOneWidget);
        files.errors.clear();
        await send(app, files);
        expect(find.textContaining('Nothing was sent.'), findsNothing);
      });
    }

    testWidgets('Android ends the app behind it: it starts as always', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      final stored = await app.storedFolders();
      await toFolder(app);
      files.open = Completer();
      await app.tapText(_pick);
      await waitForWindow(app, files);
      await app.restart();
      files.open!.complete();
      await app.finish();
      expect(find.byType(SendPage), findsNothing);
      await app.tapText('Recipes');
      expect(await app.storedFolders(), stored);
      expect(files.sent, hasLength(1));
    });
  });

  testWidgets('recipes that can’t be read are not sent, and it can be tried '
      'again', (tester) async {
    final (app, files) = await open(tester);
    await app.tapText('Meal prep');
    await app.tapLabel('More for this folder');
    app.store.problem = StoreProblem.other;
    await app.tapAndWait('Send this folder', 'Try again');
    expect(find.text(_pick), findsNothing);
    app.store.problem = null;
    await app.tapAndWait('Try again', _pick);
    app.store.problem = StoreProblem.other;
    await app.tapText(_pick);
    await app.waitFor(find.textContaining('We can’t read that right now'));
    expect(files.sent, isEmpty);
  });

  testWidgets('the texts that tools/send-test.sh waits for', (tester) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    final foods = (await tester.runAsync(() async => openFoodCatalogue('en')))!;
    await app.start(openFoods: (_) => foods);
    await app.tapLabel('Onion');
    await app.tapLabel('Grams');
    await app.type('160');
    await app.tapLabel('Put it in the pot');
    expect(
      find.bySemanticsLabel('One portion (the whole pot) has 54 kcal'),
      findsOneWidget,
    );
    await app.tapLabel('Save');
    expect(find.bySemanticsLabel('Save recipe'), findsOneWidget);
    // The keyboard is open: the script only types.
    expect(tester.testTextInput.isVisible, isTrue);
    await app.type('Soup');
    await app.tapLabel('Save');
    await app.tapLabel('More for this recipe');
    await app.tapLabel('Send to someone');
    await app.waitFor(find.bySemanticsLabel(_pick));
    expect(find.bySemanticsLabel('Not in the file'), findsOneWidget);
    await send(app, files);
    expect(files.sent.single.name, 'Macromamba-Soup.json');
    expect(utf8.decode(files.sent.single.bytes), contains('"name":"Soup"'));
  });

  testWidgets('what the screen reader says', (tester) async {
    final (app, _) = await open(tester);
    await toFolder(app);
    final labels = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        if (node.label.isNotEmpty) node.label.replaceAll('\u00a0', ' '),
    ];
    expect(labels, [
      'Back',
      'Send this folder',
      'Meal prep',
      '3 recipes in one file',
      'Chicken with rice, Chili con carne, Overnight oats',
      'With all ingredients, amounts and portions',
      'Your own foods in them go along',
      'Protein powder\n380 kcal per 100 g, with your weight of 1 tablespoon',
      'Vanilla skyr\n72 kcal per 100 g, copied and changed by you',
      'Not in the file',
      'Your other recipes, your diary, your body weight and your target.',
      'Anyone who gets the file can read it.',
      _pick,
      'Cancel',
    ]);
    expect(find.widgetWithText(AppButton, _pick), findsOneWidget);
  });
}
