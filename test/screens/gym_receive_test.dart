// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';

import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'gym_harness.dart';
import 'receive_harness.dart';
import 'send_harness.dart';

/// A folder with a recipe that knows its protein in part, and two that know none,
/// with two foods of the sender's own and a package. [isWhole]: one of them is in
/// no folder, and it is the file to take along.
Future<Uint8List> _folder(WidgetTester tester, {bool isWhole = false}) =>
    sentBy(
      tester,
      (it) => tester.runAsync(() async {
        final db = it.store.real;
        final own = OwnFoodStore(db);
        await it.fillWith('Bowl', await own.add('Quark, mine', example.skyr));
        await it.fillWith('Stew', await own.add('Spice mix', ofCalories(300)));
        await it.fillWith(
          'Snack',
          await ProductStore(db).keep(
            '2900000000018',
            'Oat bar',
            Nutrients({
              Nutrient.calories: Amount.known(400),
              Nutrient.protein: Amount.known(20),
            }),
            isPer100Millilitres: false,
          ),
          finished: 180,
        );
        final all = await RecipeStore(db).readAll();
        await FolderStore(db).make(
          'Lunches',
          recipes: [
            for (final it in all)
              if (!isWhole || it.name != 'Snack') it.id,
          ],
        );
      }),
      folder: 'Lunches',
      isWhole: isWhole,
    );

/// The word for it in any form, in small letters.
String _protein(String language) => switch (language) {
  'de' => 'eiweiß',
  'pl' => 'białk',
  _ => 'protein',
};

extension on CookingTester {
  /// What a screen reader says, in its order.
  List<String> get spoken => [
    for (final it in tester.semantics.simulatedAccessibilityTraversal())
      if (it.label.isNotEmpty)
        it.label.replaceAll('\u00a0', ' ').replaceAll('\n', ' '),
  ];
}

/// The [chili] with this much [protein] in all foods but the first, which says
/// nothing about it. Without [protein] none of them does.
Uint8List _withProtein(Uint8List chili, double? protein) =>
    changed(chili, (it) {
      final recipe = (it['recipes'] as List).single as Map;
      // Another one than the chili itself.
      recipe['id'] = 'd' * 32;
      recipe['finished_weight_g'] = 1450;
      final all = [
        for (final it in recipe['ingredients'] as List)
          (it as Map)['nutrients'] as Map,
      ];
      for (final (i, it) in all.indexed) {
        expect(it.remove(Nutrient.protein.code), isNotNull);
        if (i > 0 && protein != null) it[Nutrient.protein.code] = protein;
      }
    });

