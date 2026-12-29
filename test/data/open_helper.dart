// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Matcher throwsProblem(StoreProblem problem) =>
    throwsA(isA<StoreException>().having((e) => e.problem, 'problem', problem));

/// Calls [before] with the path and whether it is for writing before a file is
/// opened, and [wrap] afterwards.
class WatchedFactory implements DatabaseFactory {
  WatchedFactory(this.before, {this.wrap});

  final Future<void> Function(String path, bool forWriting) before;
  final Database Function(Database db)? wrap;

  @override
  Future<Database> openDatabase(
    String path, {
    OpenDatabaseOptions? options,
  }) async {
    await before(path, options?.readOnly != true);
    final db = await databaseFactoryFfi.openDatabase(path, options: options);
    return wrap?.call(db) ?? db;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Files beside the database that have been set aside.
List<File> setAside(File database, String end) => [
  for (final entry in database.parent.listSync().whereType<File>())
    if (entry.path.startsWith('${database.path}.') &&
        RegExp('[0-9a-f]{32}\\.$end\$').hasMatch(entry.path))
      entry,
];

/// Fails the test if a file is opened for writing, or only [path]: on Android
/// that alone can delete a damaged file.
WatchedFactory onlyReading([String? path]) =>
    WatchedFactory((opened, forWriting) async {
      if (forWriting && (path ?? opened) == opened) fail('opened for writing');
    });
