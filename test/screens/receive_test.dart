// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/folder_page.dart';
import 'package:macromamba/screens/receive_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/app_rows.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'folder_harness.dart';
import 'receive_harness.dart';
import 'send_harness.dart';

const _changed =
    'Something on this phone has changed, and nothing is saved yet. Look once '
    'more what comes.';
const _bad = 'We can’t read this file';

void main() {
  setUpAll(loadFont);

  /// The receiver of the approved picture has the same chicken, another chili
  /// and another protein powder.
  Future<void> fillReceiver(CookingTester app) async {
    await app.fillFolders({
      null: {'Chicken with rice': 524, 'Chili con carne': 500},
    });
    await app.tester.runAsync(
      () => OwnFoodStore(app.store.real).add('Protein powder', ofCalories(400)),
    );
  }

  Future<(CookingTester, PhoneFiles)> open(
    WidgetTester tester, {
    Future<void> Function(CookingTester app)? fill,
    void Function(PhoneFiles files)? prepare,
  }) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    await fill?.call(app);
    prepare?.call(files);
    await app.restart(openFoods: kitchenFoods);
    return (app, files);
  }

  Future<Uint8List> folderFile(WidgetTester tester) =>
      sentBy(tester, (it) => it.fillPictured(), folder: 'Meal prep');

  String? tagOf(WidgetTester tester, String title) {
    final row = tester.widget<AppRow>(
      find.byWidgetPredicate((it) => it is AppRow && it.title == title),
    );
    return switch (row.trailing) {
      AppTag(:final text, :final isHighlighted) =>
        isHighlighted ? '$text!' : text,
      _ => null,
    };
  }

  testWidgets('one recipe, as in the approved picture', (tester) async {
    final (app, files) = await open(tester);
    final before = await everythingIn(app);
    await app.openFile(files, await app.chiliFile(), 'Keep it');
    expect(app.texts, [
      'New recipe',
      'Someone sent you',
      'Chili con carne',
      '628',
      'kcal per portion',
      '6 ingredients, 4 portions',
      for (final (name, amount) in [
        ('Minced beef', '500 g'),
        ('Kidney beans', '1 can'),
        ('Tomatoes, tin', '1 can'),
        ('Onion', '2 pieces'),
        ('Oil', '2 tablespoons'),
        ('Rice, dry', '250 g'),
      ]) ...[name, amount],
      'See all values',
      'Keep it',
      'No thanks',
    ]);
    expect(await everythingIn(app), before, reason: 'nothing is saved yet');

    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    expect(find.text('628'), findsOneWidget);
    expect(await app.recipeNames(), ['Chili con carne']);
    expect(files.held, isEmpty);
    await app.systemBack();
    expect(find.byType(ReceivePage), findsNothing);
    expect(find.text('Chili con carne'), findsOneWidget, reason: 'in the list');
  });

  testWidgets('a food that this phone does not know has its values here too', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    await app.openFile(files, await app.chiliFile(hasForeign: true), 'Keep it');
    expect(find.text('628'), findsOneWidget);
    expect(app.rows.first, 'Beef from the farm');
    await tester.scrollUntilVisible(
      find.text('212 kcal per 100 g, values from the sender'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Foods that come along'), findsOneWidget);
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    expect(find.text('628'), findsOneWidget);
  });

  testWidgets('a folder, as in the approved picture', (tester) async {
    final (app, files) = await open(tester, fill: fillReceiver);
    final before = await everythingIn(app);
    await app.openFile(files, await folderFile(tester), 'Keep 2 recipes');
    expect(app.texts, [
      'New recipes',
      'Someone sent you',
      'Meal prep, 3 recipes',
      'Tap a recipe to see what’s in it.',
      'Chicken with rice',
      'You have the same one already.',
      'not added',
      'Chili con carne',
      'Yours is different and stays. This one becomes “Chili con carne (2)”.',
      'new',
      'Overnight oats',
      '465 kcal per portion',
      'new',
      'Foods that come along',
      'Protein powder',
      'Yours stays. This one becomes “Protein powder (2)”.\n'
          'With a weight for 1 tablespoon (10 g)',
      'new',
      'Vanilla skyr',
      '72 kcal per 100 g, values from the sender',
      'new',
      'Goes into: Meal prep',
      'A new folder. Tap to choose another one or none',
      'Keep 2 recipes',
      'No thanks',
    ]);
    expect(await everythingIn(app), before);

    // What is in one of them, before anything is saved.
    await app.tapText('Overnight oats');
    expect(find.text('465'), findsOneWidget);
    expect(app.rows, ['Onion', 'Protein powder (2)', 'Vanilla skyr']);
    await app.systemBack();

    await app.tapAndWait('Keep 2 recipes', '2 recipes are now yours');
    expect(
      find.text('Now under “Recipes”, in the folder “Meal prep”.'),
      findsOneWidget,
    );
    expect(await app.storedFolders(), [
      'Meal prep: Chili con carne (2), Overnight oats',
      '-: Chicken with rice, Chili con carne',
    ]);
    expect(
      (await everythingIn(app)).where((it) => !it.contains('device')),
      containsAll(before.where((it) => !it.contains('device'))),
      reason: 'what was here is as it was',
    );
    await app.tapText('Show the folder');
    expect(find.byType(FolderPage), findsOneWidget);
    expect(app.rows, ['Chili con carne (2)', 'Overnight oats']);
    await app.systemBack();
    expect(find.text('Meal prep'), findsOneWidget);
    expect(find.byType(ReceivePage), findsNothing);
  });

  testWidgets('"No thanks", the arrow and the back button change nothing', (
    tester,
  ) async {
    final (app, files) = await open(tester, fill: fillReceiver);
    final bytes = await folderFile(tester);
    final before = await everythingIn(app);
    for (final leave in [
      () => app.tapText('No thanks'),
      () => app.tapLabel('Back'),
      app.systemBack,
    ]) {
      await app.openFile(files, bytes, 'No thanks');
      expect(files.held, hasLength(1));
      await leave();
      expect(find.byType(ReceivePage), findsNothing);
      expect(files.held, isEmpty);
    }
    expect(await everythingIn(app), before);
  });

  testWidgets('the first thing the app ever sees is a file', (tester) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    files.handOver(place, await app.chiliFile());
    await app.start(openFoods: kitchenFoods);
    await app.waitFor(find.text('Keep it'));
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    expect(await app.recipeNames(), ['Chili con carne']);
  });

  testWidgets('Android ends the app and brings it back: the file is there '
      'again', (tester) async {
    final (app, files) = await open(tester);
    await app.openFile(files, await app.chiliFile(), 'Keep it');
    // As OpenedFiles.kt does with what it has saved.
    files
      ..held.clear()
      ..handOver(place);
    await app.restart(openFoods: kitchenFoods);
    await app.waitFor(find.text('Keep it'));
    expect(await app.recipeNames(), isEmpty);
  });

  testWidgets('a page with something unsaved stays as it is below', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    await app.cook({'Onion': 160});
    await app.tapText('Add a food');
    await app.choose('Oil');
    await app.tapText('Grams');
    await app.type('17');
    await app.openFile(files, await app.chiliFile(), 'Keep it');
    await app.tapAndWait('Keep it', '1 recipe is now yours');
    expect(find.text('Now under “Recipes”.'), findsOneWidget);
    expect(
      find.text('Show my recipes'),
      findsNothing,
      reason: 'it would close',
    );
    await app.tapText('OK');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.text('17'), findsOneWidget);
    await app.tapText('Put it in the pot');
    final meal = (await tester.runAsync(
      () => OpenMealStore(app.store.real).read(),
    ))!;
    expect([for (final it in meal.ingredients) it.grams], [160, 17]);
  });

  testWidgets('it waits until a page below has stored something', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    await app.cook({'Onion': 160});
    await app.tapText('Save');
    await app.type('Soup');
    final bytes = await app.chiliFile();
    final slowly = app.store.slowly = Completer<void>();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Save').last);
    await tester.pump();
    await files.openWith(tester, place, bytes);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byType(ReceivePage), findsNothing);
    app.store.slowly = null;
    slowly.complete();
    for (var i = 0; i < 200 && find.text('Keep it').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    await app.finish();
    expect(await app.recipeNames(), ['Soup']);
    await app.systemBack();
    expect(find.byType(RecipePage), findsOneWidget, reason: 'the soup');
  });

  testWidgets('the same file twice is one page, and one recipe', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    final bytes = await app.chiliFile();
    await app.openFile(files, bytes, 'Keep it');
    await files.openWith(tester, place);
    await app.finish();
    await app.waitFor(find.text('Keep it'));
    expect(find.byType(ReceivePage, skipOffstage: false), findsOneWidget);
    expect(files.held, hasLength(1));
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));

    final before = await everythingIn(app);
    await app.openFile(files, bytes, 'You have the same one already.');
    expect(find.text('Keep it'), findsNothing);
    await app.tapText('OK');
    expect(find.byType(RecipePage), findsOneWidget);
    await app.systemBack();
    await app.openFile(files, bytes, 'You have the same one already.');
    await app.tapText('Show it');
    expect(find.byType(RecipePage), findsOneWidget);
    expect(await everythingIn(app), before);
  });

  testWidgets('a second file lies above the first, which knows what came', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    final first = await app.chiliFile();
    final second = changed(first, (it) {
      final recipe = (it['recipes'] as List).single as Map<String, dynamic>;
      recipe['id'] = 'd' * 32;
      recipe['portions'] = 2;
    });
    await app.openFile(files, first, 'Keep it');
    await files.openWith(tester, 'content://messenger/2', second);
    await app.finish();
    await app.waitFor(find.text('6 ingredients, 2 portions'));
    await app.tapAndWait('Keep it', '1 recipe is now yours');
    await app.tapText('OK');
    expect(find.text('6 ingredients, 4 portions'), findsOneWidget);
    await app.tapAndWait('Keep it', _changed);
    expect(await app.recipeNames(), ['Chili con carne']);
    expect(
      find.text(
        'Yours is different and stays. This one becomes “Chili con carne (2)”.',
      ),
      findsOneWidget,
    );
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    expect(await app.recipeNames(), ['Chili con carne', 'Chili con carne (2)']);
  });

  testWidgets('the same one in the bin: it comes, and the bin keeps its own', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    final bytes = await app.chiliFile();
    await app.openFile(files, bytes, 'Keep it');
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    await tester.runAsync(() => RecipeStore(app.store.real).delete('c' * 32));
    await app.restart(openFoods: kitchenFoods);
    await app.openFile(files, bytes, 'Keep it');
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    expect(await app.recipeNames(), ['Chili con carne']);
    final rows = await tester.runAsync(
      () => app.store.real.select('SELECT id FROM recipe'),
    );
    expect(rows, hasLength(2));
  });

  testWidgets('into another folder, a new one, or none', (tester) async {
    final (app, files) = await open(
      tester,
      fill: (app) => app.fillFolders({
        'Baking': {'Cheesecake': 380},
      }),
    );
    await app.openFile(files, await folderFile(tester), 'Keep 3 recipes');
    await app.tapText('Goes into: Meal prep');
    expect(app.rows, ['Meal prep', 'Baking', 'No folder', 'New folder']);
    await app.tapText('Baking');
    await app.waitFor(find.text('Goes into: Baking'));
    expect(
      app.textOf('Goes into: Baking'),
      'Your folder. Tap to choose another one or none',
    );
    await app.tapText('Goes into: Baking');
    await app.tapText('No folder');
    await app.waitFor(find.text('Goes into no folder'));
    await app.tapText('Goes into no folder');
    await app.tapText('New folder');
    await app.type('From Kim');
    final before = await everythingIn(app);
    await app.tapText('Choose this folder');
    await app.waitFor(find.text('Goes into: From Kim'));
    expect(await everythingIn(app), before, reason: 'no folder is made yet');
    await app.tapText('Goes into: From Kim');
    expect(app.rows.take(3), ['Meal prep', 'From Kim', 'Baking']);
    await app.systemBack();
    await app.tapAndWait('Keep 3 recipes', '3 recipes are now yours');
    expect(await app.storedFolders(), [
      'Baking: Cheesecake',
      'From Kim: Chicken with rice, Chili con carne, Overnight oats',
    ]);
  });

  testWidgets('a whole file to take along is shown as one, with all in it', (
    tester,
  ) async {
    final bytes = await sentBy(tester, (it) async {
      await it.fillPictured();
      await it.fillScanned();
    }, isWhole: true);
    final (app, files) = await open(tester, fill: fillReceiver);
    await app.openFile(files, bytes, 'Add it');
    expect(app.texts.first, 'From a file');
    expect(find.text('Someone sent you'), findsNothing);
    expect(find.text('Everything saved on a phone'), findsOneWidget);
    expect(find.textContaining('9 recipes'), findsOneWidget);
    expect(app.textOf('Cheesecake'), 'In Baking, 380 kcal per portion');
    final list = find.byType(Scrollable).first;
    for (final it in ['Oat bar', 'Baking']) {
      await tester.scrollUntilVisible(find.text(it), 200, scrollable: list);
    }
    expect(tagOf(tester, 'Baking'), 'new!');
    await app.tapAndWait('Add it', '8 recipes are now yours');
    expect(await app.storedFolders(), hasLength(3));
  });

  testWidgets('fifty damaged files: a plain sentence each, and no change', (
    tester,
  ) async {
    final (app, files) = await open(tester, fill: fillReceiver);
    final bytes = await sentBy(tester, (it) async {
      await it.fillPictured();
      await it.fillScanned();
    }, isWhole: true);
    final before = await everythingIn(app);
    // Every kind is refused in test/data/receiving_test.dart. Here is what the
    // app does with them.
    for (final MapEntry(key: name, value: it) in damaged(bytes).entries) {
      await files.openWith(tester, place, it);
      await app.finish();
      await app.waitFor(find.text(_bad));
      expect(
        find.text(
          'It’s damaged, too big or isn’t from Macromamba. Ask for it to be '
          'sent again.',
        ),
        findsOneWidget,
        reason: name,
      );
      expect(find.text('Nothing on your phone was changed.'), findsOneWidget);
      expect(find.byType(AppButton), findsOneWidget);
      await app.tapText('OK');
      expect(find.byType(ReceivePage), findsNothing);
    }
    expect(await everythingIn(app), before);
  });

  testWidgets('a newer, a huge and an endless one, and one that Android does '
      'not hand over', (tester) async {
    final (app, files) = await open(tester);
    final bytes = await app.chiliFile();
    Future<void> check(String? place, Uint8List? bytes, String says) async {
      await files.openWith(tester, place, bytes);
      await app.finish();
      await app.waitFor(find.text(says));
      await app.tapText('OK');
    }

    await check(
      place,
      changed(bytes, (it) => it['version'] = 5),
      'This file needs a newer Macromamba',
    );
    await check(place, Uint8List(mostBytes + 1), _bad);
    await check(
      place,
      changed(bytes, (it) {
        final recipe = (it['recipes'] as List).single as Map<String, dynamic>;
        final parts = recipe['ingredients'] as List;
        recipe['ingredients'] = [for (var i = 0; i < 1001; i++) parts.first];
      }),
      _bad,
    );
    await check(null, null, 'We can’t open this file');
    await check('content://gone/1', null, 'We can’t open this file');
    files.errors['readFile'] = PlatformException(code: 'failed');
    await files.openWith(tester, place, bytes);
    await app.finish();
    await app.waitFor(
      find.text(
        'Tap it in the other app once more. If that doesn’t help, save it on '
        'your phone and pick it under More, “Save or get data”.',
      ),
    );
  });

  testWidgets('a slow app does not hold up the page', (tester) async {
    final (app, files) = await open(tester);
    files.slowly = Completer<void>();
    await files.openWith(tester, place, await app.chiliFile());
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(ReceivePage), findsOneWidget);
    await tester.binding.handlePopRoute();
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(ReceivePage), findsNothing);
    files.slowly!.complete();
    await app.finish();
    expect(find.byType(ReceivePage), findsNothing);
  });

  testWidgets('no room left: it says so, and nothing is half saved', (
    tester,
  ) async {
    final (app, files) = await open(tester, fill: fillReceiver);
    await app.openFile(files, await folderFile(tester), 'Keep 2 recipes');
    final before = await everythingIn(app);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Keep 2 recipes');
    expect(find.textContaining('full'), findsOneWidget);
    expect(await everythingIn(app), before);
    app.store.problem = null;
    await app.tapAndWait('Keep 2 recipes', '2 recipes are now yours');
  });

  testWidgets('two quick taps keep it once, and the first ones of a page do '
      'nothing', (tester) async {
    final (app, files) = await open(tester);
    await app.openFile(files, await app.chiliFile(), 'Keep it');
    await app.tapTwice(find.text('Keep it'), find.byType(RecipePage));
    expect(await app.recipeNames(), ['Chili con carne']);
  });

  testWidgets('texts of a file are text, and not longer than a page can have', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    const link = '<b>https://example.org</b> [x](y) {name} %s';
    final zalgo = 'e${'\u0301' * 900}';
    final bytes = changed(await folderFile(tester), (it) {
      final recipes = (it['recipes'] as List).cast<Map<String, dynamic>>();
      recipes[0]['name'] = link;
      recipes[1]['name'] = 'W' * 4000;
      recipes[2]['name'] = '\u202e$zalgo soup';
    });
    await app.openFile(files, bytes, 'Keep 3 recipes');
    expect(find.text(link), findsOneWidget);
    expect(find.text('${'W' * 119}…'), findsOneWidget);
    expect(app.texts.join(), isNot(contains('\u202e')));
    expect(app.texts.every((it) => it.length < 400), isTrue);
    await app.tapAndWait('Keep 3 recipes', '3 recipes are now yours');
  });

  for (final (kind, long) in [
    ('words', 'Sunday stew for all ' * 200),
    ('letters', 'W' * 4000),
    ('accents', 'e${'\u0301' * 3999}'),
  ]) {
    testWidgets('a name far too long is cut, said, and can be deleted: $kind', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      final file = changed(
        await app.chiliFile(),
        (it) => ((it['recipes'] as List).single as Map)['name'] = long,
      );
      await app.openFile(files, file, 'Someone sent you');
      expect(find.text('Very long names are cut short here.'), findsOneWidget);
      final shown = tester
          .widget<AppHeading>(find.byType(AppHeading).first)
          .text;
      await app.tapText('Keep it');
      await app.waitFor(find.byType(RecipePage));
      final [name] = await app.recipeNames();
      expect(name, shown);
      expect(name.characters.length, lessThanOrEqualTo(120));
      expect(name.length, lessThan(300));
      expect(find.bySemanticsLabel('Back').hitTestable(), findsOneWidget);
      await app.systemBack();
      await app.openFile(files, file, 'You have the same one already.');
      await app.tapText('Show it');
      await tester.tap(find.bySemanticsLabel('More for this recipe'));
      await tester.pumpAndSettle();
      await app.tapText('Delete');
      await app.tapText('Delete');
      await app.finish();
      expect(await app.recipeNames(), isEmpty);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'a name of 4,000 letters from one’s own file can be deleted too',
    (tester) async {
      final (app, files) = await open(
        tester,
        fill: (it) => it.fillFolders({
          null: {'Sunday stew for all ' * 199: 100},
        }),
      );
      expect(files.held, isEmpty);
      await app.tapText('Recipes');
      await tester.tap(find.byType(AppRow).first);
      await tester.pumpAndSettle();
      await app.waitFor(find.byType(RecipePage));
      expect(find.bySemanticsLabel('Back').hitTestable(), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('More for this recipe'));
      await tester.pumpAndSettle();
      await app.tapText('Delete');
      await app.tapText('Delete');
      await app.finish();
      expect(await app.recipeNames(), isEmpty);
      await app.finish();
      expect(tester.takeException(), isNull);
      expect(await app.recipeNames(), isEmpty);
    },
  );

  testWidgets('what a weight is, and the package a food will stand for', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    final file = await sentBy(
      tester,
      (it) => it.fillPictured(),
      folder: 'Meal prep',
    );
    final strange = changed(file, (it) {
      ((it['unit_weights'] as List).first as Map)['grams'] = 99999;
      for (final food in it['foods'] as List) {
        if ((food as Map)['name'] == 'Protein powder') {
          food['barcode'] = '2900000000094';
        }
      }
    });
    await app.openFile(files, strange, 'Keep 3 recipes');
    expect(
      app.texts,
      contains(
        allOf(
          contains('If you scan 2900000000094, you get this one.'),
          contains('With a weight for 1 tablespoon (99,999 g)'),
        ),
      ),
    );
  });

  testWidgets('values that can’t be are pointed out', (tester) async {
    final (app, files) = await open(tester);
    final bytes = changed(await folderFile(tester), (it) {
      ((it['foods'] as List).first as Map)['nutrients'] = {'ENERCC': 5000};
    });
    await app.openFile(files, bytes, 'Keep 3 recipes');
    expect(find.textContaining('can’t be right'), findsOneWidget);
  });

  testWidgets('many recipes: ten at first, then all', (tester) async {
    final (app, files) = await open(tester);
    final bytes = await sentBy(
      tester,
      (it) => it.fillMany([for (var i = 10; i < 40; i++) 'Dish $i'], 'Much'),
      folder: 'Much',
    );
    await app.openFile(files, bytes, 'Keep 30 recipes');
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Show all recipes'),
      200,
      scrollable: list,
    );
    expect(find.text('Dish 20'), findsNothing);
    await app.tapText('Show all recipes');
    await tester.scrollUntilVisible(
      find.text('Dish 39'),
      200,
      scrollable: list,
    );
    await app.tapAndWait('Keep 30 recipes', '30 recipes are now yours');
  });

  testWidgets('without the list of foods the names of the file count', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start(openFoods: (_) async => throw const FormatException());
    await app.openFile(files, await app.chiliFile(), 'Keep it');
    expect(app.rows.first, 'Minced beef');
  });

  testWidgets('foods have the names of the reader’s language', (tester) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods, language: 'de');
    await app.openFile(files, await app.chiliFile(), 'Behalten');
    expect(app.rows.first, 'Hackfleisch');
  });

  testWidgets('what the screen reader says', (tester) async {
    final (app, files) = await open(tester, fill: fillReceiver);
    await app.openFile(files, await folderFile(tester), 'Keep 2 recipes');
    expect(
      [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          if (node.label.isNotEmpty) node.label.replaceAll('\u00a0', ' '),
      ].take(6),
      [
        'Back',
        'New recipes',
        'Someone sent you',
        'Meal prep, 3 recipes',
        'Tap a recipe to see what’s in it.',
        'Chicken with rice\nYou have the same one already.\nnot added',
      ],
    );
    expectTouchAreasAndNames(tester);
  });

  testWidgets('the texts that tools/receive-test.sh waits for', (tester) async {
    final (app, files) = await open(tester);
    // The file that the script hands over, out of the script.
    final script = File('tools/receive-test.sh').readAsStringSync();
    final bytes = utf8.encode(
      RegExp("^recipe='(.*)'\$", multiLine: true).firstMatch(script)![1]!,
    );
    await app.openFile(files, bytes, 'Keep it');
    for (final label in ['Someone sent you', 'Borrowed soup']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.bySemanticsLabel('321 kcal per portion'), findsOneWidget);
    await app.tapText('Keep it');
    await app.waitFor(find.byType(RecipePage));
    await app.waitFor(find.bySemanticsLabel('One portion has 321 kcal'));
    await app.openFile(files, bytes, 'You have the same one already.');
    await app.tapText('OK');
    await files.openWith(tester, null);
    await app.finish();
    await app.waitFor(find.text('We can’t open this file'));
  });
}