void main() {
  setUpAll(loadFont);

  Future<(CookingTester, PhoneFiles)> open(
    WidgetTester tester, {
    bool isGym = true,
    String language = 'en',
    Size size = pictureScreen,
    double text = 1,
  }) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start(openFoods: kitchenFoods);
    await setGym(app, isGym);
    await app.restart(
      openFoods: kitchenFoods,
      language: language,
      size: size,
      text: text,
    );
    return (app, files);
  }

  testWidgets(
    'one recipe: protein leads, shown and spoken, and the amounts are '
    'in grams',
    (tester) async {
      final (app, files) = await open(tester);
      await app.openFile(
        files,
        await app.chiliFile(hasForeign: true),
        'Someone sent you',
      );
      expect(
        app.texts,
        containsAllInOrder([
          'Chili con carne',
          'One portion has',
          '36 g',
          'protein',
          '628',
          'kcal',
          '6 ingredients, 4 portions',
          'Beef from the farm',
          '100 g protein, 1,060 kcal',
          '500 g',
          'Onion',
          '2 g protein, 48 kcal',
          '160 g',
        ]),
      );
      expect(
        app.spoken,
        containsAllInOrder([
          'One portion has 36 g protein, 628 kcal',
          'Onion 2 g protein, 48 kcal 160 g',
          'Foods that come along',
          'Beef from the farm 20.0 g protein, 212 kcal per 100 g, '
              'values from the sender new',
        ]),
      );
    },
  );

  testWidgets('protein that is unknown, or known in part, is never zero', (
    tester,
  ) async {
    final (app, files) = await open(tester);
    final chili = await app.chiliFile();
    await app.openFile(files, _withProtein(chili, null), 'Someone sent you');
    expect(
      app.texts,
      containsAllInOrder([
        'One portion has',
        'Protein unknown',
        '628',
        'kcal',
        'Minced beef',
        'Protein unknown, 1,060 kcal',
      ]),
    );
    expect(app.texts.join('\n'), isNot(contains('g protein')));
    expect(app.spoken, contains('One portion has protein unknown, 628 kcal'));
    await app.systemBack();

    await app.openFile(files, _withProtein(chili, 1), 'Someone sent you');
    expect(
      app.texts,
      containsAllInOrder([
        'At least 2 g protein',
        '628',
        'Minced beef',
        'Protein unknown, 1,060 kcal',
        'Kidney beans',
        '3 g protein, 268 kcal',
      ]),
    );
    expect(
      app.spoken,
      contains('One portion has at least 2 g protein, 628 kcal'),
    );
  });

  testWidgets('several recipes and the foods that come along', (tester) async {
    final (app, files) = await open(tester);
    await app.openFile(files, await _folder(tester), 'Someone sent you');
    expect(
      app.spoken,
      containsAllInOrder([
        'Bowl at least 11 g protein, 73 kcal per portion new',
        'Snack at least 20 g protein, 410 kcal per portion new',
        'Stew Protein unknown, 310 kcal per portion new',
        'Foods that come along',
        'Quark, mine 11.0 g protein, 63 kcal per 100 g, '
            'values from the sender new',
        'Spice mix Protein unknown, 300 kcal per 100 g, '
            'values from the sender new',
        'Oat bar 20.0 g protein, 400 kcal per 100 g, '
            'from Open Food Facts new',
      ]),
    );
    await app.tapText('Snack');
    expect(
      app.spoken,
      containsAllInOrder([
        'One portion has at least 20 g protein, 410 kcal',
        'Oat bar 20 g protein, 400 kcal 100 g',
      ]),
    );
    expect(
      app.texts.join('\n'),
      contains('at least 11.1 g protein, 228 kcal per 100 g'),
      reason: 'the finished weight',
    );
    await app.systemBack();
    await app.systemBack();

    await app.openFile(files, await _folder(tester, isWhole: true), 'Bowl');
    expect(
      app.texts,
      containsAll([
        'In Lunches, at least 11 g protein, 73 kcal per portion',
        'In Lunches, protein unknown, 310 kcal per portion',
      ]),
    );
  });

  for (final language in ['en', 'de', 'pl']) {
    testWidgets('the simple view says nothing of protein, $language', (
      tester,
    ) async {
      final texts = lookupAppTexts(Locale(language));
      final (app, files) = await open(tester, isGym: false, language: language);
      Future<void> check(String calories) async {
        final all = [...app.texts, ...app.spoken].join('\n');
        expect(all, contains(calories));
        expect(all.toLowerCase(), isNot(contains(_protein(language))));
      }

      await app.openFile(
        files,
        await app.chiliFile(hasForeign: true),
        texts.someoneSent,
      );
      await check(texts.caloriesPerPortion('628 kcal'));
      await app.systemBack();
      await app.openFile(files, await _folder(tester), texts.someoneSent);
      await check(texts.caloriesPerPortion('410 kcal'));
      await app.tapText('Snack');
      await check(texts.caloriesPerPortion('410 kcal'));
    });
  }

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets('the gym view fits 320 x 640, '
            '$language-${brightness.name}-${(text * 100).round()}', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          final (app, files) = await open(
            tester,
            language: language,
            size: smallScreen,
            text: text,
          );
          final chili = await app.chiliFile(hasForeign: true);
          for (final (page, bytes) in [
            ('one', chili),
            ('unknown', _withProtein(chili, null)),
            ('at least', _withProtein(chili, 1)),
          ]) {
            await app.openFile(files, bytes, texts.someoneSent);
            await expectPageFits(tester, page, text: text);
            expect(
              app.texts.join('\n').toLowerCase(),
              contains(_protein(language)),
            );
            await app.systemBack();
          }
          await app.openFile(files, await _folder(tester), texts.someoneSent);
          await expectPageFits(tester, 'several', text: text);
          await tester.scrollUntilVisible(
            find.text('Snack'),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await app.tapText('Snack');
          await expectPageFits(tester, 'inside', text: text);
          await app.systemBack();
          await app.systemBack();
          await app.openFile(
            files,
            await _folder(tester, isWhole: true),
            texts.addText,
          );
          await expectPageFits(tester, 'whole', text: text);
        });
      }
    }
  }
}
