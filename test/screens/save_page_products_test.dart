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

const _notInFile =
    'Packages you scanned aren’t in the file, only ones you corrected. Weights '
    'you set for a scanned package stay here too. Recipes keep the names and '
    'values. On the other phone, you can scan the packages again.';

/// The file has no place for scanned packages and the weights of their pieces,
/// and the pages have to say so.
void main() {
  setUpAll(loadFont);

  testWidgets('somebody with only scanned packages is not told that there is '
      'nothing, and is told that they stay behind', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Save or get data');
    expect(find.text('There’s nothing to save yet'), findsNothing);
    expect(find.text('Scanned packages can’t go into a file'), findsOneWidget);
    expect(find.text('Save the file'), findsNothing);
    expect(find.text('Get data from a file'), findsOneWidget);
  });

  testWidgets('a recipe with a scanned package: said when it is saved, when it '
      'is read, and on the other phone', (tester) async {
    final files = PhoneFiles(tester);
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.type('50');
    await app.tapText('Put it in the pot');
    await app.tapText('Save');
    await app.type('Trifle');
    await app.tapText('Save');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('Save or get data');
    expect(find.text(_notInFile), findsOneWidget);
    await app.tapAndWait('Save the file', 'The file is saved');
    expect(find.text(_notInFile), findsOneWidget);
    expect(
      (jsonDecode(utf8.decode(files.files.values.single)) as Map)['foods'],
      isEmpty,
    );
    await tester.pumpWidget(const SizedBox());

    final other = CookingTester(tester);
    await other.start();
    await other.tapText('More');
    await other.tapText('Save or get data');
    expect(find.text(_notInFile), findsNothing);
    await other.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    expect(
      find.textContaining('the packages won’t be among your foods'),
      findsOneWidget,
    );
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
