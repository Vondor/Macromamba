// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// `dart run` compiles the native code of the packages anew whenever the PATH or
// the like is another one than last time, and waits while another process does.
// That takes 40 seconds and more, and a test has 30 without this.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/calendar.dart';

void main() {
  test('29 February is there in leap years only', () {
    expect(dayAfter('2028-02-28'), '2028-02-29');
    expect(dayAfter('2028-02-29'), '2028-03-01');
    expect(dayAfter('2028-03-01', -1), '2028-02-29');
    expect(dayAfter('2027-02-28'), '2027-03-01');
    expect(daysOfMonth('2028-02-14'), hasLength(29));
    expect(daysOfMonth('2027-02-14'), hasLength(28));
    expect(monthAfter('2028-01-31'), '2028-02-01');
    expect(daysOfWeek('2028-02-28'), [
      '2028-02-28',
      '2028-02-29',
      '2028-03-01',
      '2028-03-02',
      '2028-03-03',
      '2028-03-04',
      '2028-03-05',
    ]);
  });

  test('one week goes over the end of the year', () {
    for (final day in [
      '2026-12-28',
      '2026-12-31',
      '2027-01-01',
      '2027-01-03',
    ]) {
      expect(weekOf(day), '2026-12-28');
    }
    expect(weekOf('2027-01-04'), '2027-01-04');
    expect(daysOfWeek('2026-12-28').last, '2027-01-03');
    expect(monthAfter('2026-12-31'), '2027-01-01');
    expect(monthAfter('2027-01-31', -1), '2026-12-01');
    expect(daysBetween('2026-12-28', '2027-01-03'), 6);
  });

  // Unicode CLDR, "weekData": Monday is the first day in Germany, Austria,
  // Switzerland, Poland and the United Kingdom, for whose languages the app is
  // made. Flutter's own table has Sunday for "en" without a country, which is
  // the United States. So the app does not ask it.
  test('each week begins on Monday', () {
    var day = '2024-01-01';
    for (var i = 0; i < 1500; i++) {
      final monday = weekOf(day);
      expect(dateOf(monday).weekday, DateTime.monday);
      expect(daysBetween(monday, day), dateOf(day).weekday - 1);
      expect(daysOfWeek(monday), contains(day));
      day = dayAfter(day);
    }
  });

  test('every day follows the one before it, wherever the phone is', () async {
    final dart =
        '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart';
    // Two of them change their clocks at midnight, so that some day has none.
    for (final zone in ['Europe/Berlin', 'Africa/Cairo', 'America/Santiago']) {
      final result = await Process.run(
        dart,
        ['run', 'test/domain/calendar_process.dart'],
        environment: {'TZ': zone},
      );
      expect(result.stdout, 'right\n', reason: '$zone ${result.stderr}');
    }
  });
}
