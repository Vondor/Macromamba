// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/day_store.dart';
import '../data/pot_store.dart';
import '../data/store_exception.dart';

/// What was eaten today, as the tab My day shows it.
class Today extends ChangeNotifier {
  Today(AppDatabase store, {this.now = DateTime.now})
    : _store = DayStore(store);

  final DayStore _store;
  final DateTime Function() now;

  /// The calendar day that was read last, or was to be read.
  String? _date;
  Day? _day;
  StoreProblem? _problem;
  var _asked = 0;
  var _isDisposed = false;

  /// Whether it is known what was eaten, or that it can't be read.
  bool get isLoaded => _day != null || _problem != null;

  /// Null if it can't be read. It never looks like a day without entries.
  Day? get day => _problem == null ? _day : null;

  /// Whether anything was ever logged, or it can't be read whether.
  bool get hasEntries => switch (_day) {
    _ when _problem != null => true,
    final day? => day.entries.isNotEmpty || day.hasOthers,
    null => false,
  };

  /// Why it could not be read. [load] tries again.
  StoreProblem? get problem => _problem;

  Future<void> load() async {
    final asked = ++_asked;
    final date = _date = storedDay(now().toLocal());
    Day? day;
    StoreProblem? problem;
    try {
      day = await _store.read(date);
    } catch (error) {
      problem = asStoreException(error).problem;
    }
    if (asked != _asked || _isDisposed) return;
    _day = day;
    _problem = problem;
    notifyListeners();
  }

  /// Whether by now it is another day than the one shown. [load] reads it.
  bool get isOver => storedDay(now().toLocal()) != _date;

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
