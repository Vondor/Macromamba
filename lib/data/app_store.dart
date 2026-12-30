// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:sqflite/sqflite.dart';

import '../platform/no_backup_folder.dart';
import 'app_database.dart';
import 'database_file.dart';
import 'device_id.dart';
import 'store_exception.dart';

Future<AppDatabase>? _opening;

/// How long a page waits for the user's data before it says that they can't be
/// opened. Far more than it takes, also with a migration on a slow phone.
const _patience = Duration(seconds: 30);

/// Opens the user's data on the phone. All callers get the same store, which
/// stays open as long as the app runs; after a failure the next call tries
/// again. [whenLost] matters only after [StoreProblem.lost] or
/// [StoreProblem.damaged].
///
/// Fails if it takes longer than [patience]. The opening itself goes on, and
/// the next call waits for the same one.
Future<AppDatabase> openAppDatabase({
  WhenLost whenLost = WhenLost.report,
  Duration patience = _patience,
}) => (_opening ?? _begin(whenLost)).timeout(
  patience,
  onTimeout: () => throw StoreException(
    StoreProblem.other,
    TimeoutException(null, patience),
  ),
);

Future<AppDatabase> _begin(WhenLost whenLost) {
  final opening = _open(whenLost);
  _opening = opening;
  opening.then<void>((_) {}, onError: (_) => _opening = null);
  return opening;
}

Future<AppDatabase> _open(WhenLost whenLost) async => AppDatabase.open(
  factory: databaseFactory,
  path: '${await getDatabasesPath()}/macromamba.db',
  idFile: DeviceIdFile(await noBackupFolder()),
  whenLost: whenLost,
);
