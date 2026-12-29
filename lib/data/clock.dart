// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import 'exclusively.dart';

/// How long deleted things and the copy made before a migration are kept.
const keptFor = Duration(days: 28);

/// A longer step from one start of the app to the next is doubted, forwards
/// and backwards.
const _believedStep = Duration(days: 29);

/// So long the clock must have gone on after a doubted step.
const _confirmedAfter = Duration(days: 7);

/// More than this after a doubted step is another step to doubt.
const _confirmedBefore = Duration(days: 180);

/// Whether things may be erased for their age at this start of the app, and
/// notes [now] for the next start. The rule is in docs/DATA_FORMAT.md, "How 28
/// days are counted"; the bin (step M3.4) uses it too. Asking twice at one
/// start gives the same answer.
Future<bool> isClockBelieved(Database db, DateTime now) async {
  final at = now.millisecondsSinceEpoch;
  try {
    return await exclusively(db, (txn) async {
      final row = (await txn.query('clock')).firstOrNull;
      final seen = row?['seen_at'] as int? ?? at;
      final doubted = row?['doubted_at'] as int?;
      // The time since the doubted step, if it is still about that step.
      final goneOn = switch (doubted) {
        final step?
            when at >= step && at - step <= _confirmedBefore.inMilliseconds =>
          at - step,
        _ => null,
      };
      final believed =
          (at - seen).abs() <= _believedStep.inMilliseconds ||
          (goneOn ?? 0) >= _confirmedAfter.inMilliseconds;
      final values = {
        'seen_at': believed ? at : seen,
        'doubted_at': believed ? null : (goneOn == null ? at : doubted),
      };
      if (row == null) {
        await txn.insert('clock', values);
      } else {
        await txn.update('clock', values);
      }
      return believed;
    });
  } on DatabaseException {
    return false; // For example a full disk: the data can still be read.
  }
}
