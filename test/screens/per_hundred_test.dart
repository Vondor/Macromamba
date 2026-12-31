// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/per_question_page.dart';
import 'package:macromamba/screens/scan_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'gym_harness.dart';
import 'receive_harness.dart';
import 'scan_harness.dart';
import 'send_harness.dart';

const _bar = '2900000000025';
const _old = '2900000000032';

/// Whether a package is for 100 g or for 100 ml is said on every page that has
/// its values, and asked where nobody has said it (Q-011).
void main() {
  setUpAll(loadFont);

  /// A drink, a bar, a package from before the app stored which it is, and own
  /// foods with and without a package. [then] gets them.
  Future<void> fill(
    CookingTester app, {
    Future<void> Function(List<Food> all)? then,
  }) => app.tester.runAsync(() async {
    final products = ProductStore(app.store.real);
    final foods = OwnFoodStore(app.store.real);
    Nutrients values(double calories) => Nutrients({
      Nutrient.calories: Amount.known(calories),
      Nutrient.protein: Amount.known(calories / 25),
    });
    final all = <Food>[
      await products.keep(
        oatBarcode,
        'Oat drink',
        values(45),
        isPer100Millilitres: true,
      ),
      await products.keep(
        _bar,
        'Oat bar',
        values(400),
        isPer100Millilitres: false,
      ),
      await products.keep(_old, 'Oat old', ofCalories(300)),
      await foods.add('Oat juice', values(50), isPer100Millilitres: true),
      await foods.add('Oat bread', values(250)),
      await foods.add('Oat mine', values(260), barcode: '2900000000049'),
    ];
    await then?.call(all);
  });

  const calories = {
    'Oat drink': '45 kcal per 100 ml',
    'Oat bar': '400 kcal per 100 g',
    'Oat old': '300 kcal per 100 g or 100 ml',
    'Oat juice': '50 kcal per 100 ml',
    'Oat bread': '250 kcal per 100 g',
    'Oat mine': '260 kcal per 100 g or 100 ml',
  };

  /// The same in the gym view, protein first.
  const gym = {
    'Oat drink': '1.8 g protein, 45 kcal per 100 ml',
    'Oat bar': '16.0 g protein, 400 kcal per 100 g',
    'Oat old': 'Protein unknown, 300 kcal per 100 g or 100 ml',
    'Oat juice': '2.0 g protein, 50 kcal per 100 ml',
    'Oat bread': '10.0 g protein, 250 kcal per 100 g',
    'Oat mine': '10.4 g protein, 260 kcal per 100 g or 100 ml',
  };

  Future<ScanTester> open(WidgetTester tester, {bool isGym = false}) async {
    final app = ScanTester(tester);
    await app.start();
    await fill(app);
    await setGym(app, isGym);
    await app.restart();
    return app;
  }

  Finder text(String what) => find.byWidgetPredicate(
    (it) =>
        it is RichText &&
        it.text.toPlainText().replaceAll(RegExp('[\u00a0\u202f]'), ' ') == what,
  );

  for (final (view, values) in [('simple', calories), ('gym', gym)]) {
    testWidgets('in the search, among the foods and beside the amount, $view', (
      tester,
    ) async {
      final app = await open(tester, isGym: view == 'gym');
      await app.tapText('More');
      await app.tapText('My foods');
      for (final it in values.values) {
        expect(
          tester
              .widgetList<RichText>(find.byType(RichText))
              .map((it) => it.text.toPlainText().replaceAll('\u00a0', ' '))
              .where((shown) => shown == it || shown.startsWith('$it,')),
          hasLength(1),
          reason: it,
        );
      }
      await app.systemBack();
      await app.tapText('Cook');
      for (final MapEntry(key: name, value: per) in values.entries) {
        await app.tapLabel('Search for a food');
        await app.type(name);
        expect(text(per), findsOneWidget, reason: name);
        await app.tap(find.text(name).last);
        expect(find.byType(AmountPage), findsOneWidget);
        expect(text(per), findsOneWidget, reason: name);
        await app.systemBack();
        await app.systemBack();
      }
    });

    testWidgets('among the foods somebody has sent, $view', (tester) async {
      final file = await sentBy(
        tester,
        (it) => fill(
          it,
          then: (all) async {
            for (final (i, name) in values.keys.indexed) {
              await it.fillWith('With $name', all[i]);
            }
          },
        ),
        names: [for (final name in values.keys) 'With $name'],
      );
      final files = PhoneFiles(tester);
      final app = CookingTester(tester);
      await app.start(size: const Size(390, 3000));
      await setGym(app, view == 'gym');
      await app.restart(size: const Size(390, 3000));
      await app.openFile(files, file, 'Someone sent you');
      final shown = app.texts.join('\n').replaceAll('\u00a0', ' ');
      for (final MapEntry(key: name, value: per) in values.entries) {
        expect(
          shown,
          contains(RegExp('${RegExp.escape(per)}(,|\n|\$)')),
          reason: name,
        );
      }
    });
  }

  testWidgets('on the page about a food', (tester) async {
    final app = await open(tester);
    for (final (name, title, note) in [
      ('Oat drink', '100 ml have', 'counts 100 ml as 100 g'),
      ('Oat bar', '100 g have', null),
      ('Oat old', '100 g or 100 ml have', 'counts 100 ml as 100 g'),
      ('Oat juice', '100 ml have', 'counts 100 ml as 100 g'),
      ('Oat bread', '100 g have', null),
      ('Oat mine', '100 g or 100 ml have', 'counts 100 ml as 100 g'),
    ]) {
      await app.tapLabel('Search for a food');
      await app.choose(name);
      await app.tapLabel('Where the values come from');
      expect(find.text(title), findsOneWidget, reason: name);
      expect(
        find.textContaining('100 ml'),
        note == null ? findsNothing : findsWidgets,
        reason: name,
      );
      if (note != null) expect(find.textContaining(note), findsOneWidget);
      await app.systemBack();
      await app.systemBack();
      await app.systemBack();
    }
  });

  testWidgets('on the page about a food, gym: the protein leads', (
    tester,
  ) async {
    final app = await open(tester, isGym: true);
    for (final (name, says) in [
      ('Oat drink', '100 ml have 1.8 g protein, 45 kcal'),
      ('Oat bar', '100 g have 16.0 g protein, 400 kcal'),
      ('Oat old', '100 g or 100 ml have protein unknown, 300 kcal'),
      ('Oat juice', '100 ml have 2.0 g protein, 50 kcal'),
      ('Oat mine', '100 g or 100 ml have 10.4 g protein, 260 kcal'),
    ]) {
      await app.tapLabel('Search for a food');
      await app.choose(name);
      await app.tapLabel('Where the values come from');
      expect(
        find.bySemanticsLabel(RegExp('^${says.replaceAll(' ', r'\s')}\$')),
        findsOneWidget,
        reason: name,
      );
      await app.systemBack();
      await app.systemBack();
      await app.systemBack();
    }
  });

  testWidgets('a package from before is asked about when it is scanned again, '
      'and only until it is said', (tester) async {
    final app = await open(tester);
    Future<void> scanOld() async {
      await app.tapText('Scan a package');
      await app.scan(_old);
    }

    await scanOld();
    expect(find.byType(PerQuestionPage), findsOneWidget);
    expect(find.text('Oat old'), findsOneWidget);
    // Not knowing it is no obstacle, and nothing is written.
    final writes = app.store.writes;
    await app.tapText('I don’t know');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(text(calories['Oat old']!), findsOneWidget);
    expect(app.store.writes, writes);
    await app.systemBack();
    if (find.byType(ScanPage).evaluate().isNotEmpty) await app.systemBack();

    await scanOld();
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('per 100 ml');
    expect(find.byType(PerQuestionPage), findsOneWidget);
    app.store.problem = null;
    await app.tapText('per 100 ml');
    expect(find.byType(AmountPage), findsOneWidget);
    // Only the word is another one: nothing is converted.
    expect(text('300 kcal per 100 ml'), findsOneWidget);
    await app.systemBack();
    if (find.byType(ScanPage).evaluate().isNotEmpty) await app.systemBack();

    await scanOld();
    expect(find.byType(AmountPage), findsOneWidget);
    expect(text('300 kcal per 100 ml'), findsOneWidget);
    expect(app.list.asked, isEmpty);
    final row = (await app.rows('product'))
        .singleWhere((it) => it['barcode'] == _old);
    expect(row['values_per'], 'ml');
    expect(row['nutrients'], '{"ENERCC":300.0}');
  });

  testWidgets('what the list says is kept', (tester) async {
    for (final (per, says) in [
      ('100ml', '45 kcal per 100 ml'),
      ('100g', '45 kcal per 100 g'),
    ]) {
      final app = ScanTester(tester)
        ..knows(
          found(
            name: 'Oat drink',
            sets: [
              inputSet(nutrients({'energy-kcal': 45}), per: per),
            ],
          ),
        );
      await app.start();
      await app.tapText('Scan a package');
      await app.scan(oatBarcode);
      await app.tapText('Yes, that’s right');
      expect(text(says), findsOneWidget);
      await app.restart();
      await app.tapLabel('Search for a food');
      await app.type('oat dr');
      expect(text(says), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('somebody who types a package in can say it, and correct it '
      'later without a question about recipes', (tester) async {
    final app = await open(tester);
    await app.tapText('More');
    await app.tapText('My foods');
    await app.tapText('Oat mine');
    expect(find.text('What does it say on the package?'), findsOneWidget);
    AppChip chip(String text) =>
        tester.widget(find.widgetWithText(AppChip, text));
    expect(chip('per 100 g').isSelected, isFalse);
    expect(chip('per 100 ml').isSelected, isFalse);
    await app.tapText('per 100 ml');
    expect(find.text('What does it say on the package?'), findsNothing);
    expect(chip('per 100 ml').isSelected, isTrue);
    expect(find.text('From the package, per 100 ml'), findsOneWidget);
    expect(find.text('The app counts 100 ml as 100 g.'), findsOneWidget);
    // It is a change: leaving asks.
    await app.systemBack();
    expect(find.text('Go on typing'), findsOneWidget);
    await app.tapText('Go on typing');
    await app.tapText('Save');
    expect(find.textContaining('260 kcal per 100 ml'), findsOneWidget);
    await app.tapText('Oat mine');
    await app.tapText('per 100 g');
    await app.tapText('Save');
    expect(find.textContaining('260 kcal per 100 g'), findsOneWidget);
    final row = (await app.rows('food'))
        .singleWhere((it) => it['name'] == 'Oat mine');
    expect(row['values_per'], 'g');
    expect(row['nutrients'], startsWith('{"ENERCC":260.0,'));
  });

  testWidgets('a basic food has no package, so nothing is asked', (
    tester,
  ) async {
    final app = await open(tester);
    await app.tapLabel('Search for a food');
    await app.choose('Onion');
    await app.tapLabel('Where the values come from');
    await app.tapText('Copy and change');
    expect(find.byType(AppField), findsWidgets);
    expect(find.text('per 100 ml'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    for (final size in [1.0, 2.0]) {
      for (final (language, isGym) in [
        for (final it in ['de', 'en', 'pl']) ...[(it, false), (it, true)],
      ]) {
        final name =
            '$language-${brightness.name}-${(size * 100).round()}'
            '${isGym ? '-gym' : ''}';
        testWidgets('all pages fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: size);
          final app = ScanTester(tester);
          // Not all rows are built, so it is searched for.
          Future<void> tapFood(String name) async {
            await app.type(name);
            await app.tap(find.text(name).last);
          }

          await app.start(size: smallScreen, text: size, language: language);
          await fill(app);
          await setGym(app, isGym);
          await app.restart(size: smallScreen, text: size, language: language);

          await app.tapText(texts.scanPackage);
          await app.scan(_old);
          await check('01-question');
          app.store.problem = StoreProblem.diskFull;
          await app.tapText(texts.perHundredMillilitresChoice);
          await check('02-not-saved');
          app.store.problem = null;
          await app.tapText(texts.dontKnow);
          await check('03-amount-either');
          await app.tapLabel(texts.whereFrom);
          await check('04-info-either');
          await app.systemBack();
          await app.systemBack();
          if (find.byType(ScanPage).evaluate().isNotEmpty) {
            await app.systemBack();
          }
          await app.tapLabel(texts.searchLabel);
          await app.type('oat');
          await check('05-search');
          await tapFood('Oat drink');
          await check('06-amount');
          await app.tapLabel(texts.whereFrom);
          await check('07-info');
          await app.systemBack();
          await app.systemBack();
          await app.systemBack();
          await app.tapText(texts.tabMore);
          await app.tapText(texts.myFoods);
          await check('08-my-foods');
          await tapFood('Oat mine');
          await check('09-form-either');
          await app.tapText(texts.perHundredMillilitresChoice);
          await check('10-form-millilitres');
        });
      }
    }
  }
}
