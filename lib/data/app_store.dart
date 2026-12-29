// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqflite.dart';

import '../platform/no_backup_folder.dart';
import 'app_database.dart';
import 'database_file.dart';
import 'device_id.dart';
import 'store_exception.dart';

Future<AppDatabase>? _opening;

/// Opens the user's data on the phone. All callers get the same store, which
/// stays open as long as the app runs; after a failure the next call tries
/// again. [whenLost] matters only after [StoreProblem.lost] or
/// [StoreProblem.damaged].
Future<AppDatabase> openAppDatabase({WhenLost whenLost = WhenLost.report}) {
  final running = _opening;
  if (running != null) return running;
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
