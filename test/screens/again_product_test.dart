// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'scan_harness.dart';

/// Where scanning (M4.2) and logging (M5.3) meet.
void main() {
  setUpAll(loadFont);

  Future<ScanTester> eaten(WidgetTester tester) async {
    final app = ScanTester(tester)..knows(found());
    final foods = (await tester.runAsync(() => exampleFoods('en')))!;
    // Open already, as in the app after the first page.
    await app.start(openFoods: (_) => foods);
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    await app.tapText('A single food');
    await app.choose('Oat biscuits');
    await app.type('50');
    await app.tapText('Add to my day');
    return app;
  }

  testWidgets('"Again" uses the corrected values of a scanned package', (
    tester,
  ) async {
    final app = await eaten(tester);
    await app.tapTab('More');
    await app.tapText('My foods');
    await app.tapText('Oat biscuits');
    await app.tapText('Correct it');
    await app.type(
      '400',
      into: find.descendant(
        of: find.byWidgetPredicate(
          (it) => it is AppField && it.label == 'Calories in kcal',
        ),
        matching: find.byType(TextField),
      ),
    );
    await app.tapText('Save');
    await app.systemBack();
    await app.tapTab('My day');
    await app.tapText('I ate something');
    expect(find.text('50 g, 200 kcal'), findsOneWidget);
    expect(find.text('50 g, 226 kcal'), findsNothing);
  });

  testWidgets(
    'a scanned package that was eaten is offered under "Often used"',
    (tester) async {
      final app = await eaten(tester);
      await app.tapText('I ate something');
      await app.tapText('A single food');
      expect(find.textContaining('Oat biscuits'), findsOneWidget);
    },
  );
}
