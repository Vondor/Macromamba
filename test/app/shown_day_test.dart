// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/shown_day.dart';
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
  late ShownDay shownDay;
  late DateTime clock;

  setUp(() {
    clock = DateTime(2027, 3, 3, 8);
    store = _SlowStore();
    shownDay = ShownDay(store, now: () => clock);
  });

  List<String>? shown() => shownDay.day?.entries.map((it) => it.name).toList();

  test('an older answer that comes later is not shown', () async {
    final older = shownDay.load();
    final newer = shownDay.load();
    store.asked[1].complete([_entry('Soup'), _entry('Chili')]);
    await newer;
    expect(shown(), ['Soup', 'Chili']);
    store.asked[0].complete([_entry('Soup')]);
    await older;
    expect(shown(), ['Soup', 'Chili']);
  });

  test('nor one that failed', () async {
    final older = shownDay.load();
    final newer = shownDay.load();
    store.asked[1].complete([_entry('Soup')]);
    await newer;
    store.asked[0].completeError(StateError('made up'));
    await older;
    expect(shownDay.problem, isNull);
    expect(shown(), ['Soup']);
  });

  test(
    'the day before that comes too late is not shown for this one',
    () async {
      final older = shownDay.open('2027-03-01');
      final newer = shownDay.open('2027-03-02');
      store.asked[1].complete([]);
      await newer;
      store.asked[0].complete([_entry('Soup')]);
      await older;
      expect(shownDay.date, '2027-03-02');
      expect(shown(), isEmpty);
    },
  );

  test('nothing of another day is shown while a day is read', () async {
    final first = shownDay.load();
    store.asked.single.complete([_entry('Soup')]);
    await first;
    final second = shownDay.open('2027-03-02');
    expect(shownDay.isLoaded, isFalse);
    expect(shown(), isNull);
    store.asked.last.complete([]);
    await second;
    expect(shownDay.isLoaded, isTrue);
  });

  /// Lets [action] ask for a day, which has no entries.
  Future<void> answered(void Function() action) async {
    final before = store.asked.length;
    action();
    for (final it in store.asked.skip(before)) {
      it.complete([]);
    }
    await pumpEventQueue();
  }

  test('a day to come is taken for today', () async {
    await answered(() => shownDay.open('2027-03-04'));
    expect(shownDay.date, '2027-03-03');
    expect(shownDay.isToday, isTrue);
  });

  test('at midnight today goes on, and an earlier day stays', () async {
    await answered(shownDay.load);
    clock = DateTime(2027, 3, 4);
    await answered(() => expect(shownDay.follow(), isTrue));
    expect(shownDay.date, '2027-03-04');
    await answered(() => shownDay.open('2027-03-02'));
    clock = DateTime(2027, 3, 5);
    var told = 0;
    shownDay.addListener(() => told++);
    expect(shownDay.follow(), isFalse);
    expect(shownDay.date, '2027-03-02');
    expect(told, 1, reason: 'it is no longer the day before yesterday');
  });

  test('after a trip back over midnight no day to come is open', () async {
    await answered(() => shownDay.open('2027-03-02'));
    // Now it is the evening of that day.
    clock = DateTime(2027, 3, 2, 19);
    shownDay.follow();
    expect(shownDay.isToday, isTrue);
    expect(shownDay.date, '2027-03-02');
    // Or the one before.
    clock = DateTime(2027, 3, 1, 19);
    await answered(() => expect(shownDay.follow(), isTrue));
    expect(shownDay.date, '2027-03-01');
  });

  test('something added later has its last time or noon', () async {
    await answered(shownDay.load);
    expect(shownDay.timeFor('19:15'), isNull, reason: 'it is now');
    await answered(() => shownDay.open('2027-03-02'));
    expect(shownDay.timeFor('19:15'), (day: '2027-03-02', time: '19:15'));
    expect(shownDay.timeFor(), (day: '2027-03-02', time: '12:00'));
  });

  test(
    'a day to come opens only if it is meant, and stays until it is today',
    () async {
      await answered(() => shownDay.open('2027-03-05', isToCome: true));
      expect(
        (shownDay.date, shownDay.isToday, shownDay.isToCome),
        ('2027-03-05', false, true),
      );
      clock = DateTime(2027, 3, 4, 8);
      expect(shownDay.follow(), isFalse);
      expect(shownDay.date, '2027-03-05');
      clock = DateTime(2027, 3, 5, 8);
      shownDay.follow();
      expect((shownDay.isToday, shownDay.isToCome), (true, false));
    },
  );
}
