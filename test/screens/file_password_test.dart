// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/screens/data_file_pages.dart';
import 'package:macromamba/screens/file_password_pages.dart';
import 'package:macromamba/screens/receive_page.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'receive_harness.dart';

const _place = 'content://files/1';
const _password = 'Zażółć 🐍 Jürgen';

/// As some keyboards send it: the letter and its mark as two signs.
const _inTwoSigns = 'Zaz\u0307o\u0301łć 🐍 Ju\u0308rgen';
const _off = 'Off. Anyone who gets the file can read it';
const _on = 'On. Nobody can open the file without it';
const _asks = 'This file has a password';
const _wrong =
    'This password doesn’t open the file. If you’re sure it’s right, the file '
    'is damaged.';
const _question = 'Add it to what’s on this phone?';
const _saved = 'The file is saved';

Finder _field(String label) => find.descendant(
  of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
  matching: find.byType(TextField),
);

extension on CookingTester {
  Future<void> openSave() async {
    await tapText('More');
    await tapText('Save or get data');
  }

  Future<void> setPassword(String first, [String? second]) async {
    await tapText('Password');
    await type(first, into: _field('Password'));
    await type(second ?? first, into: _field('Same password again'));
    await tapText('Set password');
  }

  /// Types into the page that asks, and waits for what comes then.
  Future<void> answer(String password, String next) async {
    await type(password, into: _field('Password'));
    await tester.tap(find.text('Open'));
    // The old page goes first: it can say the same as the next one.
    await tester.pump();
    await waitFor(find.text(next));
  }

  /// Lets what runs beside the app go on.
  Future<void> passTime({bool Function()? until}) async {
    for (var i = 0; i < (until == null ? 150 : 2000); i++) {
      if (until?.call() ?? false) return;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(const Duration(milliseconds: 5));
    }
  }

  /// Whether [text] is in any file of the app's data.
  bool isStored(String text) => folder
      .listSync(recursive: true)
      .whereType<File>()
      .any((it) => latin1.decode(it.readAsBytesSync()).contains(text));
}

