// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'scan_harness.dart';

const _notInThisFile = 'the packages won’t be among your foods';

/// The pages say what of the scanned packages is in the file, and what is not.
void main() {
  setUpAll(loadFont);

  Future<void> scan(ScanTester app) async {
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
  }

  testWidgets('somebody with only scanned packages can take them along', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final app = ScanTester(tester)..knows(found());
    await scan(app);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Save or get data');
    expect(find.text('There’s nothing to save yet'), findsNothing);
    expect(find.text('Scanned packages'), findsOneWidget);
    await app.tapAndWait('Save the file', 'The file is saved');
    expect(find.textContaining('1 scanned package'), findsOneWidget);
    expect(files.files, hasLength(1));
  });

  /// Cooks a trifle with a scanned package, and saves the file.
  Future<Map<String, Object?>> saved(
    WidgetTester tester,
    PhoneFiles files,
  ) async {
    final app = ScanTester(tester)..knows(found());
    await scan(app);
    await app.type('50');
    await app.tapText('Put it in the pot');
    await app.tapText('Save');
    await app.type('Trifle');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Save or get data');
    await app.tapAndWait('Save the file', 'The file is saved');
    expect(
      find.textContaining('1 recipe and 1 scanned package'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    return jsonDecode(utf8.decode(files.files.values.single))
        as Map<String, Object?>;
  }

  Future<CookingTester> choose(WidgetTester tester) async {
    final other = CookingTester(tester);
    await other.start();
    await other.tapText('More');
    await other.tapText('Save or get data');
    await other.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    return other;
  }

  testWidgets('a scanned package is among the foods of the other phone', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    await saved(tester, files);
    final other = await choose(tester);
    expect(
      find.textContaining('1 recipe and 1 scanned package'),
      findsOneWidget,
    );
    expect(find.textContaining(_notInThisFile), findsNothing);
    // Nobody without folders reads about them.
    expect(find.textContaining('older'), findsNothing);
    await other.tapText('Add it');
    expect(
      find.textContaining('1 recipe and 1 scanned package'),
      findsOneWidget,
    );
    await other.tapText('Show my recipes');
    await other.systemBack();
    await other.tapText('More');
    await other.tapText('My foods');
    expect(find.text('Oat biscuits'), findsOneWidget);
  });

  testWidgets('a file of an earlier version has none, which is said when it is '
      'read and on the page of the food', (tester) async {
    final files = PhoneFiles(tester);
    final file = await saved(tester, files);
    final recipe = (file['recipes']! as List).single as Map<String, Object?>;
    (recipe['ingredients']! as List).first as Map<String, Object?>
      ..['food_source'] = 'own'
      ..['food_key'] = oatBarcode.padLeft(32, '0');
    file
      ..['version'] = 1
      ..remove('products')
      ..remove('folders')
      ..remove('unit_weights')
      ..remove('pots')
      ..remove('removed_pots')
      ..remove('eaten')
      ..remove('nutrient_sets');
    files.files[files.files.keys.single] = utf8.encode(jsonEncode(file));

    final other = await choose(tester);
    expect(find.textContaining(_notInThisFile), findsOneWidget);
    await other.tapText('Add it');
    await other.tapText('Show my recipes');
    await other.tapText('Trifle');
    await other.tapText('Change');
    await other.tapText('Oat biscuits');
    await other.tapLabel('Where the values come from');
    expect(find.textContaining('You deleted'), findsNothing);
    expect(find.text('Not among your foods'), findsOneWidget);
    expect(
      find.textContaining('or a file brought only the recipe'),
      findsOneWidget,
    );
  });

  testWidgets('without scanned packages nothing is said about them', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 100});
    await app.tapText('Save');
    await app.type('Soup');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Save or get data');
    expect(find.textContaining('scanned'), findsNothing);
    await app.tapAndWait('Save the file', 'The file is saved');
    expect(find.textContaining('scanned'), findsNothing);
    expect(files.files, hasLength(1));
  });
}
