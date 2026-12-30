// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/tables.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store_helper.dart';
import '../widgets/harness.dart';

/// With the real store and a real file.
void main() {
  setUpAll(loadFont);

  testWidgets('language, look and chart survive a restart', (tester) async {
    setPhoneLanguages(tester, [const Locale('fr')]);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final folder = Directory.systemTemp.createTempSync('macromamba');
    addTearDown(() => folder.deleteSync(recursive: true));

    late _WatchedStore store;
    Future<void> start() async {
      final opened = await tester.runAsync(() => openStore(folder));
      store = _WatchedStore(opened!);
      await tester.pumpWidget(
        MacromambaApp(
          openFoods: noFoods,
          key: UniqueKey(),
          openStore: ({WhenLost whenLost = WhenLost.report}) async => store,
        ),
      );
      await _finish(tester, store);
    }

    Future<void> tap(String text) async {
      await tester.tap(find.text(text));
      await tester.pumpAndSettle();
      await _finish(tester, store);
    }

    await start();
    await tap('More');
    await tap('Settings');
    await tap('Look');
    await tap('Dark');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    await tap('Calorie chart');
    await tap('Plate');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    await tap('Language');
    await tap('Polski');
    await tester.runAsync(store.real.close);

    await start();
    expect(find.text('Co gotujesz?'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Co gotujesz?'))).brightness,
      Brightness.dark,
    );
    expect(
      MealChartChoice.of(tester.element(find.text('Co gotujesz?'))),
      MealChart.plate,
    );
    await tester.runAsync(store.real.close);
  });
}

/// Files are read and written outside the test's own clock, so both have to
/// run in turn until nothing is under way.
Future<void> _finish(WidgetTester tester, _WatchedStore store) async {
  for (var i = 0; i < 1000 && (i < 2 || store.underWay > 0); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 5)),
    );
    await tester.pump();
  }
  expect(store.underWay, 0);
  await tester.pumpAndSettle();
}

class _WatchedStore implements AppDatabase {
  _WatchedStore(this.real);

  final AppDatabase real;
  var underWay = 0;

  Future<T> _watch<T>(Future<T> action) {
    underWay++;
    return action.whenComplete(() => underWay--);
  }

  @override
  Future<String?> readSetting(SettingKey key) => _watch(real.readSetting(key));

  @override
  Future<void> writeSetting(SettingKey key, String value) =>
      _watch(real.writeSetting(key, value));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}
