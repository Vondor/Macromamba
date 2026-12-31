// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'folder_harness.dart';

const _question = 'Add it to what’s on this phone?';
const _stays =
    'A recipe that’s already here stays where it is, in its folder or without '
    'one.';

/// The pages for the file to take along speak of folders, if there are any.
void main() {
  setUpAll(loadFont);

  Future<void> openPage(CookingTester app) async {
    await app.restart();
    await app.tapText('More');
    await app.tapText('Save or get data');
  }

  testWidgets('folders are counted, and are there on the other phone', (
    tester,
  ) async {
    PhoneFiles(tester);
    final old = CookingTester(tester);
    await old.start();
    await old.fillFolders();
    await openPage(old);
    expect(find.text('Folders'), findsOneWidget);
    await old.tapAndWait('Save the file', 'The file is saved');
    expect(find.text('In it: 8 recipes and 2 folders.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    final app = CookingTester(tester);
    await app.start();
    await openPage(app);
    await app.tapAndWait('Get data from a file', _question);
    expect(find.text('8 recipes and 2 folders'), findsOneWidget);
    expect(find.text(_stays), findsOneWidget);
    await app.tapText('Add it');
    expect(find.textContaining('8 recipes and 2 folders'), findsOneWidget);
    // Nothing was here before, so nothing stays.
    expect(find.textContaining('stays where it is'), findsNothing);
    await app.tapText('Show my recipes');
    expect(app.rows, [
      'Baking',
      'Meal prep',
      'Lasagne',
      'Pancakes',
      'Potato soup',
    ]);

    // Whoever moved a recipe since finds it where it was put.
    await app.tapText('Lasagne');
    await app.tapLabel('More for this recipe');
    await app.tapText('Put in a folder');
    await app.tapText('Baking');
    await openPage(app);
    await app.tapAndWait('Get data from a file', _question);
    await app.tapText('Add it');
    expect(
      (await app.storedFolders()).first,
      'Baking: Banana bread, Cheesecake, Lasagne',
    );
  });

  testWidgets('a file with nothing but folders is not called empty', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final old = CookingTester(tester);
    await old.start();
    await tester.runAsync(() => FolderStore(old.store.real).make('Baking'));
    await openPage(old);
    expect(find.text('There’s nothing to save yet'), findsNothing);
    await old.tapAndWait('Save the file', 'The file is saved');
    expect(find.text('In it: 1 folder.'), findsOneWidget);
    expect(files.files, hasLength(1));
    await tester.pumpWidget(const SizedBox());

    final app = CookingTester(tester);
    await app.start();
    await openPage(app);
    await app.tapAndWait('Get data from a file', _question);
    expect(find.text('1 folder'), findsOneWidget);
    // There is no recipe that could be here already.
    expect(find.text(_stays), findsNothing);
    await app.tapText('Add it');
    await app.tapText('Show my recipes');
    expect(app.rows, ['Baking']);
    await app.tapText('Baking');
    expect(find.text('No recipes in here yet'), findsOneWidget);
    // There are none to put in.
    expect(find.text('Put recipes in'), findsNothing);
  });

  testWidgets('without folders only the sentence about the whole file names '
      'them', (tester) async {
    PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await app.fillFolders({
      null: {'Lasagne': 640},
    });
    await openPage(app);
    expect(find.textContaining('all your recipes and folders'), findsOneWidget);
    expect(find.textContaining('older'), findsOneWidget);
    await app.tapAndWait('Save the file', 'The file is saved');
    expect(find.textContaining('older'), findsNothing);
    await app.tapText('OK');
    await app.tapText('Save or get data');
    await app.tapAndWait('Get data from a file', _question);
    expect(find.textContaining('older'), findsNothing);
    await app.tapText('Add it');
    expect(find.textContaining('older'), findsNothing);
  });
}
