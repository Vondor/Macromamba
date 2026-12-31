// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/today.dart';
import 'package:macromamba/data/app_database.dart';

/// Answers each question about a day's entries when it is told to.
class _SlowStore implements AppDatabase {
  final asked = <Completer<List<Map<String, Object?>>>>[];

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) {
    if (sql.contains('has_others')) {
      return Future.value([
        {'has_others': 0},
      ]);
    }
    asked.add(Completer());
    return asked.last.future;
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

Map<String, Object?> _entry(String name) => {
  'id': name,
  'day': '2027-03-03',
  'time': '12:00',
  'kind': 'number',
  'unit': 'kcal',
  'name': name,
  'nutrients': '{}',
};

void main() {
  late _SlowStore store;
  late Today today;

  setUp(() {
    store = _SlowStore();
    today = Today(store);
  });

  List<String>? shown() => today.day?.entries.map((it) => it.name).toList();

  test('an older answer that comes later is not shown', () async {
    final older = today.load();
    final newer = today.load();
    store.asked[1].complete([_entry('Soup'), _entry('Chili')]);
    await newer;
    expect(shown(), ['Soup', 'Chili']);
    store.asked[0].complete([_entry('Soup')]);
    await older;
    expect(shown(), ['Soup', 'Chili']);
  });

  test('nor one that failed', () async {
    final older = today.load();
    final newer = today.load();
    store.asked[1].complete([_entry('Soup')]);
    await newer;
    store.asked[0].completeError(StateError('made up'));
    await older;
    expect(today.problem, isNull);
    expect(shown(), ['Soup']);
  });
}
