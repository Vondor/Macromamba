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

  testWidgets('the check types into the search page', (tester) async {
    // Opened outside of the test's own time, so it is there at once.
    await tester.runAsync(() async => openFoodCatalogue('en'));
    await checkSearchPage(tester.pumpWidget, tester.pump, limit: _patient);
    expect(tester.takeException(), isNull);
  });
}

/// How fast it is only counts on a phone.
const _patient = Duration(seconds: 5);