void main() {
  setUpAll(loadFont);

  Future<(CookingTester, PhoneFiles)> start(WidgetTester tester) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    await app.cook({'Rice, dry': 100});
    await app.tapText('Save');
    await app.type('Evening rice');
    await app.tapText('Save');
    await app.systemBack();
    await app.openSave();
    return (app, files);
  }

  FileProblem? problemOf(Uint8List bytes) {
    try {
      decodeDataFile(bytes);
      return null;
    } on DataFileException catch (error) {
      return error.problem;
    }
  }

  testWidgets('from one phone to another with a password, a wrong one first', (
    tester,
  ) async {
    final printed = <String>[];
    final print = debugPrint;
    debugPrint = (text, {wrapWidth}) => printed.add('$text');
    addTearDown(() => debugPrint = print);

    final (old, files) = await start(tester);
    expect(find.text(_off), findsOneWidget);
    await old.setPassword(_password);
    expect(find.byType(SetPasswordPage), findsNothing);
    expect(find.text(_on), findsOneWidget);
    await old.tapAndWait('Save the file', _saved);
    expect(files.isLocked, isTrue);
    expect(files.name, matches(RegExp(r'^Macromamba-20\d\d-\d\d-\d\d\.json$')));
    expect(find.text('It only opens with your password.'), findsOneWidget);
    final file = files.files[_place]!;
    expect(problemOf(file), FileProblem.locked);
    expect(latin1.decode(file), isNot(contains('rice')));
    // It is gone after that.
    await old.tapText('OK');
    await old.tapText('Save or get data');
    expect(find.text(_off), findsOneWidget);
    for (final it in ['Zażółć', 'Jürgen']) {
      expect(old.isStored(latin1.decode(utf8.encode(it))), isFalse);
    }
    expect(old.isStored('Evening rice'), isTrue, reason: 'it would be found');
    await tester.pumpWidget(const SizedBox());

    final app = CookingTester(tester);
    await app.start();
    await app.openSave();
    final before = await everythingIn(app);
    await app.tapAndWait('Get data from a file', _asks);
    expect(
      find.text('A wrong password changes nothing. Just try again.'),
      findsOne,
    );
    await app.tapText('Open');
    expect(find.text('Type a password first.'), findsOneWidget);
    for (final wrong in ['zażółć 🐍 jürgen', '$_password ']) {
      await app.answer(wrong, _wrong);
      expect(find.text(wrong), findsNothing);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '',
      );
    }
    expect(await everythingIn(app), before);
    // What is wrong goes away with the next letter.
    await app.type('Z', into: _field('Password'));
    expect(find.text(_wrong), findsNothing);
    await app.answer(_inTwoSigns, _question);
    expect(find.text('1 recipe'), findsOneWidget);
    expect(await everythingIn(app), before);
    await app.tapText('Add it');
    await app.waitFor(find.text('Done'));
    expect(await app.recipeNames(), ['Evening rice']);
    for (final it in ['Zażółć', 'Jürgen']) {
      expect(app.isStored(latin1.decode(utf8.encode(it))), isFalse);
    }
    expect(printed.join(), isNot(contains('Jürgen')));
    debugPrint = print;
  });

  testWidgets('a password is set only if both are the same', (tester) async {
    final (app, _) = await start(tester);
    await app.tapText('Password');
    // Before the button, whatever is typed.
    expect(find.text('Forgotten means gone'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Forgotten means gone')).dy,
      lessThan(tester.getTopLeft(find.text('Set password')).dy),
    );
    await app.tapText('Set password');
    expect(find.text('Type a password first.'), findsOneWidget);
    await app.type('green tea', into: _field('Password'));
    expect(find.text('Type a password first.'), findsNothing);
    const differ = 'These two are not the same. Type the password again.';
    for (final second in ['', 'Green tea', 'green tea ']) {
      await app.type(second, into: _field('Same password again'));
      await app.tapText('Set password');
      expect(find.text(differ), findsOneWidget);
    }
    await app.type('green tea', into: _field('Same password again'));
    expect(find.text(differ), findsNothing);
    await app.tapText('Set password');
    expect(find.text(_on), findsOneWidget);
    // Going back changes nothing, and nothing of it stands there again.
    await app.tapText('Password');
    expect(find.text('green tea'), findsNothing);
    await app.systemBack();
    expect(find.text(_on), findsOneWidget);
    await app.tapText('Password');
    await app.tapText('No password');
    expect(find.text(_off), findsOneWidget);
  });

  testWidgets('the letters are hidden, and neither keyboard nor Android may '
      'keep them', (tester) async {
    final (app, _) = await start(tester);
    await app.tapText('Password');
    for (final it in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(it.obscureText, isTrue);
      expect(it.autocorrect, isFalse);
      expect(it.enableSuggestions, isFalse);
      expect(it.enableIMEPersonalizedLearning, isFalse);
      expect(it.autofillHints, isNull);
      expect(it.restorationId, isNull);
    }
  });

  testWidgets('without one, the file is the open one as before', (
    tester,
  ) async {
    final (app, files) = await start(tester);
    await app.tapAndWait('Save the file', _saved);
    expect(files.isLocked, isFalse);
    expect(files.calls, ['pickNewFile', 'writeFile']);
    expect(decodeDataFile(files.files[_place]!).recipes, hasLength(1));
    expect(find.text('It only opens with your password.'), findsNothing);
  });

  testWidgets('another try after a failed one still has the password', (
    tester,
  ) async {
    final (app, files) = await start(tester);
    await app.setPassword('green tea');
    files.errors['writeFile'] = PlatformException(code: 'failed');
    await app.tapAndWait(
      'Save the file',
      'We couldn’t save the file there. Try again, or pick another place.',
    );
    expect(find.text(_on), findsOneWidget);
    files.errors.clear();
    await app.tapAndWait('Save the file', _saved);
    expect(problemOf(files.files[_place]!), FileProblem.locked);
  });

  // What is written, what Android is told and what the last page says have to
  // be the same, whatever is tapped while the file is being saved.
  for (final wasLocked in [false, true]) {
    for (final isSlow in [false, true]) {
      testWidgets('the password does not change while a file that '
          '${wasLocked ? 'has one' : 'has none'} is being saved, '
          '${isSlow ? 'slow' : 'quick'} place', (tester) async {
        final (app, files) = await start(tester);
        if (wasLocked) await app.setPassword('green tea');
        files.open = Completer();
        if (isSlow) files.writeSlowly = Completer();
        await tester.tap(find.text('Save the file'));
        // Without a password the page is there until the window comes, and with
        // one again when it comes.
        if (wasLocked) await app.passTime(until: () => files.calls.isNotEmpty);
        await tester.pump();
        await tester.tap(find.text('Password'));
        await app.passTime();
        final couldChange = find.byType(SetPasswordPage).evaluate().isNotEmpty;
        if (couldChange && !wasLocked) {
          for (final it in ['Password', 'Same password again']) {
            await app.type('green tea', into: _field(it));
          }
        }
        files.open!.complete();
        await app.passTime();
        if (couldChange) {
          await app.tapText(wasLocked ? 'No password' : 'Set password');
        }
        files.writeSlowly?.complete();
        await app.waitFor(find.text(_saved));

        final isLocked = problemOf(files.files[_place]!) == FileProblem.locked;
        expect(isLocked, wasLocked);
        expect(files.isLocked, isLocked);
        expect(
          find.text('It only opens with your password.'),
          isLocked ? findsOneWidget : findsNothing,
        );
        expect(couldChange, isFalse);
      });
    }
  }

  testWidgets('after a window that was closed, the password can be changed '
      'again', (tester) async {
    final (app, files) = await start(tester);
    await app.setPassword('green tea');
    files.pick = null;
    await app.tapText('Save the file');
    await app.passTime(until: () => files.calls.isNotEmpty);
    await app.passTime();
    expect(find.text(_on), findsOneWidget);
    await app.tapText('Password');
    await app.tapText('No password');
    expect(find.text(_off), findsOneWidget);
    files.pick = _place;
    await app.tapAndWait('Save the file', _saved);
    expect(problemOf(files.files[_place]!), isNull);
  });

  group('if Android closed the app behind the window', () {
    Future<(CookingTester, PhoneFiles)> restart(WidgetTester tester) async {
      final (app, files) = await start(tester);
      files
        ..files[_place] = Uint8List(0)
        ..leftOver = {'place': _place, 'isNew': true, 'isLocked': true};
      await app.restart();
      await app.waitFor(find.byType(SetPasswordPage));
      expect(find.textContaining('doesn’t keep passwords'), findsOneWidget);
      expect(files.calls, isEmpty);
      return (app, files);
    }

    testWidgets('the password is asked for again', (tester) async {
      final (app, files) = await restart(tester);
      await app.type('green tea', into: _field('Password'));
      await app.type('green tea', into: _field('Same password again'));
      await app.tapAndWait('Set password', _saved);
      expect(problemOf(files.files[_place]!), FileProblem.locked);
    });

    testWidgets('and without an answer nothing is written', (tester) async {
      final (app, files) = await restart(tester);
      await app.systemBack();
      expect(find.byType(SaveFilePage), findsOneWidget);
      expect(find.textContaining('it isn’t complete'), findsOneWidget);
      expect(files.calls, isEmpty);
      expect(files.files[_place], isEmpty);
    });

    for (final isNewPage in [false, true]) {
      testWidgets('and the next "Save the file" asks once more, '
          '${isNewPage ? 'also on a new page' : 'on the same page'}', (
        tester,
      ) async {
        final (app, files) = await restart(tester);
        await app.systemBack();
        if (isNewPage) {
          await app.systemBack();
          await app.tapText('Save or get data');
        }
        expect(find.text(_off), findsNothing);
        expect(find.textContaining('We ask before we save'), findsOneWidget);
        // No answer, as often as it is tried.
        for (var i = 0; i < 2; i++) {
          await app.tapText('Save the file');
          await app.passTime();
          expect(files.calls, isEmpty);
          expect(find.byType(SetPasswordPage), findsOneWidget);
          await app.systemBack();
        }
        await app.tapText('Save the file');
        for (final it in ['Password', 'Same password again']) {
          await app.type('green tea', into: _field(it));
        }
        await app.tapAndWait('Set password', _saved);
        expect(files.calls, ['pickNewFile', 'writeFile']);
        expect(files.isLocked, isTrue);
        expect(problemOf(files.files[_place]!), FileProblem.locked);
        // That was this file. The next one is as usual.
        await app.tapText('OK');
        await app.tapText('Save or get data');
        expect(find.text(_off), findsOneWidget);
      });
    }

    for (final isInRow in [false, true]) {
      testWidgets('"No password" on purpose is enough, '
          '${isInRow ? 'in the row' : 'when saving'}', (tester) async {
        final (app, files) = await restart(tester);
        await app.systemBack();
        await app.tapText(isInRow ? 'Password' : 'Save the file');
        if (isInRow) {
          await app.tapText('No password');
          expect(find.text(_off), findsOneWidget);
          await app.tapAndWait('Save the file', _saved);
        } else {
          await app.tapAndWait('No password', _saved);
        }
        expect(problemOf(files.files[_place]!), isNull);
      });
    }

    testWidgets('and without a password only if somebody says so', (
      tester,
    ) async {
      final (app, files) = await restart(tester);
      await app.tapAndWait('No password', _saved);
      expect(problemOf(files.files[_place]!), isNull);
    });
  });

  testWidgets('a file with a password that another app hands over', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final app = CookingTester(tester);
    await app.start();
    final open = await app.chiliFile();
    final locked = (await tester.runAsync(
      () => encodeLockedDataFile(decodeDataFile(open), _password),
    ))!;
    final before = await everythingIn(app);
    await app.openFile(files, locked, _asks);
    expect(find.byType(ReceivePage), findsOneWidget);
    await app.answer('chili', _wrong);
    expect(await everythingIn(app), before);
    await app.answer(_password, 'Chili con carne');
    await app.tapText('Keep it');
    expect(await app.recipeNames(), ['Chili con carne']);
  });

  testWidgets('a locked file that is damaged is told before any question', (
    tester,
  ) async {
    final (app, files) = await start(tester);
    await app.setPassword('green tea');
    await app.tapAndWait('Save the file', _saved);
    await app.tapText('OK');
    await app.tapText('Save or get data');
    final good = files.files[_place]!;
    files.files[_place] = good.sublist(0, good.length - 9);
    await app.tapAndWait('Get data from a file', 'We can’t read this file');
    expect(find.text('Nothing on your phone was changed.'), findsOneWidget);
  });
}
