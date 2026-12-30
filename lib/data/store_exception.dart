// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:sqflite/sqlite_api.dart';

/// Why the store could not do something. The screens turn it into a text.
enum StoreProblem {
  /// The file was written by a newer version of the app. It was not touched.
  newerApp,

  /// No space left on the phone. When opening, the file may already have been
  /// created or updated; nothing the user made is lost.
  diskFull,

  /// The file is not a readable database. It was not touched; WhenLost in
  /// database_file.dart has the ways on.
  damaged,

  /// The file is gone or empty, although this phone had data. Nothing was
  /// changed; WhenLost has the ways on here too.
  lost,

  /// The copy before a migration failed, so the migration did not run.
  copyFailed,

  /// A migration failed; the data are as they were before it.
  migrationFailed,

  /// Anything else, for example a folder that cannot be written.
  other,
}

class StoreException implements Exception {
  const StoreException(this.problem, [this.cause]);

  final StoreProblem problem;

  /// For debugging only. It can hold what the user typed (sqflite puts the
  /// values of a statement into its errors), so it is never logged or shown.
  final Object? cause;

  /// Holds nothing of the user's, so it may be logged.
  @override
  String toString() {
    final detail = switch (cause) {
      final DatabaseException error => 'SQLite ${error.getResultCode()}',
      FileSystemException(:final osError?) => 'system ${osError.errorCode}',
      TimeoutException() => 'took too long',
      _ => null,
    };
    return 'StoreException: ${[problem.name, ?detail].join(', ')}';
  }
}

/// [error] as a [StoreException]; [otherwise] if its kind is not known.
StoreException asStoreException(
  Object error, [
  StoreProblem otherwise = StoreProblem.other,
]) {
  if (error is StoreException) return error;
  final problem = switch (error) {
    FileSystemException(osError: OSError(errorCode: _enospc || _edquot)) =>
      StoreProblem.diskFull,
    DatabaseException() => switch ((error.getResultCode() ?? 0) & 0xff) {
      _sqliteFull => StoreProblem.diskFull,
      _sqliteCorrupt || _sqliteNotADb => StoreProblem.damaged,
      _ => otherwise,
    },
    _ => otherwise,
  };
  return StoreException(problem, error);
}

/// Another connection holds the database.
bool isBusy(Object? error) => switch (error) {
  StoreException(:final cause) => isBusy(cause),
  DatabaseException() => ((error.getResultCode() ?? 0) & 0xff) == _sqliteBusy,
  _ => false,
};

// Linux and Android error numbers.
const _enospc = 28;
const _edquot = 122;

// https://www.sqlite.org/rescode.html
const _sqliteBusy = 5;
const _sqliteCorrupt = 11;
const _sqliteFull = 13;
const _sqliteNotADb = 26;
