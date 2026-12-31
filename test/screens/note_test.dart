// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/recipe_note.dart';
import 'package:macromamba/screens/change_recipe_page.dart';
import 'package:macromamba/screens/note_page.dart';
import 'package:macromamba/screens/recipe_page.dart';
import 'package:macromamba/screens/recipes_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'note_harness.dart';
import 'pots_harness.dart';
import 'receive_harness.dart';
import 'scale_harness.dart';

const _asWritten =
    'Amounts in the note stay as written. They don’t change with '
    'the portions or the units.';

/// The note of a recipe, by hand in the whole app.
void main() {
  setUpAll(loadFont);

  /// The rice bowl, with [note] if there is one, and its page in front.
  Future<CookingTester> bowl(WidgetTester tester, [String? note]) async {
    final app = await openBowl(tester);
    if (note == null) return app;
    await app.note('Rice bowl', note);
    await app.restart(openFoods: bowlFoods);
    await app.tapTab('Recipes');
    await app.tapText('Rice bowl');
    return app;
  }

  String field(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  group('on the page of a recipe', () {
    testWidgets('nothing but one line stands there without a note', (
      tester,
    ) async {
      await bowl(tester);
      expect(find.text('Add a note'), findsOneWidget);
      expect(find.text('Note'), findsNothing);
    });

    testWidgets('a short one is there as a whole, a long one on a page of its '
        'own', (tester) async {
      final app = await bowl(tester, shortNote);
      expect(findNote(shortNote), findsOneWidget);
      expect(find.text('Change the note'), findsOneWidget);
      expect(find.text('Read the whole note'), findsNothing);
      expect(find.text('Add a note'), findsNothing);
      expect(find.text(_asWritten), findsNothing);

      await app.note('Rice bowl', longNote);
      await app.restart(openFoods: bowlFoods);
      await app.tapTab('Recipes');
      await app.tapText('Rice bowl');
      expect(findNote(longNote), findsNothing);
      expect(find.textContaining('1. Rinse the rice'), findsOneWidget);
      expect(find.textContaining('Warm it up'), findsNothing);
      expect(find.text('Change the note'), findsNothing);
      await app.tapText('Read the whole note');
      expect(find.byType(ReadNotePage), findsOneWidget);
      expect(findNote(longNote), findsOneWidget);
      await app.systemBack();
      expect(find.byType(RecipePage), findsOneWidget);
      await app.tapText('Read the whole note');
      await app.tapText('Change the note');
      expect(find.byType(WriteNotePage), findsOneWidget);
      expect(field(tester), longNote);
    });

    testWidgets('it stays as written for other portions, and says so', (
      tester,
    ) async {
      final app = await bowl(tester, longNote);
      await app.setPortions(21);
      expect(find.textContaining('with 160 ml water for 12'), findsOneWidget);
      expect(find.text(_asWritten), findsOneWidget);
      await app.tapText('Read the whole note');
      expect(find.text(_asWritten), findsOneWidget);
      expect(findNote(longNote), findsOneWidget);
      await app.systemBack();
      await app.tapText('Save');
      expect(find.text(_asWritten), findsOneWidget);
      await app.tapText('As a new recipe');
      await app.type('Bowl for all');
      await app.tapText('Save');
      expect(await app.storedNotes(), ['saved: $longNote', 'saved: $longNote']);
    });

    testWidgets('a text from somebody else is only text', (tester) async {
      const address = 'https://example.org/a-recipe-with-a-very-long-address';
      const odd =
          '$address <b>Stir</b> [here](https://example.org) **now** &amp; %s';
      await bowl(tester, odd);
      final text = tester.widget<Text>(find.text(odd));
      expect(text.textSpan, isNull);
      expect(text.data, odd);
      // A long address does not make the rest small.
      expect(text.textScaler!.scale(10), 10);
    });
  });

  group('writing one', () {
    testWidgets('for a recipe is one page, one save', (tester) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      expect(find.byType(WriteNotePage), findsOneWidget);
      await app.type(shortNote);
      await app.tapText('Save');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(findNote(shortNote), findsOneWidget);
      expect(await app.storedNotes(), ['saved: $shortNote']);
      expect(
        await app.storedAmounts(),
        hasLength(riceBowl.length),
        reason: 'no copy is left',
      );
      await app.tapText('Change the note');
      expect(field(tester), shortNote);
      await app.type(' \n ');
      await app.tapText('Save');
      expect(find.text('Add a note'), findsOneWidget);
      expect(await app.storedNotes(), isEmpty);
    });

    testWidgets('and going back without a change asks nothing', (tester) async {
      final app = await bowl(tester, shortNote);
      await app.tapText('Change the note');
      await app.systemBack();
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.byType(KeepChangesPage), findsNothing);
      await app.systemBack();
      expect(find.text('Changes not saved yet'), findsNothing);
    });

    testWidgets('and going back asks like every change, and nothing is lost '
        'on the way', (tester) async {
      final app = await bowl(tester, 'Old');
      Future<void> change(String text) async {
        await app.tapText('Change the note');
        await app.type(text);
        await app.systemBack();
        expect(find.text('Keep your changes?'), findsOneWidget);
        expect(find.text('Note changed'), findsOneWidget);
      }

      await change('New');
      await app.tapText('Go on cooking');
      expect(find.byType(WriteNotePage), findsOneWidget);
      expect(field(tester), 'New');
      await app.type('Newer');
      await app.systemBack();
      await app.tapText('Forget them');
      expect(find.text('Old'), findsOneWidget);
      expect(await app.storedNotes(), ['saved: Old']);
      await change('New');
      await app.tapText('Keep them');
      expect(find.byType(RecipePage), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      expect(await app.storedNotes(), ['saved: New']);
    });

    testWidgets('stores what is typed by itself, and the closed app has it '
        'again', (tester) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      await tester.enterText(find.byType(TextField), 'Half a sent');
      await tester.pump(const Duration(milliseconds: 600));
      await app.finish();
      expect(await app.storedNotes(), ['draft: Half a sent']);
      await app.restart(openFoods: bowlFoods);
      await app.tapTab('Recipes');
      expect(find.byType(RecipesPage), findsOneWidget);
      expect(find.textContaining('Changes not saved yet'), findsOneWidget);
      await app.tapText('Rice bowl');
      expect(find.text('Half a sent'), findsNothing);
      await app.tapText('Go on changing it');
      expect(find.text('Half a sent'), findsOneWidget);
      await app.tapText('Save');
      expect(await app.storedNotes(), ['saved: Half a sent']);
    });

    testWidgets('stores at once when the app goes out of sight', (
      tester,
    ) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      await tester.enterText(find.byType(TextField), 'Half a sent');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      addTearDown(
        () => tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        ),
      );
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
      }
      expect(await app.storedNotes(), ['draft: Half a sent']);
      await app.finish();
    });

    testWidgets('stays as it is when the phone is turned', (tester) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      await tester.enterText(find.byType(TextField), 'Half a sent');
      setScreen(tester, size: const Size(844, 390), text: 1);
      await app.finish();
      expect(field(tester), 'Half a sent');
      expect(tester.takeException(), isNull);
      await app.tapText('Save');
      expect(await app.storedNotes(), ['saved: Half a sent']);
    });

    testWidgets('of too much takes nothing of it, says so and keeps what was '
        'there', (tester) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      await app.type('x' * (mostNoteLength - 3));
      expect(find.text('Room for 3 more characters'), findsOneWidget);
      final had = field(tester);
      await app.type('$had and more');
      expect(field(tester), had);
      expect(
        find.text(
          'That’s 6 characters too long, so it wasn’t put in. A note holds up '
          'to 10,000. What was there before is still there.',
        ),
        findsOneWidget,
      );
      await app.type('${had}abc');
      expect(find.textContaining('too long'), findsNothing);
      await app.tapText('Save');
      expect(await app.storedNotes(), ['saved: ${had}abc']);
    });

    testWidgets('on a full phone says so, and somebody can go on or leave', (
      tester,
    ) async {
      final app = await bowl(tester);
      await app.tapText('Add a note');
      app.store.problem = StoreProblem.diskFull;
      await app.type('New');
      await app.tapText('Save');
      expect(find.byType(WriteNotePage), findsOneWidget);
      expect(field(tester), 'New');
      expect(find.text('Don’t save'), findsOneWidget);
      app.store.problem = null;
      await app.tapText('Save');
      expect(await app.storedNotes(), ['saved: New']);

      await app.tapText('Change the note');
      app.store.problem = StoreProblem.diskFull;
      await app.type('Newer');
      await app.systemBack();
      expect(find.byType(WriteNotePage), findsOneWidget);
      await app.tapText('Don’t save');
      expect(find.byType(RecipePage), findsOneWidget);
      app.store.problem = null;
      expect(find.text('New'), findsOneWidget);
    });

    testWidgets('for a recipe that is changed already leads back to its '
        'changes', (tester) async {
      final app = await bowl(tester);
      await app.tapText('Change');
      await app.tapText('Broccoli');
      await app.type('200');
      await app.tapText('Save');
      await app.restart(openFoods: bowlFoods);
      await app.tapTab('Recipes');
      await app.tapText('Rice bowl');
      await app.tapText('Add a note');
      expect(find.byType(WriteNotePage), findsOneWidget);
      await app.type('New');
      await app.tapText('Done');
      expect(find.byType(ChangeRecipePage), findsOneWidget);
      expect(find.text('200 g'), findsOneWidget);
      expect(find.text('New'), findsOneWidget);
      await app.systemBack();
      expect(find.text('Note added'), findsOneWidget);
      expect(find.text('Another amount: Broccoli'), findsOneWidget);
    });
  });

  testWidgets('a new recipe can have one before it is saved', (tester) async {
    final app = CookingTester(tester);
    await app.start();
    expect(find.text('Add a note'), findsNothing);
    await app.cook({'Onion': 160});
    await app.tapText('Add a note');
    await app.type(shortNote);
    await app.tapText('Done');
    expect(find.textContaining('Fry the chicken first'), findsOneWidget);
    await app.restart();
    await app.tapText('Go on with your meal');
    expect(find.textContaining('Fry the chicken first'), findsOneWidget);
    await app.tapText('Save');
    await app.type('Soup');
    await app.tapText('Save');
    expect(await app.storedNotes(), ['saved: $shortNote']);
  });

  testWidgets('from a cooked pot there is a way to the recipe and its note', (
    tester,
  ) async {
    final app = await startWithPots(tester, {'Chicken with rice': 4});
    await app.note('Chicken with rice', shortNote);
    await app.restart();
    await app.tapText('Cooked ahead');
    await app.tapText('Other');
    await app.tapText('See the recipe');
    expect(find.byType(RecipePage), findsOneWidget);
    expect(findNote(shortNote), findsOneWidget);
  });

  group('for a friend', () {
    testWidgets('it is shown before it is sent', (tester) async {
      final files = PhoneFiles(tester);
      final app = await bowl(tester, shortNote);
      await app.tapLabel('More for this recipe');
      await app.tapText('Send to someone');
      await app.waitFor(find.text('Pick a messenger'));
      expect(find.text('The note goes along'), findsOneWidget);
      expect(findNote(shortNote), findsOneWidget);
      expect(find.text('Change the note'), findsNothing);
      await app.tapText('Pick a messenger');
      for (var i = 0; i < 500 && files.sent.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump();
      }
      final file = jsonDecode(
        utf8.decode(files.sent.single.bytes),
      ) as Map<String, Object?>;
      expect(file['version'], 5);
      expect(((file['recipes']! as List).single as Map)['note'], shortNote);
    });

    testWidgets('it is shown before it is kept, and comes along', (
      tester,
    ) async {
      final files = PhoneFiles(tester);
      final app = CookingTester(tester);
      await app.start(openFoods: kitchenFoods);
      final bytes = await sentBy(tester, (it) async {
        await it.cookChili();
        await it.note('Chili con carne', longNote);
      }, names: ['Chili con carne']);
      await app.openFile(files, bytes, 'Someone sent you');
      await app.tapText('Read the whole note');
      expect(findNote(longNote), findsOneWidget);
      expect(find.text('Change the note'), findsNothing);
      await app.systemBack();
      expect(await app.storedNotes(), isEmpty);
      await app.tapText('Keep it');
      await app.waitFor(find.byType(RecipePage));
      expect(await app.storedNotes(), ['saved: $longNote']);
    });
  });

  Future<CookingTester> noted(WidgetTester tester) async {
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Onion': 160});
    await app.tapText('Add a note');
    await app.type(longNote);
    await app.tapText('Done');
    return app;
  }

  testWidgets('the note of an emptied meal can be reached again', (
    tester,
  ) async {
    final app = await noted(tester);
    await app.tapText('Onion');
    await app.tapText('Take it out');
    await app.systemBack();
    expect(await app.storedNotes(), ['draft: $longNote']);
    expect(find.text('Go on with your meal'), findsOneWidget);
    expect(find.textContaining('1. Rinse the rice'), findsOneWidget);
    expect(find.textContaining('0 foods'), findsNothing);

    // The next meal puts it into the bin, and there is a way back.
    await app.cook({'Onion': 20});
    expect(find.text('Back to the meal before (Note)'), findsOneWidget);
    await app.systemBack();
    await app.tapText('Back to the meal before (Note)');
    expect(await app.storedNotes(), ['draft: $longNote']);
  });

  testWidgets('a note that was cleared and undone while the empty one is '
      'stored stays', (tester) async {
    final app = await noted(tester);
    await app.tapText('Note');
    final slow = app.store.slowly = Completer<void>();
    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byType(TextField), longNote);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Done'));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    slow.complete();
    app.store.slowly = null;
    await app.finish();
    expect(await app.storedNotes(), ['draft: $longNote']);
  });

  testWidgets('while "Save" is at work the field takes no letters', (
    tester,
  ) async {
    final app = await openBowl(tester);
    await app.tapText('Add a note');
    await app.type('One');
    await tester.pump(const Duration(milliseconds: 600));
    final slow = app.store.slowly = Completer<void>();
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 20));
    expect(
      tester.widget<TextField>(find.byType(TextField)).readOnly,
      isTrue,
      reason: 'the field takes nothing that would be lost',
    );
    slow.complete();
    app.store.slowly = null;
    await app.finish();
    expect(await app.storedNotes(), ['saved: One']);
  });

  testWidgets('letters typed while the ones before are stored are stored '
      'before "Save"', (tester) async {
    final app = await openBowl(tester);
    await app.tapText('Add a note');
    final slow = app.store.slowly = Completer<void>();
    await tester.enterText(find.byType(TextField), 'One');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byType(TextField), 'One two');
    await tester.tap(find.text('Save'));
    await tester.pump(const Duration(milliseconds: 20));
    slow.complete();
    app.store.slowly = null;
    await app.finish();
    expect(await app.storedNotes(), ['saved: One two']);
  });

  testWidgets('a long note opens where it was left, and is spoken paragraph '
      'by paragraph', (tester) async {
    final handle = tester.ensureSemantics();
    final app = await bowl(tester, '$longNote\n\n$longNote\n$longNote');
    double top() => tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(ReadNotePage),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .pixels;
    await app.tapText('Read the whole note');
    expect(top(), 0);
    expect(
      find.bySemanticsLabel('3. Cut the chicken into strips.'),
      findsNWidgets(3),
    );
    await tester.drag(find.byType(ReadNotePage), const Offset(0, -300));
    await app.finish();
    final left = top();
    expect(left, greaterThan(100));
    await app.systemBack();
    await app.tapText('Read the whole note');
    expect(top(), left);
    handle.dispose();
  });
}
