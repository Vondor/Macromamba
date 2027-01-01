// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart' show TextField;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/target_sources.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'target_harness.dart';
import 'week_harness.dart';

void main() {
  setUpAll(loadFont);

  Future<CookingTester> start(WidgetTester tester) async {
    final app = CookingTester(tester)..now = () => DateTime(2026, 12, 31, 13);
    await app.start();
    return app;
  }

  String fieldText(WidgetTester tester, int index) => tester
      .widget<TextField>(find.byType(TextField).at(index))
      .controller!
      .text;

  testWidgets('a new user is one tap away from it and takes a target', (
    tester,
  ) async {
    final app = await start(tester);
    await app.tapTab('My day');
    app.taps = 0;
    await app.tapText('My target');
    expect(app.taps, 1);
    expect(find.text('What do you want?'), findsOneWidget);
    await app.next();
    await app.aboutYou(
      age: '34',
      height: '168',
      isWoman: true,
      isPregnant: false,
    );
    await app.next();
    await app.type('65', into: app.field(0));
    await app.show();

    expect(find.text('1,900'), findsOneWidget);
    expect(
      find.bySemanticsLabel('For 65\u00a0kg, about 1,900 kcal a day'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Your body at rest uses about 1,370\u00a0kcal. '
        'Your day adds about 550\u00a0kcal.',
      ),
      findsOneWidget,
    );
    expect(await app.rows('target'), isEmpty, reason: 'nothing before "Take"');
    expect(await app.rows('body_data'), isEmpty);

    await app.tapText('Take it');
    expect(find.text('Nothing logged yet'), findsOneWidget);
    expect(find.textContaining('1,900\u00a0kcal a day'), findsOneWidget);
    final target = (await app.rows('target')).single;
    expect(target['valid_from'], '2026-12-31');
    expect((target['kcal_min'], target['kcal_max']), (1900, 1900));
    expect(target['protein_min_g'], isNull);
    final body = (await app.rows('body_data')).single;
    expect((body['age'], body['wanted_weight_kg']), (34, 65));
    expect(body['weight_kg'], isNull);
  });

  testWidgets('leaving on the way stores nothing', (tester) async {
    final app = await start(tester);
    await app.woman();
    for (var i = 0; i < 4; i++) {
      await app.systemBack();
    }
    await app.restart();
    await app.openTarget();
    await app.next();
    expect([fieldText(tester, 0), fieldText(tester, 1)], ['', '']);
    expect(await app.rows('target'), isEmpty);
    expect(await app.rows('body_data'), isEmpty);
  });

  testWidgets('nothing is picked before somebody does, and it says what is '
      'missing', (tester) async {
    final app = await start(tester);
    await app.openTarget();
    await app.next();
    await app.next();
    expect(
      find.text('Please fill in: age, height, formula, your day, training.'),
      findsOneWidget,
    );
    await app.aboutYou(age: '', height: '168');
    await app.next();
    expect(find.text('Please fill in: age.'), findsOneWidget);
    await app.type('34', into: app.field(0));
    await app.type('16', into: app.field(1));
    await app.next();
    expect(
      find.text('Is that right? We calculate for 130 to 230 cm.'),
      findsOneWidget,
    );
    expect(find.text('Type in my own number'), findsOneWidget);
  });

  for (final goal in [
    'Reach a weight',
    'Build muscle',
    'Lose fat, keep muscle',
  ]) {
    testWidgets('no number for 17 years or pregnancy: $goal', (tester) async {
      final app = await start(tester);
      await app.openTarget();
      await app.tapText(goal);
      await app.next();
      await app.aboutYou(
        age: '17',
        height: '168',
        isWoman: true,
        isPregnant: false,
      );
      await app.next();
      expect(
        find.text(
          'Our formula is made for adults. A doctor can help you better.',
        ),
        findsOneWidget,
      );
      await app.systemBack();
      await app.type('17.9', into: app.field(0));
      await app.next();
      expect(find.text('We don’t suggest a number here'), findsOneWidget);
      await app.systemBack();
      await app.type('34', into: app.field(0));
      await app.tapText('Yes');
      await app.next();
      expect(find.textContaining('midwife'), findsOneWidget);
      // Neither the way back nor the other formula leads past it.
      await app.systemBack();
      await app.next();
      expect(find.textContaining('midwife'), findsOneWidget);
      await app.systemBack();
      await app.tapText('Men');
      await app.next();
      expect(find.textContaining('midwife'), findsOneWidget);
      await app.tapText('Type in my own number');
      await app.type('2000', into: app.field(0));
      await app.tapText('Save');
      expect((await app.rows('target')).single['kcal_min'], 2000);
      expect(await app.rows('body_data'), isEmpty);
    });
  }

  testWidgets('the answer about pregnancy is nowhere in the store', (
    tester,
  ) async {
    final app = await start(tester);
    await app.woman();
    await app.tapText('Take it');
    final tables = (await tester.runAsync(
      () => app.store.real.select(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      ),
    ))!;
    for (final table in tables) {
      for (final row in await app.rows(table['name']! as String)) {
        expect(
          '$row'.toLowerCase(),
          isNot(matches('pregnan|breastf|schwanger')),
        );
      }
    }
    await app.tapText('My target');
    await app.next();
    expect(fieldText(tester, 0), '34');
    await app.next();
    expect(
      find.text('Please fill in: pregnant or breastfeeding.'),
      findsOneWidget,
    );
  });

  testWidgets('a weight that is too low leads to one that works', (
    tester,
  ) async {
    final app = await start(tester);
    await app.woman(wanted: '45');
    expect(
      find.text(
        '45\u00a0kg is below the normal range for your height of 168 cm. '
        'We can calculate from 53\u00a0kg up.',
      ),
      findsOneWidget,
    );
    await app.tapText('Calculate for 53\u00a0kg');
    expect(find.text('For 53\u00a0kg, about'), findsOneWidget);
    await app.systemBack();
    expect(fieldText(tester, 0), '53');
  });

  testWidgets('losing fat: the field shows the weight that was taken', (
    tester,
  ) async {
    final app = await start(tester);
    await app.man('Lose fat, keep muscle', ['80', '50']);
    await app.show();
    expect(find.textContaining('We can calculate from 62'), findsOneWidget);
    await app.tapText('Calculate for 62\u00a0kg');
    await app.systemBack();
    expect(fieldText(tester, 1), '62');
  });

  testWidgets('no weight is offered that would be refused too', (tester) async {
    final app = await start(tester);
    // Today's weight is only just in the range, so that 62 is above it.
    await app.man('Lose fat, keep muscle', ['61.5', '50']);
    await app.show();
    expect(find.textContaining('below the normal range'), findsOneWidget);
    expect(find.textContaining('We can calculate from'), findsNothing);
    expect(find.textContaining('Calculate for'), findsNothing);
  });

  testWidgets('per day and per meal stand apart', (tester) async {
    final app = await start(tester);
    await app.openTarget();
    await app.tapText('I know my numbers');
    for (final (i, it) in ['1900', '', '400', '50'].indexed) {
      await app.type(it, into: app.field(i));
    }
    await app.tapText('Save');
    expect(
      find.text(
        '1,900\u00a0kcal a day\n'
        '50\u00a0g protein and 400\u00a0kcal per meal',
      ),
      findsOneWidget,
    );
  });

  testWidgets('building muscle, with the numbers of the plan', (tester) async {
    final app = await start(tester);
    await app.man('Build muscle', ['80']);
    expect(
      find.text('same as today, because you’re already slim'),
      findsOneWidget,
    );
    await app.show();
    expect(find.text('128–176'), findsOneWidget);
    expect(find.text('3,230–3,350'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('128.to.176')), findsOneWidget);
    expect(
      find.textContaining('You use about 2,870\u00a0kcal, training included.'),
      findsOneWidget,
    );
    expect(find.textContaining('kidneys'), findsOneWidget);
    await app.tapText('Take it');
    final target = (await app.rows('target')).single;
    expect((target['kcal_min'], target['kcal_max']), (3230, 3350));
    expect((target['protein_min_g'], target['protein_max_g']), (128, 176));
    expect((await app.rows('body_data')).single['slim_weight_kg'], isNull);
  });

  testWidgets('building muscle with more fat, and without training', (
    tester,
  ) async {
    final app = await start(tester);
    await app.man('Build muscle', ['110']);
    expect(find.text('83\u00a0kg'), findsOneWidget);
    await app.show();
    expect(find.text('3,350'), findsOneWidget);
    expect(find.text('133–183'), findsOneWidget);
    expect(
      find.textContaining('Your body can build muscle without extra food.'),
      findsOneWidget,
    );
    await app.systemBack();
    await app.systemBack();
    await app.tapText('Not at all');
    await app.next();
    await app.type('80', into: app.field(0));
    await app.show();
    expect(
      find.textContaining(
        'Without training, extra food doesn’t become muscle.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('losing fat, with another slim weight', (tester) async {
    final app = await start(tester);
    await app.man('Lose fat, keep muscle', ['95', '80']);
    await app.show();
    expect(find.text('183'), findsOneWidget);
    expect(find.text('2,870'), findsOneWidget);
    expect(find.textContaining('kidneys'), findsOneWidget);
    await app.systemBack();
    await app.tapText('Change it');
    await app.type('97', into: app.field(2));
    await app.show();
    expect(find.text('At most 95\u00a0kg, your weight today.'), findsOneWidget);
    await app.type('90', into: app.field(2));
    await app.show();
    expect(find.text('198'), findsOneWidget);
    await app.systemBack();
    await app.type('110', into: app.field(0));
    await app.type('105', into: app.field(2));
    await app.show();
    expect(find.text('At most 99\u00a0kg for your height.'), findsOneWidget);
    await app.type('120', into: app.field(1));
    await app.tapText('Take our 83\u00a0kg');
    await app.show();
    expect(
      find.text(
        'That’s more than you weigh today. For that, choose another goal.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('own numbers, changed and removed', (tester) async {
    final app = await start(tester);
    await app.openTarget();
    await app.tapText('I know my numbers');
    await app.tapText('Save');
    expect(find.text('Fill in at least one number.'), findsOneWidget);
    await app.type('0', into: app.field(0));
    await app.tapText('Save');
    expect(find.textContaining('Is that right?'), findsOneWidget);
    await app.type('700', into: app.field(0));
    expect(find.textContaining('have a doctor go along'), findsOneWidget);
    await app.type('50', into: app.field(3));
    await app.tapText('Save');
    var row = (await app.rows('target')).single;
    expect(
      (row['kcal_min'], row['meal_protein_g'], row['is_own']),
      (700, 50, 1),
    );

    await app.tapText('My target');
    await app.tapText('I know my numbers');
    await app.type('', into: app.field(0));
    await app.tapText('Save');
    row = (await app.rows('target')).single;
    expect((row['kcal_min'], row['meal_protein_g']), (null, 50));

    await app.tapText('My target');
    await app.tapText('Remove my target');
    expect(find.text('Also delete my details'), findsNothing);
    await app.tapText('Remove my target');
    expect((await app.rows('target')).single['goal'], 'none');
    expect(find.textContaining('If you like'), findsOneWidget);
  });

  testWidgets('a range stays if nobody touches it', (tester) async {
    final app = await start(tester);
    await app.man('Build muscle', ['80']);
    await app.show();
    await app.tapText('Change the numbers');
    expect(find.textContaining('3,230–3,350'), findsOneWidget);
    await app.type('150', into: app.field(1));
    await app.tapText('Save');
    final row = (await app.rows('target')).single;
    expect((row['kcal_min'], row['kcal_max']), (3230, 3350));
    expect((row['protein_min_g'], row['protein_max_g']), (150, 150));
    expect((row['goal'], row['is_own']), ('muscle', 1));
  });

  testWidgets('the details go together with the target, or later', (
    tester,
  ) async {
    final app = await start(tester);
    await app.woman();
    await app.tapText('Take it');
    await app.tapText('My target');
    await app.tapText('Remove my target');
    await app.tapText('Remove my target');
    expect((await app.rows('body_data')).single['age'], 34);
    await app.tapText('My target');
    await app.tapText('Delete my details');
    await app.tapText('Delete my details');
    final row = (await app.rows('body_data')).single;
    for (final it in ['age', 'sex', 'height_cm', 'wanted_weight_kg']) {
      expect(row[it], isNull);
    }
    await app.tapText('My target');
    expect(find.text('No target'), findsOneWidget);
  });

  testWidgets('what could not be stored says so and can be tried again', (
    tester,
  ) async {
    final app = await start(tester);
    await app.woman();
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Take it');
    expect(find.text('Take it'), findsOneWidget);
    expect(await app.rows('target'), isEmpty);
    expect(await app.rows('body_data'), isEmpty);
    app.store.problem = null;
    await app.tapText('Take it');
    expect(await app.rows('target'), hasLength(1));
  });

  testWidgets('targets that cannot be read never look like none', (
    tester,
  ) async {
    final app = await startOnThursday(
      tester,
      prepare: (db) =>
          targetFrom(db, '2026-12-30', targetOf(calories: exactly(1900))),
    );
    app.store.unreadable = 'target';
    await app.restart(prepare: (it) => it.unreadable = 'target');
    await app.tapTab('My day');
    expect(find.textContaining('can’t read it right now'), findsOneWidget);
    await app.tapLabel('The day before');
    expect(find.textContaining('can’t read your targets'), findsOneWidget);
    await app.tapLabel('The day after');
    app.store.unreadable = null;
    await app.tapText('My target');
    expect(find.textContaining('1,900\u00a0kcal'), findsWidgets);
  });

  testWidgets('the sources can be copied', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final app = await start(tester);
    await app.woman();
    await app.tapText('Which studies?');
    await app.tapText('Calories at rest');
    expect(copied, TargetSources.mifflin);
  });
}
