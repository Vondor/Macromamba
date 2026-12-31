// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/pot_store.dart' show dayTimeOf;
import '../data/store_exception.dart';
import '../data/target_store.dart';
import '../domain/targets/daily_target.dart';

/// The target of each day and what the user said about the body, as all pages
/// see them. The changes throw a [StoreException] if they could not be stored;
/// nothing has changed then.
class Targets extends ChangeNotifier {
  Targets(AppDatabase store, {this.now = DateTime.now})
    : _store = TargetStore(store);

  final TargetStore _store;
  final DateTime Function() now;

  var _all = const <(String, DailyTarget?)>[];
  var _body = const BodyData();
  StoreProblem? _problem;
  var _isLoaded = false;
  var _asked = 0;
  var _isDisposed = false;

  bool get isLoaded => _isLoaded;

  /// Why they could not be read. It never looks like having no target. [load]
  /// tries again.
  StoreProblem? get problem => _problem;

  BodyData get body => _body;

  String get _today => dayTimeOf(now()).day;

  /// The target that counts today.
  DailyTarget? get current => on(_today);

  /// The one that counted on the calendar [day], or null.
  DailyTarget? on(String day) {
    DailyTarget? target;
    for (final (from, it) in _all) {
      if (from.compareTo(day) > 0) break;
      target = it;
    }
    return target;
  }

  Future<void> load() async {
    final asked = ++_asked;
    try {
      final all = await _store.readAll();
      final body = await _store.readBody();
      if (asked != _asked || _isDisposed) return;
      _all = all;
      _body = body;
      _problem = null;
    } catch (error) {
      if (asked != _asked || _isDisposed) return;
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// [target] counts from today on, with what it was calculated from.
  Future<void> set(DailyTarget target, {BodyData? body}) async {
    await _store.set(target, from: _today, body: body);
    await load();
  }

  /// There is none from today on. The days before keep theirs. With
  /// [forgetsBody] also what the user said about the body goes.
  Future<void> remove({required bool forgetsBody}) async {
    await _store.set(
      null,
      from: _today,
      body: forgetsBody ? const BodyData() : null,
    );
    await load();
  }

  Future<void> forgetBody() async {
    await _store.forgetBody();
    await load();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
