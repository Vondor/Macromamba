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

/// How long to leave the database to others before the next try.
///
/// On Android all connections share one thread, also those of another engine in
/// the same process, and a try blocks it for 2.5 seconds. Only in these pauses
/// can whoever holds the database get on and finish. With 20 ms a transaction
/// of 60 statements took longer than the limit below.
const _pause = Duration(milliseconds: 250);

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
    await Future<void>.delayed(_pause);
  }
}
