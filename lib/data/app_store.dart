// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqflite.dart';

import '../platform/no_backup_folder.dart';
import 'app_database.dart';
import 'device_id.dart';

/// Opens the user's data on the phone.
Future<AppDatabase> openAppDatabase() async => AppDatabase.open(
  factory: databaseFactory,
  path: '${await getDatabasesPath()}/macromamba.db',
  idFile: DeviceIdFile(await noBackupFolder()),
);
