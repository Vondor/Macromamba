// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/day_store.dart';
import '../data/store_exception.dart';
import '../data/week.dart';
import '../domain/calendar.dart';

/// What was eaten on the day that the tab My day shows. That is today, whichever
/// day that is by now, unless somebody has opened another one, which stays.
class ShownDay extends ChangeNotifier {
  ShownDay(AppDatabase store, {this.now = DateTime.now})
    : _store = DayStore(store);

  final DayStore _store;
  final DateTime Function() now;

  /// Whoever adds something to an earlier day changes the time only if it
  /// matters to them.
  static const laterTime = '12:00';

  /// The other day that is open, or null for today. It is an earlier one, or one
  /// to come on which something was logged while the phone's clock was ahead.
  String? _other;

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
  String get date => _other ?? _today;
  bool get isToday => _other == null;

  /// Whether the day has not begun. Nothing new is logged there.
  bool get isToCome => date.compareTo(_today) > 0;

  /// When something was eaten that is added to the shown day: null for now, or a
  /// time on the earlier day, [last] if that is known.
  DayTime? timeFor([String? last]) => switch (_other) {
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

  /// Shows [day]. One that has not come yet is taken for today, unless
  /// [isToCome] says that it is meant.
  Future<void> open(
    String day, {
    bool isFromWeeks = false,
    bool isToCome = false,
  }) {
    _isFromWeeks = isFromWeeks;
    _today = today;
    final order = day.compareTo(_today);
    _other = order < 0 || isToCome && order > 0 ? day : null;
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

  /// The first day up to today on which something was logged, or null.
  Future<String?> readFirst() => _store.readFirst(today);

  /// The days to come on which something is logged, the next one first.
  Future<List<String>> readToCome() => _store.readToCome(today);

  Future<void> openToday() => open(today);

  Future<void> load() async {
    final asked = ++_asked;
    if (_other == null) _today = today;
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
  /// open as long as it is one, and so does one to come.
  bool follow() {
    final before = date;
    final now = today;
    if (now == _today) return false;
    final wasToCome = isToCome;
    _today = now;
    if (_other case final day?) {
      final order = day.compareTo(now);
      if (order == 0 || order > 0 && !wasToCome) _other = null;
    }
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
