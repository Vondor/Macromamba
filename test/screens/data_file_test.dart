// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/l10n/numbers.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/data_file_pages.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/recipes_page.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';

const _place = 'content://files/1';
const _saved = 'The file is saved';
const _question = 'Add it to what’s on this phone?';
const _notSaved =
    'We couldn’t save the file there. Try again, or pick another place.';
const _oldLost = 'What was in the old file there is lost.';
const _notWhole =
    'If there’s a new file there now, don’t use it: it isn’t complete.';

extension on CookingTester {
  Future<void> saveRecipe(String name, Map<String, num> foods) async {
    await tapText('Cook');
    await cook(foods);
    await tapText('Save');
    await type(name);
    await tapText('Save');
    expect(find.byType(RecipePage), findsOneWidget);
    await systemBack();
  }

  Future<void> addOwn(String name, String calories) async {
    await tapText('More');
    await tapText('My foods');
    await tapLabel('Add your own food');
    for (final (label, text) in [
      ('Name', name),
      ('Calories in kcal', calories),
    ]) {
      await type(
        text,
        into: find.descendant(
          of: find.byWidgetPredicate(
            (it) => it is AppField && it.label == label,
          ),
          matching: find.byType(TextField),
        ),
      );
    }
    await tapText('Save');
    await systemBack();
  }

  Future<void> openPage() async {
    await tapText('More');
    await tapText('Save or get data');
    expect(find.byType(SaveFilePage), findsOneWidget);
  }

  /// All recipes and own foods, also those in the bin.
  Future<List<String>> rows() async => (await tester.runAsync(
    () async => [
      for (final table in ['food', 'recipe', 'recipe_ingredient'])
        for (final row in await store.real.select(
          'SELECT * FROM $table ORDER BY id',
        ))
          '$table $row',
    ],
  ))!;
}

