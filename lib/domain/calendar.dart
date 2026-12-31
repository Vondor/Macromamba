// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// Calculates with calendar days as they are stored, such as 2026-03-01. It
/// counts days on the calendar and never hours: some days have 23 or 25 of them,
/// and the phone can be in another time zone tomorrow.
library;

/// The first day that can be opened. Nobody looks for one before it.
const firstDay = '2000-01-01';

/// [day] as a date, only for its parts and for formatting it. UTC has no days
/// with missing hours.
DateTime dateOf(String day) => DateTime.parse('${day}T00:00Z');

String _dayOf(DateTime date) =>
    '${'${date.year}'.padLeft(4, '0')}-'
    '${'${date.month}'.padLeft(2, '0')}-${'${date.day}'.padLeft(2, '0')}';

/// The day [count] days after [day], or before it if that is negative.
String dayAfter(String day, [int count = 1]) {
  final date = dateOf(day);
  return _dayOf(DateTime.utc(date.year, date.month, date.day + count));
}

/// How many days [day] is after [other].
int daysBetween(String other, String day) =>
    dateOf(day).difference(dateOf(other)).inDays;

/// The Monday on or before [day]. In all languages of the app a week begins on
/// Monday; the test of this file has the reasons.
String weekOf(String day) =>
    dayAfter(day, DateTime.monday - dateOf(day).weekday);

/// The seven days of the week that begins with [monday].
List<String> daysOfWeek(String monday) => [
  for (var i = 0; i < 7; i++) dayAfter(monday, i),
];

/// The first of the month of [day].
String monthOf(String day) => '${day.substring(0, 8)}01';

/// The first of the month [count] months after that of [day].
String monthAfter(String day, [int count = 1]) {
  final date = dateOf(day);
  return _dayOf(DateTime.utc(date.year, date.month + count));
}

/// All days of the month of [day].
List<String> daysOfMonth(String day) {
  final first = monthOf(day);
  return [
    for (var i = 0; i < daysBetween(first, monthAfter(first)); i++)
      dayAfter(first, i),
  ];
}
