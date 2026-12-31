// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/tables.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens the store in [folder] as the app does, with a real file. Used by the
/// tests and by store_process.dart, so nothing of Flutter is in here.
Future<AppDatabase> openStore(
  Directory folder, {
  Directory? idFolder,
  List<Migration> migrations = migrations,
  CopyFile copyFile = copyToDisk,
  DateTime? now,
  DatabaseFactory? factory,
  WhenLost whenLost = WhenLost.report,
}) => AppDatabase.open(
  factory: factory ?? databaseFactoryFfi,
  path: storeFile(folder).path,
  idFile: DeviceIdFile(idFolder ?? Directory('${folder.path}/no_backup')),
  migrations: migrations,
  copyFile: copyFile,
  now: () => now ?? DateTime.now(),
  whenLost: whenLost,
);

File storeFile(Directory folder) => File('${folder.path}/macromamba.db');

/// A made-up next version that rebuilds a filled table.
Future<void> madeUpNext(Transaction db) async {
  await db.execute('ALTER TABLE recipe ADD COLUMN made_up TEXT');
  await db.execute("UPDATE recipe SET made_up = 'v2', name = name || ' v2'");
  await db.execute('CREATE TABLE made_up (id TEXT)');
}

final _nutrients = encodeNutrients({
  'ENERCC': const NutrientValue.exact(212),
  'PROT625': const NutrientValue.exact(20),
  'FE': NutrientValue.unknown,
});

/// One made-up row for every table that can be synced.
Map<SyncedTable, Map<String, Object?>> sampleRows(String recipeId) => {
  SyncedTable.device: {'name': 'Test phone'},
  SyncedTable.food: {'name': 'Minced beef', 'nutrients': _nutrients},
  SyncedTable.product: {
    'barcode': '2900000000018',
    'name': 'Example bar',
    'source': 'example',
    'fetched_at': 0,
    'nutrients': _nutrients,
  },
  SyncedTable.unitWeight: {
    'food_source': 'basic',
    'food_key': 'Q120000',
    'unit': 'tablespoon',
    'grams': 12.0,
  },
  SyncedTable.folder: {'name': 'Soups'},
  SyncedTable.recipe: {'kind': 'saved', 'name': 'Chili', 'portions': 4.0},
  SyncedTable.recipeIngredient: {
    'recipe_id': recipeId,
    'position': 1,
    'food_source': 'basic',
    'food_key': 'X000000',
    'food_name': 'Minced beef',
    'nutrients': _nutrients,
    'amount': 500.0,
    'unit': 'g',
    'grams': 500.0,
  },
  SyncedTable.pot: {
    'recipe_id': recipeId,
    'name': 'Chili',
    'cooked_on': '2026-03-01',
    'portions': 4.0,
    'ingredients': '[]',
  },
  SyncedTable.potChange: {
    'pot_id': newId(),
    'kind': 'eaten',
    'portions': 1.0,
    'day': '2026-03-01',
    'time': '18:30',
  },
  SyncedTable.dayEntry: {
    'day': '2026-03-01',
    'time': '18:30',
    'kind': 'number',
    'name': 'Restaurant',
    'unit': 'whole',
    'nutrients': _nutrients,
  },
  SyncedTable.target: {
    'valid_from': '2026-03-01',
    'goal': 'weight',
    'is_own': 0,
    'kcal_min': 1900.0,
  },
  SyncedTable.bodyData: {'age': 34, 'height_cm': 168.0},
};
