// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tools/ci/store_check.dart';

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
}

/// How fast it is only counts on a phone.
const _patient = Duration(seconds: 5);
