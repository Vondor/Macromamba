// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'open_helper.dart';

void main() {
  test('all callers share one store, and a failure can be repeated', () async {
    final folder = Directory.systemTemp.createTempSync('mm-app-store');
    addTearDown(() => folder.deleteSync(recursive: true));
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('io.github.vondor.macromamba/files'),
          (call) async => '${folder.path}/no_backup',
        );
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.setDatabasesPath(folder.path);
    final file = File('${folder.path}/macromamba.db')
      ..writeAsBytesSync([1, 2, 3]);

    final failed = [openAppDatabase(), openAppDatabase()];
    for (final opening in failed) {
      await expectLater(opening, throwsProblem(StoreProblem.damaged));
    }

    file.deleteSync();
    final opened = await Future.wait([openAppDatabase(), openAppDatabase()]);
    addTearDown(opened.first.close);
    expect(identical(opened.first, opened.last), isTrue);
    expect(identical(await openAppDatabase(), opened.first), isTrue);
  });
}
