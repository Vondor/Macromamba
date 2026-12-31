// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/shown_day.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/week.dart';
import 'package:macromamba/domain/calendar.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../screens/week_harness.dart';
import 'store_helper.dart';

/// The entries of one day are not in any format we know.
class _BrokenStore implements AppDatabase {
  _BrokenStore(this.real, this.day);

  final AppDatabase real;
  final String day;

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async => [
    for (final row in await real.select(sql, arguments))
      row['day'] == day ? {...row, 'nutrients': '{"kcal":"many"}'} : row,
  ];

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// The weeks with the real store in a real file.
void main() {
  late Directory folder;
  late AppDatabase db;
  late DateTime clock;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('macromamba-week');
    db = await openStore(folder);
    clock = DateTime(2026, 12, 31, 13);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  ShownDay shownDay([String? broken]) => ShownDay(
    broken == null ? db : _BrokenStore(db, broken),
    now: () => clock,
  );
  Future<Week> week(String monday, {String? broken}) async =>
      (await shownDay(broken).readWeeks(monday, monday))[monday]!;

  Nutrients values(num? calories, [num? protein]) => Nutrients({
    if (calories != null) Nutrient.calories: Amount.known(calories.toDouble()),
    if (protein != null) Nutrient.protein: Amount.known(protein.toDouble()),
  });

  Future<String> eat(
    String day,
    num? calories, {
    num? protein,
    String time = '12:00',
  }) => DayStore(db).add(
    Eaten.food(
      source: 'basic',
      key: 'X',
      name: 'Something',
      per100Grams: values(calories, protein),
      grams: 100,
    ),
    (day: day, time: time),
  );

  List<DayState> states(Week week) => [for (final it in week.days) it.state];

  test('1,905, unknown, 2,020, 1,980, 2,960, nothing and 2,140 make 2,201 over '
      '5 days', () async {
    await eat('2026-12-21', 1905);
    await eat('2026-12-22', 2310);
    await eat('2026-12-22', null);
    await eat('2026-12-23', 2020);
    await eat('2026-12-24', 1980);
    await eat('2026-12-25', 2960);
    await eat('2026-12-27', 2140);
    final it = await week('2026-12-21');
    expect(it.average(Nutrient.calories), (
      amount: Amount.known(2201),
      days: 5,
    ));
    expect(states(it), [
      DayState.complete,
      DayState.atLeast,
      DayState.complete,
      DayState.complete,
      DayState.complete,
      DayState.nothing,
      DayState.complete,
    ]);
    expect(it.days[1].calories, Amount.atLeast(2310));
    // A day without entries has no number at all.
    expect(it.days[5].calories, const Amount.unknown());
    expect(it.incomplete(Nutrient.calories), ['2026-12-22']);
  });

  test('today does not count before midnight, nor on another clock', () async {
    await eat('2026-12-30', 2000);
    await eat('2026-12-31', 500);
    var it = await week('2026-12-28');
    expect(it.average(Nutrient.calories)!.days, 1);
    expect(it.hasToday, isTrue);
    expect(states(it).skip(2), [
      DayState.complete,
      DayState.today,
      DayState.toCome,
      DayState.toCome,
      DayState.toCome,
    ]);
    clock = DateTime(2026, 12, 31, 23, 59, 59);
    expect((await week('2026-12-28')).average(Nutrient.calories)!.days, 1);
    clock = DateTime(2027);
    it = await week('2026-12-28');
    expect(it.average(Nutrient.calories), (
      amount: Amount.known(1250),
      days: 2,
    ));
    expect(it.hasToday, isFalse);
    // After a trip to the west it is the last day of the year again.
    clock = DateTime(2026, 12, 31, 18);
    expect((await week('2026-12-28')).average(Nutrient.calories)!.days, 1);
  });

  test(
    'a meal of which only the calories are known counts for them alone',
    () async {
      await eat('2026-12-21', 2000, protein: 100);
      await eat('2026-12-22', 1000, protein: 50);
      await DayStore(db).add(Eaten.number('Restaurant', 1000), (
        day: '2026-12-22',
        time: '19:00',
      ));
      final it = await week('2026-12-21');
      expect(it.average(Nutrient.calories), (
        amount: Amount.known(2000),
        days: 2,
      ));
      expect(it.average(Nutrient.protein), (
        amount: Amount.known(100),
        days: 1,
      ));
      expect(it.incomplete(Nutrient.calories), isEmpty);
      expect(it.incomplete(Nutrient.protein), ['2026-12-22']);
      // Nobody has said anything about fat on any day.
      expect(it.average(Nutrient.fat)!.amount, const Amount.unknown());
    },
  );

  test('nothing but unknown is never 0', () async {
    await eat('2026-12-22', null);
    final it = await week('2026-12-21');
    expect(it.days[1].state, DayState.unknown);
    expect(it.average(Nutrient.calories)!.amount, const Amount.unknown());
    expect((await week('2026-12-14')).average(Nutrient.calories), isNull);
    // "At least 0" says nothing.
    await eat('2026-12-22', 0);
    expect((await week('2026-12-21')).days[1].state, DayState.unknown);
    // But a true 0 is known.
    await eat('2026-12-23', 0);
    expect((await week('2026-12-21')).days[2], (
      day: '2026-12-23',
      state: DayState.complete,
      calories: Amount.known(0),
    ));
  });

  test('a day that can’t be read gives its week no average, and leaves the '
      'others alone', () async {
    await eat('2026-12-22', 1000);
    await eat('2026-12-23', 1000);
    await eat('2026-12-16', 1000);
    final it = await week('2026-12-21', broken: '2026-12-22');
    expect(it.isUnread, isTrue);
    expect(it.days[1].state, DayState.unread);
    expect(it.days[2].calories, Amount.known(1000));
    expect(it.average(Nutrient.calories), isNull);
    expect(
      (await week(
        '2026-12-14',
        broken: '2026-12-22',
      )).average(Nutrient.calories)!.days,
      1,
    );
  });

  test('so does today, as the page says for every such day', () async {
    await eat('2026-12-30', 1000);
    await eat('2026-12-31', 1000);
    final it = await week('2026-12-28', broken: '2026-12-31');
    expect(it.days[3].state, DayState.unread);
    expect(it.average(Nutrient.calories), isNull);
  });

  test('what was removed is in no week', () async {
    await eat('2026-12-22', 1000);
    final store = DayStore(db);
    await store.remove((await store.read('2026-12-22')).entries.single);
    expect((await week('2026-12-21')).days[1].state, DayState.nothing);
    expect(await store.readFirst(), isNull);
  });

  test('the week of 28 December goes on into the new year, and 29 February has '
      'its place', () async {
    await eat('2026-12-28', 1000);
    await eat('2027-01-03', 3000);
    await eat('2028-02-29', 1500);
    clock = DateTime(2028, 3, 10, 9);
    final it = await week('2026-12-28');
    expect(it.average(Nutrient.calories), (
      amount: Amount.known(2000),
      days: 2,
    ));
    expect(it.days.last.day, '2027-01-03');
    final leap = await week('2028-02-28');
    expect(leap.days[1].calories, Amount.known(1500));
    expect(leap.days.last.day, '2028-03-05');
  });

  test('a bar, the open day and the month agree for 400 days', () async {
    await fillDays(db, 400, 4);
    final shown = shownDay();
    final store = DayStore(db);
    final first = (await shown.readFirst())!;
    expect(daysBetween(first, '2026-12-31'), 399);
    final weeks = await shown.readWeeks(first, '2026-12-31');
    final logged = {
      for (
        var month = monthOf(first);
        month.compareTo('2026-12-31') <= 0;
        month = monthAfter(month)
      )
        ...await shown.readLogged(daysOfMonth(month)),
    };
    var gaps = 0, open = 0;
    for (
      var day = first;
      day.compareTo('2026-12-31') <= 0;
      day = dayAfter(day, 1)
    ) {
      final bar = weeks[weekOf(day)]!.days.singleWhere((it) => it.day == day);
      final page = await store.read(day);
      expect(bar.calories, page.total[Nutrient.calories], reason: day);
      expect(page.entries.isNotEmpty, logged.contains(day), reason: day);
      if (page.entries.isEmpty) {
        expect(bar.state, DayState.nothing);
        gaps++;
      }
      if (bar.state == DayState.atLeast) open++;
    }
    expect(gaps, 31);
    expect(open, greaterThan(30));
  });

  test('a year with 20 entries a day is read within a second', () async {
    await fillDays(db, 365, 20);
    final shown = shownDay();
    Future<int> time(Future<Object?> Function() read) async {
      final watch = Stopwatch()..start();
      await read();
      return watch.elapsedMilliseconds;
    }

    final times = {
      'nine weeks': await time(() async {
        await shown.readFirst();
        return shown.readWeeks('2026-11-02', '2026-12-31');
      }),
      'a day': await time(() => shown.open('2026-06-15')),
      'a month': await time(() => shown.readLogged(daysOfMonth('2026-06-01'))),
      'all of the year': await time(
        () => shown.readWeeks('2026-01-01', '2026-12-31'),
      ),
    };
    printOnFailure('$times');
    // ignore: avoid_print
    if (Platform.environment.containsKey('SHOW_TIMES')) print(times);
    expect(times.values, everyElement(lessThan(1000)));
  });
}