void main() {
  setUpAll(loadFont);

  List<String> texts(WidgetTester tester) => [
    for (final text in tester.widgetList<AppText>(find.byType(AppText)))
      text.text,
  ];

  /// What a page with one statement says, without its title and its button.
  List<String> statement(
    WidgetTester tester, {
    String button = 'Show my recipes',
  }) {
    final all = texts(tester);
    expect(all.first, 'From a file');
    expect(all.last, button);
    return all.sublist(1, all.length - 1);
  }

  /// A file with a recipe that has an own food in it, on a phone without
  /// anything.
  Future<(CookingTester, PhoneFiles)> withFile(WidgetTester tester) async {
    final files = PhoneFiles(tester);
    final old = CookingTester(tester);
    await old.start();
    await old.addOwn('Bean curd', '120');
    await old.saveRecipe('Stew', {'Bean curd': 200, 'Mystery jam': 50});
    await old.openPage();
    await old.tapAndWait('Save the file', _saved);
    await tester.pumpWidget(const SizedBox());
    final app = CookingTester(tester);
    await app.start();
    files.calls.clear();
    return (app, files);
  }

  group('own weights of pieces and spoons', () {
    /// An app that has only [grams] for a piece of onion, at the page about the
    /// file.
    Future<CookingTester> withWeight(WidgetTester tester, String grams) async {
      final app = CookingTester(tester);
      await app.start(openFoods: kitchenFoods);
      await app.tapLabel('Search for a food');
      await app.choose('Onion');
      await app.tapLabel('Where the values come from');
      await app.tapText('1 piece');
      await app.type(grams, into: find.byType(TextField).first);
      await app.tapText('Save');
      for (var i = 0; i < 3; i++) {
        await app.systemBack();
      }
      await app.openPage();
      return app;
    }

    Future<List<Object?>> stored(CookingTester app) async =>
        (await app.tester.runAsync(
          () async => [
            for (final row in await app.store.real.select(
              'SELECT grams FROM unit_weight WHERE deleted_at IS NULL',
            ))
              row['grams'],
          ],
        ))!;

    testWidgets('go from one phone to another also without anything '
        'else', (tester) async {
      PhoneFiles(tester);
      final old = await withWeight(tester, '100');
      expect(find.text('Own weights of pieces and spoons'), findsOneWidget);
      await old.tapAndWait('Save the file', _saved);
      expect(
        find.text('In it: 1 own weight of a piece or spoon.'),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      final app = CookingTester(tester);
      await app.start(openFoods: kitchenFoods);
      await app.openPage();
      await app.tapAndWait('Get data from a file', _question);
      expect(
        find.textContaining('1 own weight of a piece or spoon'),
        findsOneWidget,
      );
      await app.tapText('Add it');
      expect(statement(tester, button: 'OK'), [
        'Done',
        'New: 1 own weight of a piece or spoon.',
      ]);
      expect(await stored(app), [100]);
      // Once more, and nothing is new.
      await app.systemBack();
      await app.tapAndWait('Get data from a file', _question);
      await app.tapText('Add it');
      expect(
        statement(tester, button: 'OK').first,
        'Everything was already here',
      );
    });

    testWidgets('of the phone count before those of the file, and the app says '
        'so', (tester) async {
      PhoneFiles(tester);
      final old = await withWeight(tester, '100');
      await old.tapAndWait('Save the file', _saved);
      await tester.pumpWidget(const SizedBox());
      final app = await withWeight(tester, '90');
      await app.tapAndWait('Get data from a file', _question);
      await app.tapText('Add it');
      expect(statement(tester, button: 'OK'), [
        'Nothing was added',
        'For some pieces or spoons, the file has another weight than this '
            'phone. What you set on this phone still counts here.',
      ]);
      expect(await stored(app), [90]);
    });
  });

  testWidgets('from one app into another: saved, asked, added, and the second '
      'time nothing is new', (tester) async {
    final files = PhoneFiles(tester);
    final old = CookingTester(tester);
    await old.start();
    await old.addOwn('Bean curd', '120');
    await old.saveRecipe('Stew', {'Bean curd': 200, 'Mystery jam': 50});
    await old.saveRecipe('Chili', chili);
    await old.openPage();
    final rows = tester.widgetList<AppRow>(find.byType(AppRow));
    expect(
      [for (final row in rows) (row.title, row.value)],
      [('Password', null), ('Recipes', '2'), ('My foods', '1')],
    );
    expect(
      find.text('Off. Anyone who gets the file can read it'),
      findsOneWidget,
    );
    expect(files.calls, isEmpty);
    await old.tapAndWait('Save the file', _saved);
    expect(files.calls, ['pickNewFile', 'writeFile']);
    expect(files.name, matches(RegExp(r'^Macromamba-20\d\d-\d\d-\d\d\.json$')));
    expect(find.text('In it: 2 recipes and 1 own food.'), findsOneWidget);
    await old.tapText('OK');
    expect(
      find.text('With a file, for example for a new phone'),
      findsOneWidget,
    );
    final before = await old.stored();
    await tester.pumpWidget(const SizedBox());

    final app = CookingTester(tester);
    await app.start();
    await app.openPage();
    expect(find.text('There’s nothing to save yet'), findsOneWidget);
    expect(find.text('Save the file'), findsNothing);
    await app.tapAndWait('Get data from a file', _question);
    expect(find.text('2 recipes and 1 own food'), findsOneWidget);
    final today = lookupAppTexts(const Locale('en')).day(DateTime.now());
    expect(find.text('Macromamba, $today'), findsOneWidget);
    // Nothing happens before the answer.
    expect(await app.rows(), isEmpty);
    await app.tapText('Cancel');
    expect(await app.rows(), isEmpty);
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    expect(statement(tester), [
      'Done',
      'New: 2 recipes and 1 own food.',
    ], reason: 'nothing about what is not the case');
    await app.tapText('Show my recipes');
    expect(find.byType(RecipesPage), findsOneWidget);
    expect(find.text('Chili'), findsOneWidget);
    expect(find.text('Stew'), findsOneWidget);
    expect(await app.stored(), unorderedEquals(before));
    // The own food is one that can be found, and the recipe opens.
    await app.tapText('Stew');
    expect(find.text('Bean curd'), findsWidgets);
    await app.systemBack();
    await app.tapText('Cook');
    await app.tapLabel('Search for a food');
    await app.type('bean curd');
    expect(find.text('Bean curd'), findsWidgets);
    await app.systemBack();

    final once = await app.rows();
    await app.openPage();
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    expect(statement(tester), [
      'Everything was already here',
      'So nothing was added.',
    ]);
    await app.systemBack();
    // Back leads to the page before, which shows the numbers of now.
    expect(find.byType(SaveFilePage), findsOneWidget);
    expect(await app.rows(), once);
  });

  testWidgets('what is here already is told, and an equal name gets a number', (
    tester,
  ) async {
    final (app, _) = await withFile(tester);
    await app.saveRecipe('Stew', {'Onion': 100});
    await app.openPage();
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    expect(statement(tester), [
      'Done',
      'New: 1 recipe and 1 own food.',
      'If something here already had the same name, the one from the file got '
          'a number, like “Chili (2)”.',
    ]);
    await app.tapText('Show my recipes');
    expect(find.text('Stew'), findsOneWidget);
    expect(find.text('Stew (2)'), findsOneWidget);
    // Now a change on the phone: only the recipe is new again.
    await app.tapText('Stew (2)');
    await app.tapLabel('More for this recipe');
    await app.tapText('Rename');
    await app.type('Goulash');
    await app.tapText('Save');
    await app.systemBack();
    await app.openPage();
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    expect(statement(tester).take(3), [
      'Done',
      'New: 1 recipe.',
      'Already here, so not added again: 1 own food.',
    ]);
  });

  testWidgets('an open meal and unkept changes are said, and stay', (
    tester,
  ) async {
    final (app, _) = await withFile(tester);
    await app.saveRecipe('Rice', {'Rice, dry': 100});
    await app.tapText('Rice');
    await app.tapText('Change');
    await app.setPortions(7);
    await tester.pumpWidget(const SizedBox());
    await app.restart();
    await app.tapText('Cook');
    await app.cook({'Onion': 30});
    while (find.byType(CookPage).evaluate().isEmpty) {
      await app.systemBack();
    }
    await app.openPage();
    expect(find.textContaining('The meal you’re cooking'), findsOneWidget);
    expect(find.textContaining('You began to change'), findsOneWidget);
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    await app.tapText('Show my recipes');
    await app.tapText('Cook');
    await app.tapText('Go on with your meal');
    expect(find.text('Onion'), findsWidgets);
    await app.systemBack();
    await app.openPage();
    expect(find.textContaining('The meal you’re cooking'), findsOneWidget);
    expect(find.textContaining('You began to change'), findsOneWidget);
  });

  testWidgets('cooked pots are in the file, and named if there are any', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await app.saveRecipe('Stew', {'Oil': 20});
    await app.openPage();
    expect(find.text('Cooked ahead'), findsNothing);
    expect(find.text('Entries in “My day”'), findsNothing);
    await app.systemBack();
    await app.tapText('Recipes');
    await app.tapText('Stew');
    await app.tapText('I cooked it');
    await app.tapText('Count what’s left');
    await app.systemBack();
    await app.openPage();
    expect(find.text('Cooked ahead'), findsOneWidget);
    await app.tapAndWait('Save the file', _saved);
    expect(find.textContaining('1 recipe and 1 cooked pot'), findsOneWidget);
    expect(decodeDataFile(files.files[_place]!).pots, hasLength(1));
  });

  testWidgets('with nothing but an open meal, it says how to take that along', (
    tester,
  ) async {
    PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await app.openPage();
    const hint =
        'To take along the meal you’re cooking, save it as a recipe first.';
    expect(find.text(hint), findsNothing);
    await app.systemBack();
    await app.tapText('Cook');
    await app.cook({'Onion': 30});
    while (find.byType(CookPage).evaluate().isEmpty) {
      await app.systemBack();
    }
    await app.openPage();
    expect(find.text('There’s nothing to save yet'), findsOneWidget);
    expect(find.text(hint), findsOneWidget);
  });

  group('saving', () {
    Future<(CookingTester, PhoneFiles)> open(WidgetTester tester) async {
      final files = PhoneFiles(tester);
      final app = CookingTester(tester);
      await app.start();
      await app.saveRecipe('Rice', {'Rice, dry': 100});
      await app.openPage();
      return (app, files);
    }

    testWidgets('a closed window is no error', (tester) async {
      final (app, files) = await open(tester);
      files.pick = null;
      final before = texts(tester);
      await app.tapText('Save the file');
      for (var i = 0; i < 2000 && files.calls.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump();
      }
      await app.finish();
      await app.tapText('Get data from a file');
      expect(files.calls, ['pickNewFile', 'pickFile']);
      expect(texts(tester), before);
      // And it can be tried again at once.
      files.pick = _place;
      await app.tapAndWait('Save the file', _saved);
    });

    testWidgets('quick taps open one window', (tester) async {
      final (app, files) = await open(tester);
      files.open = Completer();
      await tester.tap(find.text('Save the file'));
      await tester.tap(find.text('Save the file'));
      await tester.tap(find.text('Get data from a file'));
      files.open!.complete();
      await app.waitFor(find.text(_saved));
      expect(files.calls, ['pickNewFile', 'writeFile']);
    });

    for (final (code, isLeft, isOldLost, problem) in [
      ('failed', false, false, _notSaved),
      ('failed', true, false, '$_notSaved $_notWhole'),
      ('failed', false, true, '$_notSaved $_oldLost'),
      ('failed', true, true, '$_notSaved $_oldLost $_notWhole'),
      (
        'full',
        false,
        false,
        'There’s no room left there, so we couldn’t save the file. Free up '
            'some space or pick another place.',
      ),
      ('something new', null, null, _notSaved),
    ]) {
      testWidgets('a failed write is said and never called saved: $code, '
          '$isLeft, $isOldLost', (tester) async {
        final (app, files) = await open(tester);
        files.errors['writeFile'] = PlatformException(
          code: code,
          details: isLeft == null
              ? null
              : {'isLeft': isLeft, 'isOldLost': isOldLost},
        );
        await app.tapAndWait('Save the file', problem);
        expect(find.text(_saved), findsNothing);
        files.errors.clear();
        await app.tapAndWait('Save the file', _saved);
        expect(decodeDataFile(files.files[_place]!).recipes, hasLength(1));
      });
    }

    testWidgets('a phone without the window', (tester) async {
      final (app, files) = await open(tester);
      final error = PlatformException(code: 'noWindow');
      files.errors.addAll({'pickNewFile': error, 'pickFile': error});
      const problem =
          'We couldn’t open your phone’s window for files. Try again. If that '
          'doesn’t help, restart your phone.';
      await app.tapAndWait('Save the file', problem);
      await app.tapAndWait('Get data from a file', problem);
      expect(find.text(_saved), findsNothing);
    });

    testWidgets('data that can’t be read makes no file', (tester) async {
      final (app, files) = await open(tester);
      app.store.problem = StoreProblem.other;
      await app.tapText('Save the file');
      expect(find.textContaining('put your data into the file'), findsOne);
      expect(files.calls, isEmpty);
      app.store.problem = null;
      await app.tapAndWait('Save the file', _saved);
    });

    testWidgets('goes on after Android closed the app behind the window', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      files.leftOver = {'place': _place, 'isNew': true};
      await app.restart();
      await app.waitFor(find.text(_saved));
      expect(files.calls, ['writeFile']);
      expect(decodeDataFile(files.files[_place]!).recipes, hasLength(1));
      await app.tapText('OK');
      // On the tab the page was opened from.
      expect(
        find.text('With a file, for example for a new phone'),
        findsOneWidget,
      );
      // Only once.
      await app.restart();
      expect(find.byType(SaveFilePage), findsNothing);
    });

    testWidgets('says if the file could not be written after that either', (
      tester,
    ) async {
      final (app, files) = await open(tester);
      files.leftOver = {'place': _place, 'isNew': true};
      files.errors['writeFile'] = PlatformException(
        code: 'failed',
        details: {'isLeft': true, 'isOldLost': false},
      );
      await app.restart();
      await app.waitFor(find.text('$_notSaved $_notWhole'));
      expect(find.text(_saved), findsNothing);
    });
  });

  group('getting', () {
    testWidgets('goes on after Android closed the app behind the window', (
      tester,
    ) async {
      final (app, files) = await withFile(tester);
      files.leftOver = {'place': _place, 'isNew': false};
      await app.restart();
      await app.waitFor(find.text(_question));
      expect(await app.rows(), isEmpty);
      await app.tapText('Add it');
      expect(find.text('New: 1 recipe and 1 own food.'), findsOneWidget);
    });

    testWidgets('what is no file of ours changes nothing', (tester) async {
      final (app, files) = await withFile(tester);
      await app.openPage();
      final good = files.files[_place]!;
      final newer = jsonDecode(utf8.decode(good)) as Map<String, Object?>;
      newer['version'] = 99;
      const damaged = 'We can’t read this file';
      for (final (name, bytes, heading) in [
        ('empty', Uint8List(0), damaged),
        ('cut off', good.sublist(0, good.length - 20), damaged),
        ('a picture', Uint8List.fromList([137, 80, 78, 71, 0]), damaged),
        ('huge', Uint8List(mostBytes + 1), damaged),
        (
          'newer',
          utf8.encode(jsonEncode(newer)),
          'This file needs a newer Macromamba',
        ),
      ]) {
        files.files[_place] = bytes;
        await app.tapAndWait('Get data from a file', heading);
        expect(
          find.text('Nothing on your phone was changed.'),
          findsOne,
          reason: name,
        );
        expect(find.text('Add it'), findsNothing);
        expect(await app.rows(), isEmpty);
        await app.tapText('OK');
        expect(find.byType(SaveFilePage), findsOneWidget);
      }
      files.files[_place] = good;
      await app.tapAndWait('Get data from a file', _question);
    });

    testWidgets('a file that does not open can be tried again', (tester) async {
      final (app, files) = await withFile(tester);
      await app.openPage();
      files.errors['readFile'] = PlatformException(code: 'failed');
      await app.tapAndWait('Get data from a file', 'We can’t open this file');
      files.errors.clear();
      await app.tapAndWait('Try again', _question);
      expect(files.calls, ['pickFile', 'readFile', 'readFile']);
    });

    testWidgets('what can’t be stored leaves nothing behind and can be tried '
        'again', (tester) async {
      final (app, _) = await withFile(tester);
      await app.openPage();
      await app.tapAndWait('Get data from a file', _question);
      app.store.problem = StoreProblem.diskFull;
      await app.tapText('Add it');
      expect(find.text(_question), findsOneWidget);
      expect(find.text('Done'), findsNothing);
      expect(await app.rows(), isEmpty);
      app.store.problem = null;
      await app.tapText('Add it');
      expect(find.text('Done'), findsOneWidget);
    });

    testWidgets('nobody leaves while it is stored', (tester) async {
      final (app, _) = await withFile(tester);
      await app.openPage();
      await app.tapAndWait('Get data from a file', _question);
      final writes = app.store.writes;
      app.store.slowly = Completer();
      await tester.tap(find.text('Add it'));
      await tester.tap(find.text('Add it'));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(FromFilePage), findsOneWidget);
      app.store.slowly!.complete();
      app.store.slowly = null;
      await app.waitFor(find.text('Done'));
      expect(app.store.writes, writes + 1);
    });

    testWidgets('names from a file are only ever shown', (tester) async {
      final (app, files) = await withFile(tester);
      final json = jsonDecode(utf8.decode(files.files[_place]!)) as Map;
      const name = '<b>{count}</b> %1 https://example.com \u{1F40D}';
      ((json['recipes'] as List).single as Map)['name'] = name;
      files.files[_place] = utf8.encode(jsonEncode(json));
      await app.openPage();
      await app.tapAndWait('Get data from a file', _question);
      await app.tapText('Add it');
      await app.tapText('Show my recipes');
      expect(find.text(name), findsOneWidget);
    });
  });

  test('the day of a file in each language', () {
    final day = DateTime(2026, 12, 27);
    String text(String language) => lookupAppTexts(Locale(language)).day(day);
    expect(text('en'), '27 December 2026');
    expect(text('de'), '27. Dezember 2026');
    expect(text('pl'), '27 grudnia 2026');
  });

  test('how many there are in each language', () {
    String text(String language, int recipes, int foods) {
      final texts = lookupAppTexts(Locale(language));
      return texts.bothOf(
        texts.recipeCount(recipes),
        texts.ownFoodCount(foods),
      );
    }

    expect(text('en', 1, 2), '1 recipe and 2 own foods');
    expect(text('de', 1, 1), '1 Rezept und 1 eigenes Lebensmittel');
    expect(text('de', 1200, 2), '1.200 Rezepte und 2 eigene Lebensmittel');
    expect(text('pl', 2, 5), '2 przepisy i 5 własnych produktów');
    expect(text('pl', 22, 1), '22 przepisy i 1 własny produkt');
  });
}
