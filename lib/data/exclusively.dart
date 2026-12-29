// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import 'store_exception.dart';

/// Runs [action] in a transaction that nothing else can read or write beside.
/// Waits a while if another connection is in one.
Future<T> exclusively<T>(
  Database db,
  Future<T> Function(Transaction txn) action,
) {
  var begun = false;
  return whenFree(
    () => db.transaction((txn) {
      begun = true;
      return action(txn);
    }, exclusive: true),
    mayRepeat: () => !begun,
  );
}

/// Repeats [action] while another connection holds the database.
Future<T> whenFree<T>(
  Future<T> Function() action, {
  bool Function()? mayRepeat,
}) async {
  final waiting = Stopwatch()..start();
  while (true) {
    try {
      return await action();
    } on DatabaseException catch (error) {
      if (!isBusy(error) ||
          waiting.elapsed > const Duration(seconds: 15) ||
          mayRepeat?.call() == false) {
        rethrow;
      }
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}
