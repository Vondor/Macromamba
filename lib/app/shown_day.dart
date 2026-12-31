// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/day_store.dart';
import '../data/store_exception.dart';
import '../data/week.dart';
import '../domain/calendar.dart';

/// What was eaten on the day that the tab My day shows. That is today, whichever
/// day that is by now, unless somebody has opened an earlier one, which stays.
class ShownDay extends ChangeNotifier {
  ShownDay(AppDatabase store, {this.now = DateTime.now})
    : _store = DayStore(store);

  final DayStore _store;
  final DateTime Function() now;

  /// Whoever adds something to an earlier day changes the time only if it
  /// matters to them.
  static const laterTime = '12:00';

  /// The earlier day that is open, or null for today.
  String? _earlier;

  /// The day that was today when [follow] or [load] looked last.
  late String _today = today;

  /// The one that was read last, or was to be read.
  String? _date;
  Day? _day;
  StoreProblem? _problem;
  var _asked = 0;
  var _isDisposed = false;

  /// By the phone's clock at this moment.
  String get today => dayTimeOf(now()).day;

  /// The calendar day that is shown.
  String get date => _earlier ?? _today;
  bool get isToday => _earlier == null;

  /// When something was eaten that is added to the shown day: null for now, or a
  /// time on the earlier day, [last] if that is known.
  DayTime? timeFor([String? last]) => switch (_earlier) {
    final day? => (day: day, time: last ?? laterTime),
    null => null,
  };

  /// Whether it is known what was eaten, or that it can't be read.
  bool get isLoaded => _date == date && (_day != null || _problem != null);

  /// Whether that was so for any day before.
  bool get wasLoaded => _day != null || _problem != null;

  /// Null if it can't be read. It never looks like a day without entries.
  Day? get day => _problem == null && _date == date ? _day : null;

  /// Whether anything was ever logged, or it can't be read whether.
  bool get hasEntries => switch (_day) {
    _ when _problem != null => true,
    final day? => day.entries.isNotEmpty || day.hasOthers,
    null => false,
  };

  /// Why it could not be read. [load] tries again.
  StoreProblem? get problem => _problem;

  /// Whether the day was opened from the weeks, where the way back leads.
  bool get isFromWeeks => _isFromWeeks;
  var _isFromWeeks = false;

  /// Shows [day]. One that has not come yet is taken for today.
  Future<void> open(String day, {bool isFromWeeks = false}) {
    _isFromWeeks = isFromWeeks;
    _today = today;
    _earlier = day.compareTo(_today) < 0 ? day : null;
    notifyListeners();
    return load();
  }

  /// Those of the [days], in their order, on which something is logged. Throws if
  /// that can't be read.
  Future<Set<String>> readLogged(List<String> days) =>
      _store.readLogged(days.first, days.last);

  /// The weeks from the one of [first] to that of [last], each by its Monday.
  /// Throws if they can't be read.
  Future<Map<String, Week>> readWeeks(String first, String last) async {
    final to = weekOf(last);
    final days = await _store.readDays(weekOf(first), dayAfter(to, 6));
    return {
      for (var it = weekOf(first); it.compareTo(to) <= 0; it = dayAfter(it, 7))
        it: Week(it, days, today: today),
    };
  }

  /// The first day on which something was logged, or null.
  Future<String?> readFirst() => _store.readFirst();

  Future<void> openToday() => open(today);

  Future<void> load() async {
    final asked = ++_asked;
    if (_earlier == null) _today = today;
    final date = this.date;
    Day? day;
    StoreProblem? problem;
    try {
      day = await _store.read(date);
    } catch (error) {
      problem = asStoreException(error).problem;
    }
    if (asked != _asked || _isDisposed) return;
    _date = date;
    _day = day;
    _problem = problem;
    notifyListeners();
  }

  /// Looks at the clock. Returns whether another day is shown now, which is read
  /// then: today has become another one, also after a trip. An earlier day stays
  /// open as long as it is one.
  bool follow() {
    final before = date;
    final now = today;
    if (now == _today) return false;
    _today = now;
    if (_earlier case final day? when day.compareTo(now) >= 0) _earlier = null;
    // The names of the days change, also if the day doesn't.
    notifyListeners();
    if (date == before) return false;
    load();
    return true;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
