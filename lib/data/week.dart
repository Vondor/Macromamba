// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/calendar.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/average.dart';
import '../domain/nutrition/nutrient.dart';
import 'day_store.dart';

/// What can be said about the calories of a day.
enum DayState {
  /// It has not begun.
  toCome,

  /// It is not over.
  today,
  nothing,
  complete,

  /// Something in it has no value, so there may be more.
  atLeast,

  /// None of it has a value.
  unknown,

  /// Its entries can't be read.
  unread,
}

/// A day of a [Week]. [calories] are unknown if there are none to show.
typedef WeekDay = ({String day, DayState state, Amount calories});

/// Seven days from a Monday on, added up from the days themselves, so that they
/// say the same as the page of each day.
final class Week {
  /// [days] has only those on which something was logged, null for one that
  /// can't be read.
  Week(this.monday, Map<String, Day?> days, {required String today})
    : days = [
        for (final day in daysOfWeek(monday)) _dayOf(day, days, today: today),
      ],
      _finished = [
        for (final day in daysOfWeek(monday))
          if (days.containsKey(day) && day.compareTo(today) < 0)
            (day, days[day]),
      ],
      hasToday = days.containsKey(today) && weekOf(today) == monday;

  static WeekDay _dayOf(
    String day,
    Map<String, Day?> days, {
    required String today,
  }) {
    final order = day.compareTo(today);
    if (order > 0) {
      return (
        day: day,
        state: DayState.toCome,
        calories: const Amount.unknown(),
      );
    }
    final it = days[day];
    final calories = it?.total[Nutrient.calories] ?? const Amount.unknown();
    return (
      day: day,
      calories: calories,
      state: switch (calories) {
        _ when !days.containsKey(day) =>
          order == 0 ? DayState.today : DayState.nothing,
        _ when it == null => DayState.unread,
        _ when order == 0 => DayState.today,
        KnownAmount() || TracesAmount() => DayState.complete,
        // "At least 0" says nothing.
        AtLeastAmount(:final value) when value > 0 => DayState.atLeast,
        _ => DayState.unknown,
      },
    );
  }

  final String monday;
  final List<WeekDay> days;

  /// Those that are over and on which something was logged.
  final List<(String, Day?)> _finished;

  /// Whether a day can't be read. A sum without it would be wrong.
  bool get isUnread => days.any((it) => it.state == DayState.unread);

  /// Whether something was logged today, and today is one of its days.
  final bool hasToday;

  /// Null if nobody can say it: no day is over on which something was logged, or
  /// one can't be read.
  DailyAverage? average(Nutrient nutrient) => isUnread
      ? null
      : averageOf([for (final (_, day) in _finished) day!.wholeOf(nutrient)]);

  /// The finished days with entries on which not all of the [nutrient] is known.
  List<String> incomplete(Nutrient nutrient) => [
    for (final (day, it) in _finished)
      if (it != null)
        if (it.wholeOf(nutrient) case AtLeastAmount() || UnknownAmount()) day,
  ];
}
