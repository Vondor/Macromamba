// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/start_page.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';
import 'package:macromamba/domain/units.dart';
import 'package:macromamba/l10n/target_texts.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'target_harness.dart';

/// Weight and height of somebody's body in pounds, feet and inches, on the
/// pages about a target (steps M3.8 and M5.6). What is stored is metric.
void main() {
  setUpAll(loadFont);

  Future<CookingTester> open(
    WidgetTester tester, {
    Units units = Units.us,
    String language = 'en',
    Size size = pictureScreen,
    double text = 1,
  }) async {
    final app = CookingTester(tester)..now = () => DateTime(2026, 12, 31, 13);
    await app.start();
    await tester.runAsync(
      () => app.store.real.writeSetting(SettingKey.units, units.name),
    );
    await app.restart(size: size, text: text, language: language);
    return app;
  }

  /// As in the settings, but while another page is open.
  Future<void> change(CookingTester app, Units units) async {
    unawaited(
      app.tester
          .widget<StartPage>(find.byType(StartPage, skipOffstage: false))
          .settings
          .setUnits(units),
    );
    await app.finish();
  }

  String fieldText(CookingTester app, int index) =>
      app.tester.widget<TextField>(app.field(index)).controller!.text;

  /// The page "About you" with 34 years, or 30 for somebody who trains.
  Future<void> aboutYou(
    CookingTester app, {
    required String feet,
    required String inches,
    bool isWoman = false,
  }) async {
    final texts = app.texts;
    await app.type(isWoman ? '34' : '30', into: app.field(0));
    await app.type(feet, into: app.field(1));
    await app.type(inches, into: app.field(2));
    await app.tapText(isWoman ? texts.formulaWomen : texts.formulaMen);
    if (isWoman) await app.tapText(texts.no);
    await app.tapText(texts.daySitting);
    await app.tapText(isWoman ? texts.trainingNone : '3');
  }

  testWidgets('143 lb and 5 ft 6 in are stored in kg and cm and come back', (
    tester,
  ) async {
    final app = await open(tester);
    await app.openTarget();
    await app.next();
    await aboutYou(app, feet: '5', inches: '6', isWoman: true);
    await app.next();
    await app.type('143', into: app.field(0));
    await app.show();
    expect(
      find.bySemanticsLabel(RegExp('^For 143.pounds, about 1,900 kcal a day')),
      findsOneWidget,
    );
    await app.tapText('Take it');
    final body = (await app.rows('body_data')).single;
    expect(body['height_cm'], 167.64);
    expect(body['wanted_weight_kg'], closeTo(143 * 0.45359237, 0.0005));

    await app.restart();
    await app.openTarget();
    await app.next();
    expect([for (var i = 0; i < 3; i++) fieldText(app, i)], ['34', '5', '6']);
    await app.tapText('No');
    await app.next();
    expect(fieldText(app, 0), '143');
    await app.show();
    await app.tapText('Take it');
    final again = (await app.rows('body_data')).single;
    for (final key in ['height_cm', 'wanted_weight_kg']) {
      expect(again[key], body[key], reason: key);
    }
  });

  testWidgets('opened and saved in US units, 65 kg and 168 cm stay as they '
      'are, and so does the target', (tester) async {
    final app = await open(tester, units: Units.metric);
    await app.woman();
    await app.tapText('Take it');
    final (body, target) = (
      (await app.rows('body_data')).single,
      (await app.rows('target')).single,
    );
    await change(app, Units.us);
    await app.tapText('My target');
    await app.next();
    expect([fieldText(app, 1), fieldText(app, 2)], ['5', '6']);
    // Another number and back again is the same as nothing.
    await app.type('7', into: app.field(2));
    await app.type('6', into: app.field(2));
    await app.tapText('No');
    await app.next();
    expect(fieldText(app, 0), '143.3');
    await app.show();
    expect(find.text('For 143.3\u00a0lb, about'), findsOneWidget);
    await app.tapText('Take it');
    final again = (await app.rows('body_data')).single;
    expect((again['height_cm'], again['wanted_weight_kg']), (168, 65));
    expect(again['age'], body['age']);
    expect((await app.rows('target')).single['kcal_min'], target['kcal_min']);
  });

  testWidgets('plus and minus go in whole pounds', (tester) async {
    final app = await open(tester, units: Units.metric);
    await app.woman();
    await app.systemBack();
    await change(app, Units.us);
    expect(fieldText(app, 0), '143.3');
    final more = find.bySemanticsLabel('Weight you want: more');
    final less = find.bySemanticsLabel('Weight you want: less');
    await app.tap(more);
    expect(fieldText(app, 0), '144');
    await app.tap(more);
    expect(fieldText(app, 0), '145');
    await app.tap(less);
    await app.tap(less);
    await app.tap(less);
    expect(fieldText(app, 0), '142');
  });

  testWidgets('limits are said in US units and are taken themselves', (
    tester,
  ) async {
    final app = await open(tester);
    await app.openTarget();
    await app.next();
    await aboutYou(app, feet: '4', inches: '3', isWoman: true);
    await app.next();
    expect(
      find.text(
        'Is that right? We calculate for 4\u00a0ft\u00a04\u00a0in to '
        '7\u00a0ft\u00a06\u00a0in.',
      ),
      findsOneWidget,
    );
    await app.type('7', into: app.field(1));
    await app.type('6', into: app.field(2));
    await app.next();
    expect(find.text('What weight do you want to have?'), findsOneWidget);
    await app.systemBack();
    await app.type('5', into: app.field(1));
    await app.next();
    for (final (typed, isTaken) in [
      ('66', false),
      ('662', false),
      ('661', true),
    ]) {
      await app.type(typed, into: app.field(0));
      await app.show();
      expect(
        find.text('Is that right? We calculate for 67 to 661\u00a0lb.'),
        isTaken ? findsNothing : findsOneWidget,
        reason: typed,
      );
    }
  });

  testWidgets('a weight that is too low leads to one in pounds that works', (
    tester,
  ) async {
    final app = await open(tester);
    await app.openTarget();
    await app.next();
    await aboutYou(app, feet: '5', inches: '6', isWoman: true);
    await app.next();
    await app.type('99', into: app.field(0));
    await app.show();
    // BMI 18.5 at 167.64 cm: 51.99 kg or 114.6 lb.
    expect(
      find.text(
        '99\u00a0lb is below the normal range for your height of '
        '5\u00a0ft\u00a06\u00a0in. We can calculate from 115\u00a0lb up.',
      ),
      findsOneWidget,
    );
    await app.tapText('Calculate for 115\u00a0lb');
    expect(find.text('For 115\u00a0lb, about'), findsOneWidget);
    await app.systemBack();
    expect(fieldText(app, 0), '115');
  });

  testWidgets('today’s weight may be the slim one, and protein stays in grams '
      'per kg', (tester) async {
    final app = await open(tester);
    await app.openTarget();
    await app.tapText('Build muscle');
    await app.next();
    await aboutYou(app, feet: '6', inches: '');
    await app.next();
    // 80.29 kg.
    await app.type('177', into: app.field(0));
    expect(
      find.text('same as today, because you’re already slim'),
      findsOneWidget,
    );
    expect(find.text('177\u00a0lb'), findsOneWidget);
    await app.tapText('Change it');
    await app.type('178', into: app.field(1));
    await app.show();
    expect(
      find.text('At most 177\u00a0lb, your weight today.'),
      findsOneWidget,
    );
    await app.type('177', into: app.field(1));
    await app.show();
    expect(find.text('128–176'), findsOneWidget);
    expect(
      find.textContaining('80\u00a0kg\u00a0/\u00a0177\u00a0lb'),
      findsOneWidget,
    );
  });

  testWidgets('our slim weight and the limit for the height', (tester) async {
    final app = await open(tester);
    await app.openTarget();
    await app.tapText('Lose fat, keep muscle');
    await app.next();
    await aboutYou(app, feet: '6', inches: '0');
    await app.next();
    await app.type('243', into: app.field(0));
    await app.type('200', into: app.field(1));
    // BMI 25 at 182.88 cm: 84 kg.
    expect(find.text('185\u00a0lb'), findsOneWidget);
    await app.show();
    expect(
      find.textContaining('84\u00a0kg\u00a0/\u00a0185\u00a0lb slim weight'),
      findsOneWidget,
    );
    await app.systemBack();
    await app.tapText('Change it');
    await app.type('240', into: app.field(2));
    await app.show();
    final limit = find.textContaining(RegExp(r'^At most \d+.lb for your'));
    expect(limit, findsOneWidget);
    final most = RegExp(r'\d+').stringMatch(tester.widget<Text>(limit).data!)!;
    await app.type(most, into: app.field(2));
    await app.show();
    expect(find.textContaining('At most'), findsNothing);
  });

  testWidgets('other units while a page is open show the same body', (
    tester,
  ) async {
    final app = await open(tester);
    await app.openTarget();
    await app.tapText('Lose fat, keep muscle');
    await app.next();
    await app.type('5', into: app.field(1));
    await app.type('10.5', into: app.field(2));
    await change(app, Units.metric);
    expect(fieldText(app, 1), '179.07');
    await change(app, Units.us);
    expect([fieldText(app, 1), fieldText(app, 2)], ['5', '10.5']);
    // What can't be read is gone with its field, and asked for again.
    await app.type('5x', into: app.field(1));
    await change(app, Units.metric);
    await app.next();
    expect(find.textContaining('Please fill in: age, height'), findsOneWidget);
    await app.aboutYou(age: '30', height: '182', training: '3');
    await app.next();
    await app.type('95', into: app.field(0));
    await app.type('80', into: app.field(1));
    await change(app, Units.us);
    expect([fieldText(app, 0), fieldText(app, 1)], ['209.44', '176.37']);
    await change(app, Units.metric);
    expect([fieldText(app, 0), fieldText(app, 1)], ['95', '80']);
    await app.show();
    await app.tapText('Take it');
    final body = (await app.rows('body_data')).single;
    expect(
      (body['height_cm'], body['weight_kg'], body['wanted_weight_kg']),
      (182, 95, 80),
    );
  });

  testWidgets('what stands there for today is taken as the other weights', (
    tester,
  ) async {
    final app = await open(tester, units: Units.metric);
    await app.man('Lose fat, keep muscle', ['70.3', '100']);
    await app.show();
    final above = find.textContaining('more than you weigh today');
    expect(above, findsOneWidget);
    await change(app, Units.us);
    expect(above, findsNothing, reason: 'a refusal may name the other units');
    expect(fieldText(app, 0), '155');
    await app.type('155', into: app.field(1));
    await app.tapText('Change it');
    await app.type('155', into: app.field(2));
    await app.show();
    expect(
      find.textContaining('70\u00a0kg\u00a0/\u00a0155\u00a0lb slim weight'),
      findsOneWidget,
    );
    await app.tapText('Take it');
    final body = (await app.rows('body_data')).single;
    expect(body['weight_kg'], 70.3);

    // Back in kilograms the same target can be edited, and stays as it is.
    await change(app, Units.metric);
    await app.tapText('My target');
    await app.next();
    await app.next();
    expect(
      [for (var i = 0; i < 3; i++) fieldText(app, i)],
      ['70.3', '70.307', '70.307'],
    );
    await app.show();
    await app.tapText('Take it');
    expect((await app.rows('body_data')).single, {
      ...body,
      'changed_at': anything,
      'change_no': anything,
    });
  });

  for (final (language, weight) in [
    ('de', '82,6'),
    ('en', '82.6'),
    ('pl', '82,6'),
  ]) {
    testWidgets('today as slim weight is what was typed, $language', (
      tester,
    ) async {
      final app = await open(tester, units: Units.metric, language: language);
      await app.man(app.texts.goalLean, [weight, '90']);
      expect(find.text('$weight\u00a0kg'), findsOneWidget);
      expect(find.text('83\u00a0kg'), findsNothing);
      await app.type(weight, into: app.field(1));
      await app.tapText(app.texts.changeIt);
      expect(
        find.text(app.texts.slimSuggested('$weight\u00a0kg')),
        findsOneWidget,
      );
      await app.type('90', into: app.field(2));
      await app.show();
      expect(
        find.text(app.texts.slimAboveToday('$weight\u00a0kg')),
        findsOneWidget,
      );
      await app.type(weight, into: app.field(2));
      await app.show();
      expect(find.text(app.texts.takeIt), findsOneWidget);
    });
  }

  testWidgets('a range for a very slim person is not upside down', (
    tester,
  ) async {
    final app = await open(tester);
    await app.openTarget();
    await app.tapText('Build muscle');
    await app.next();
    await aboutYou(app, feet: '5', inches: '4');
    await app.next();
    await app.type('108', into: app.field(0));
    await app.tapText('Change it');
    await app.type('90', into: app.field(1));
    await app.show();
    expect(
      find.text('Is that right? We calculate for 108 to 108\u00a0lb.'),
      findsOneWidget,
    );
    await app.type('108', into: app.field(1));
    await app.show();
    expect(find.text('Take it'), findsOneWidget);
  });

  for (final (language, typed) in [('de', '143,5'), ('pl', '143,5')]) {
    testWidgets('a decimal comma, $language', (tester) async {
      final app = await open(tester, language: language);
      final texts = app.texts;
      await app.openTarget();
      await app.next();
      await aboutYou(app, feet: '5', inches: '6,5', isWoman: true);
      await app.next();
      await app.type(typed, into: app.field(0));
      await app.show();
      expect(find.textContaining('143,5\u00a0lb'), findsWidgets);
      await app.tapText(texts.takeIt);
      final body = (await app.rows('body_data')).single;
      expect(body['height_cm'], closeTo(66.5 * 2.54, 0.001));
      expect(body['wanted_weight_kg'], closeTo(143.5 * 0.45359237, 0.0005));
    });
  }

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets('a target in US units fits 320 x 640, '
            '$language-${brightness.name}-${(text * 100).round()}', (
          tester,
        ) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final app = await open(
            tester,
            language: language,
            size: smallScreen,
            text: text,
          );
          final texts = app.texts;
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          await app.openTarget();
          await app.next();
          await check('about you, empty');
          await aboutYou(app, feet: '3', inches: '11.5', isWoman: true);
          await app.next();
          await check('about you, refused');
          await app.type('5', into: app.field(1));
          await app.next();
          await app.type('99', into: app.field(0));
          await check('wish');
          await app.show();
          await check('too low');
          await app.tap(find.textContaining('\u00a0lb').last);
          await check('result');
          await app.systemBack();
          await app.systemBack();
          await app.systemBack();
          for (final goal in TargetGoal.values.skip(1)) {
            await app.tapText(texts.goalName(goal));
            await app.next();
            await aboutYou(app, feet: '6', inches: '0');
            await app.next();
            await app.type('243', into: app.field(0));
            if (goal == TargetGoal.lean) {
              await app.type('250', into: app.field(1));
              await app.show();
              await check('refused');
              await app.type('177', into: app.field(1));
            }
            await check('weights');
            await app.show();
            await check('result ${goal.name}');
            await app.systemBack();
            await app.tapText(texts.changeIt);
            await check('slim weight');
            await app.systemBack();
            await app.systemBack();
          }
        });
      }
    }
  }
}
