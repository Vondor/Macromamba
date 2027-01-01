// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tools/ci/store_check.dart';
import 'store_helper.dart';

/// The check that CI runs on real Androids, here with the SQLite of the tests,
/// so that a new table or column without a value in it is noticed early.
void main() {
  test('the check for real phones passes, and can fail', () async {
    final folder = Directory.systemTemp.createTempSync('mm-store-check');
    addTearDown(() => folder.deleteSync(recursive: true));
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('io.github.vondor.macromamba/files'),
          (call) async => '${folder.path}/no_backup',
        );
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(folder.path);

    expect(
      await storeCheck(limit: _patient),
      matches(
        RegExp(
          r'^STORE CHECK OK, foods ready after \d+ ms, '
          r'search ready after \d+ ms more, slowest search \d+ ms$',
        ),
      ),
    );
    // The app's store is closed by now.
    expect(
      await storeCheck(limit: _patient),
      startsWith('STORE CHECK FAILED: '),
    );
  });

  test(
    'the check notices a store that an unfinished write keeps locked',
    () async {
      databaseFactory = databaseFactoryFfi;
      final folder = Directory.systemTemp.createTempSync('mm-left');
      final afterwards = Directory.systemTemp.createTempSync('mm-left-after');
      addTearDown(() => afterwards.deleteSync(recursive: true));
      // The write never ends, so its connection stays open until the tests end.
      addTearDown(() => folder.deleteSync(recursive: true));

      expect(await leaveWrite(folder), isTrue);
      expect(await leaveWrite(folder), isFalse);
      // As if the connection were gone: what it has written is undone.
      Directory('${afterwards.path}/left').createSync();
      for (final file in Directory(
        '${folder.path}/left',
      ).listSync().whereType<File>()) {
        final name = file.uri.pathSegments.last;
        file.copySync('${afterwards.path}/left/$name');
      }
      await checkLeftWrite(afterwards);
      // Still there, as with sqflite alone after Android ended the activity.
      await expectLater(
        checkLeftWrite(folder),
        throwsA(predicate(isBusy, 'is locked')),
      );
      File('${folder.path}/left/note').writeAsStringSync('0');
      await expectLater(checkLeftWrite(folder), throwsStateError);
    },
    timeout: const Timeout(Duration(seconds: 90)),
  );

  test('only slowness is measured again, three times at most', () async {
    var rounds = 0;
    Future<int> measure(int slowRounds) => inTime(() async {
      rounds++;
      if (rounds <= slowRounds) throw TooSlow('round $rounds');
      return rounds;
    });
    expect(await measure(0), 1);
    rounds = 0;
    expect(await measure(2), 3);
    rounds = 0;
    await expectLater(measure(3), throwsA(isA<TooSlow>()));
    expect(rounds, 3);
    rounds = 0;
    await expectLater(
      inTime<void>(() async {
        rounds++;
        throw StateError('a wrong answer');
      }),
      throwsStateError,
    );
    expect(rounds, 1);
  });

  testWidgets('the check types into the search page', (tester) async {
    // Opened outside of the test's own time, so it is there at once.
    await tester.runAsync(() async => openFoodCatalogue('en'));
    Future<void> frame([Duration pause = Duration.zero]) => tester.pump(pause);
    final times = await checkSearchPage(
      tester.pumpWidget,
      frame,
      limit: _patient,
    );
    // Every part is told, so that a slow one can be seen in the log of CI.
    expect(
      times,
      matches(
        RegExp(
          r'^first key: (search \d+ ms, build and layout \d+ ms, waiting \d+ '
          r'ms); slowest of all keys: search [1-9]\d* ms, '
          r'build and layout [1-9]\d* ms, waiting \d+ ms; '
          r'slowest key with a typical drawing: [1-9]\d* ms$',
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // The whole wait is judged.
    await expectLater(
      checkSearchPage(tester.pumpWidget, frame, limit: Duration.zero),
      throwsA(
        isA<TooSlow>().having(
          (error) => error.message,
          'message',
          contains(' ms before drawing, not 0 '),
        ),
      ),
    );
  });

  test('1,000 recipes go through a file with a password, and a password that '
      'Android does not put together is noticed', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final folder = Directory.systemTemp.createTempSync('mm-locked');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfi;
    await openFoodCatalogue('en');
    await (await openStore(folder)).close();
    await fillWithRecipes(storeFile(folder).path);
    final store = await openStore(folder);
    addTearDown(store.close);
    var password = typedTogether;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('io.github.vondor.macromamba/files');
    messenger.setMockMethodCallHandler(channel, (call) async => password);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    expect(
      await checkLockedFile(store, limit: const Duration(minutes: 1)),
      matches(RegExp(r'^\d{7} bytes locked in \d+ ms and opened in \d+ ms$')),
    );
    await expectLater(
      checkLockedFile(store, limit: Duration.zero),
      throwsA(isA<TooSlow>()),
    );
    password = typedApart;
    await expectLater(
      checkLockedFile(store),
      throwsA(allOf(isA<StateError>(), isNot(isA<TooSlow>()))),
    );
  });

  testWidgets('1,000 recipes: the list opens within a second and scrolls to '
      'the end', (tester) async {
    final folder = Directory.systemTemp.createTempSync('mm-many');
    addTearDown(() => folder.deleteSync(recursive: true));
    databaseFactory = databaseFactoryFfi;
    final store = (await tester.runAsync(() async {
      await openFoodCatalogue('en');
      await (await openStore(folder)).close();
      await fillWithRecipes(storeFile(folder).path);
      return openStore(folder);
    }))!;
    addTearDown(() => tester.runAsync(store.close));
    // The store answers outside of the test's own time.
    Future<void> frame([Duration pause = Duration.zero]) async {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
      await tester.pump(pause);
    }

    Future<String> check({
      Duration opening = openingLimit,
      Duration scrolling = _patient,
    }) => checkRecipesPage(
      store,
      tester.pumpWidget,
      frame,
      opening: opening,
      scrolling: scrolling,
    );
    // As on the emulators: slowness of the computer is no fault of the app.
    expect(
      await inTime(check),
      matches(
        RegExp(
          r'^1000 recipes opened after \d+ ms, build and layout of \d{3,} '
          r'frames while scrolling: typical \d+ ms, slowest \d+ ms$',
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // Both times are judged.
    await expectLater(check(opening: Duration.zero), throwsA(isA<TooSlow>()));
    await expectLater(check(scrolling: Duration.zero), throwsA(isA<TooSlow>()));

    await tester.runAsync(() => putInFolders(store));
    Future<String> folders({Duration opening = openingLimit}) =>
        checkFolders(store, tester.pumpWidget, frame, opening: opening);
    expect(
      await inTime(folders),
      matches(RegExp(r'^the same in 50 folders after \d+ ms$')),
    );
    await expectLater(folders(opening: Duration.zero), throwsA(isA<TooSlow>()));
    // What else the pages read, such as the pots, comes to its end too.
    for (var i = 0; i < 200; i++) {
      await frame();
    }
  });
}

/// How fast it is only counts on a phone.
const _patient = Duration(seconds: 5);
