// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Since the first test version (step M2.10) somebody's meals lie in these
/// tables. So a version of the format never changes any more, not even by a
/// space: a change is a new migration (docs/DATA_FORMAT.md, "Adding a version").
void main() {
  for (var version = 1; version <= migrations.length; version++) {
    test('version $version of the data format is as it was handed out', () async {
      // Without opening the store, which writes what only the newest has.
      final db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      addTearDown(db.close);
      for (final migration in migrations.sublist(0, version)) {
        await db.transaction(migration);
      }
      final rows = await db.rawQuery(
        'SELECT sql FROM sqlite_master WHERE sql IS NOT NULL ORDER BY type, name',
      );
      final schema = rows.map((row) => '${row['sql']};\n').join('\n');

      final stored = File('test/data/schema_v$version.sql');
      if (!stored.existsSync()) {
        fail(
          'A new version? Then store its tables in ${stored.path}:\n$schema',
        );
      }
      expect(
        // Without the lines of its header.
        stored
            .readAsLinesSync()
            .skipWhile((it) => it.startsWith('--'))
            .join('\n'),
        schema.trimRight(),
        reason:
            'Tables that people already have were changed. Undo that and add a '
            'migration instead; never change ${stored.path}.',
      );
    });
  }
}
