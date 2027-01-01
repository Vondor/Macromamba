// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/stored_values.dart';
import 'package:macromamba/data/tables.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'store_helper.dart';

/// Builds all tables again without the types of the number columns. SQLite
/// then converts nothing, so the checks see the values as they are handed
/// over, as they do in SQLite 3.9.
Future<void> withoutTypes(Transaction txn) async {
  final tables = await txn.rawQuery(
    "SELECT name, sql FROM sqlite_master WHERE type = 'table'",
  );
  for (final table in tables) {
    final sql = table['sql']! as String;
    final bare = sql.replaceAll(RegExp(' (REAL|INTEGER) '), ' ');
    await txn.execute('DROP TABLE ${table['name']}');
    await txn.execute(bare);
  }
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('mm-values'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<AppDatabase> open({List<Migration>? as, DateTime? now}) async {
    final db = await openStore(folder, migrations: as ?? migrations, now: now);
    addTearDown(db.close);
    return db;
  }

  Future<Map<String, Object?>> row(
    AppDatabase db,
    SyncedTable table,
    String id,
  ) async => (await db.select('SELECT * FROM ${table.sqlName} WHERE id = ?', [
    id,
  ])).single;

  Future<String> insert(
    AppDatabase db,
    SyncedTable table, [
    Map<String, Object?> values = const {},
  ]) => db.write((c) async {
    final recipe = table == SyncedTable.recipeIngredient
        ? await c.insert(
            SyncedTable.recipe,
            sampleRows('')[SyncedTable.recipe]!,
          )
        : '';
    return c.insert(table, {...sampleRows(recipe)[table]!, ...values});
  });

  test('whole numbers are handed over as decimals where they are', () async {
    final stored = storedValues({'portions': 4, 'position': 2, 'grams': null});
    expect(stored['portions'], isA<double>());
    expect(stored['position'], isA<int>());
    expect(stored, {'portions': 4.0, 'position': 2, 'grams': null});

    final db = await open();
    final decimals = await db.select(
      'SELECT DISTINCT c.name FROM sqlite_master m, pragma_table_info(m.name) c '
      "WHERE m.type = 'table' AND c.type = 'REAL'",
    );
    expect(decimals.map((r) => r['name']).toSet(), decimalColumns);
    final whole = await db.select(
      'SELECT DISTINCT c.name FROM sqlite_master m, pragma_table_info(m.name) c '
      "WHERE m.type = 'table' AND c.type = 'INTEGER' AND m.name NOT IN "
      "('own_device', 'clock', 'setting', 'sync_state', 'version')",
    );
    expect(whole.map((r) => r['name']).toSet(), {
      ...wholeNumberColumns,
      'change_no',
      'changed_at',
      'deleted_at',
      'edited_no',
      'edited_at',
    });
  });

  test(
    'every table takes them, also in an SQLite that converts late',
    () async {
      final db = await open(as: [...migrations, withoutTypes]);
      for (final MapEntry(key: table, value: sample) in sampleRows(
        '',
      ).entries) {
        final whole = sample.map(
          (column, value) => MapEntry(
            column,
            value is double && value == value.truncateToDouble()
                ? value.toInt()
                : value,
          ),
        )..remove('recipe_id');
        final id = await insert(db, table, whole);
        await db.write((c) => c.update(table, id, {}));
      }
      final id = await insert(db, SyncedTable.recipe);
      await db.write((c) => c.update(SyncedTable.recipe, id, {'portions': 6}));
      expect(
        (await row(db, SyncedTable.recipe, id))['portions'],
        isA<double>(),
      );
    },
  );

  group('refuses', () {
    final corrected = {'kind': 'corrected', 'counted': 3, 'counted_at': 1};
    final wrong = <SyncedTable, List<Map<String, Object?>>>{
      SyncedTable.bodyData: [
        for (final age in ['much', -3, 34.5, 151]) {'age': age},
        {'weight_kg': 0},
        {'height_cm': 'tall'},
      ],
      SyncedTable.recipe: [
        {'kind': 'svaed'},
        {'portions': 0},
        {'portions': double.infinity},
        {'finished_weight_g': -1},
        {'meals_per_day': 0},
        {'meals_per_day': 1.5},
        {'is_shared': 2},
        {'note': ''},
        {'note': 5},
      ],
      SyncedTable.recipeIngredient: [
        for (final position in ['x', -1, 1.5]) {'position': position},
        {'food_source': 'shop'},
        {'nutrients': 'garbage'},
        {'grams': null},
      ],
      SyncedTable.food: [
        for (final text in ['', 'garbage', '[]', '{"FE":-1}', null, 5])
          {'nutrients': text},
      ],
      SyncedTable.product: [
        {'nutrients': 'garbage'},
        {'fetched_at': 'today'},
      ],
      SyncedTable.unitWeight: [
        {'food_source': 'shop'},
        {'unit': 'a:b'},
        {'grams': 0},
      ],
      SyncedTable.pot: [
        for (final text in ['x', '{}', '[1]', '[{"nutrients":"garbage"}]'])
          {'ingredients': text},
        {'cooked_on': '2026-02-30'},
      ],
      SyncedTable.potChange: [
        {'kind': 'lost'},
        {'portions': 0},
        {'portions': -1},
        {'kind': 'corrected'},
        {'counted': 3, 'counted_at': 1},
        {...corrected, 'counted_at': null},
        {...corrected, 'counted': -1},
      ],
      SyncedTable.dayEntry: [
        for (final day in ['2026-99-99', '2026-02-29', '2026-3-1', 'now', ''])
          {'day': day},
        for (final time in ['99:99', '24:00', '12:60', '7:30', 'noon'])
          {'time': time},
        {'kind': 'snack'},
      ],
      SyncedTable.target: [
        {'goal': 'fast'},
        {'valid_from': '2026-13-01'},
        {'is_own': 2},
      ],
    };
    for (final MapEntry(key: table, value: list) in wrong.entries) {
      test('impossible values in ${table.sqlName}', () async {
        for (final schema in [
          migrations,
          [...migrations, withoutTypes],
        ]) {
          final db = await open(as: schema);
          for (final values in list) {
            await expectLater(
              insert(db, table, values),
              throwsA(anything),
              reason: '$values',
            );
          }
          // It was the value that was wrong.
          final id = await insert(db, table);
          final change = list.first;
          await expectLater(
            db.write((c) => c.update(table, id, change)),
            throwsA(anything),
          );
          await db.close();
          for (final entry in folder.listSync()) {
            entry.deleteSync(recursive: true);
          }
        }
      });
    }

    test('every other kind of value, in every column', () async {
      final bytes = Uint8List.fromList([49, 50]);
      final db = await open();
      for (final table in SyncedTable.values) {
        final columns = await db.select(
          "SELECT name, type FROM pragma_table_info('${table.sqlName}')",
        );
        for (final column in columns) {
          final name = column['name']! as String;
          if (syncColumns.contains(name) || editColumns.contains(name)) {
            continue;
          }
          for (final value in <Object>[
            bytes,
            true,
            DateTime(2026),
            if (column['type'] == 'TEXT') ...[12, 1.5] else '12',
            if (column['type'] == 'INTEGER') 1.0,
          ]) {
            expect(
              () => storedValues({name: value}),
              throwsArgumentError,
              reason: '${table.sqlName}.$name = ${value.runtimeType}',
            );
          }
          expect(storedValues({name: null}), {name: null});
        }
      }
      await expectLater(
        insert(db, SyncedTable.food, {'name': bytes}),
        throwsArgumentError,
      );
    });

    test('columns in another spelling', () async {
      final db = await open();
      final id = await insert(db, SyncedTable.recipe);
      for (final column in [
        'Deleted_At',
        'CHANGE_NO',
        '"deleted_at"',
        '[deleted_at]',
        'deleted_at ',
        'main.deleted_at',
        ...editColumns,
      ]) {
        await expectLater(
          db.write((c) => c.update(SyncedTable.recipe, id, {column: 5})),
          throwsArgumentError,
          reason: column,
        );
      }
      expect((await row(db, SyncedTable.recipe, id))['deleted_at'], isNull);
    });

    test('reading statements that write', () async {
      final db = await open();
      await insert(db, SyncedTable.recipe);
      for (final sql in [
        "UPDATE recipe SET name = 'x'",
        ' delete FROM recipe',
        'WITH a AS (SELECT 1) DELETE FROM recipe',
        '/* SELECT */ DELETE FROM recipe',
        'PRAGMA user_version = 5',
        'SELECTED',
      ]) {
        expect(() => db.select(sql), throwsArgumentError, reason: sql);
        await expectLater(db.write((c) => c.select(sql)), throwsArgumentError);
      }
      // Only the first statement runs, or none.
      try {
        await db.select('SELECT 1; DELETE FROM recipe');
      } on DatabaseException {
        // Fine as well.
      }
      expect(await db.select('select name\nFROM recipe'), hasLength(1));
    });
  });

  group('a barcode', () {
    test('of 12 digits is the one of 13 with a 0 before it', () async {
      final db = await open();
      const product = SyncedTable.product;
      final id = await insert(db, product, {'barcode': '290000000018'});
      expect(id, 'product:0290000000018');
      expect((await row(db, product, id))['barcode'], '0290000000018');
      await expectLater(
        insert(db, product, {'barcode': '0290000000018'}),
        throwsA(isA<StoreException>()),
      );
      final food = await insert(db, SyncedTable.food, {
        'barcode': '290000000018',
      });
      expect(
        (await row(db, SyncedTable.food, food))['barcode'],
        storedBarcode('290000000018'),
      );
      // Eight digits are a code of their own.
      expect(storedBarcode('02900001'), '02900001');
    });

    test('is made of digits, in the table as well', () async {
      final db = await open();
      await insert(db, SyncedTable.food);
      await insert(db, SyncedTable.product);
      const wrong = ['', '29000 01', '2900000a', '٢٩٠٠٠٠٠١', '-2900001', '1\n'];
      for (final barcode in wrong) {
        for (final table in [SyncedTable.food, SyncedTable.product]) {
          await expectLater(
            insert(db, table, {'barcode': barcode}),
            throwsArgumentError,
            reason: barcode,
          );
        }
      }
      await db.close();
      final plain = await databaseFactoryFfi.openDatabase(
        storeFile(folder).path,
      );
      addTearDown(plain.close);
      for (final barcode in [...wrong, '290000000018']) {
        for (final (table, values) in [
          ('food', {'barcode': barcode}),
          ('product', {'barcode': barcode, 'id': 'product:$barcode'}),
        ]) {
          await expectLater(
            plain.update(table, values),
            throwsA(isA<DatabaseException>()),
            reason: '$table $barcode',
          );
        }
      }
      expect(await plain.update('food', {'barcode': '02900001'}), 1);
    });
  });

  group('a call that fails inside a write', () {
    const target = SyncedTable.target;

    Future<Object?> lastNumber(AppDatabase db) async =>
        (await db.select('SELECT last_change_no FROM own_device'))
            .single
            .values
            .single;

    test('takes nothing with it', () async {
      final db = await open();
      final id = await insert(db, target, {'kcal_max': 2100});
      await db.write((c) => c.delete(target, id));
      final deleted = await row(db, target, id);
      late String recipe;
      await db.write((c) async {
        await expectLater(
          c.insert(target, {...sampleRows('')[target]!, 'is_own': 2}),
          throwsA(isA<DatabaseException>()),
        );
        recipe = await c.insert(
          SyncedTable.recipe,
          sampleRows('')[SyncedTable.recipe]!,
        );
      });
      expect(await row(db, target, id), deleted);
      // Its number is not given out again.
      final number = (await row(db, SyncedTable.recipe, recipe))['change_no'];
      expect(number, greaterThan(deleted['change_no']! as int));
      expect(await lastNumber(db), number);
    });

    test('nor does it, if several run at the same time', () async {
      final db = await open();
      final rows = sampleRows('');
      await db.write((c) async {
        final results = await Future.wait([
          for (final portions in [1, 0, 2, 0, 3])
            c
                .insert(SyncedTable.recipe, {
                  ...rows[SyncedTable.recipe]!,
                  'portions': portions,
                })
                .then((_) => true, onError: (_) => false),
        ]);
        expect(results, [true, false, true, false, true]);
      });
      final kept = await db.select('SELECT portions, change_no FROM recipe');
      expect(kept.map((r) => r['portions']), [1.0, 2.0, 3.0]);
      expect(kept.map((r) => r['change_no']).toSet(), {await lastNumber(db)});
    });

    test('undoes the write if SQLite gave up the transaction', () async {
      final db = await open();
      final rows = sampleRows('');
      await db.close();
      final plain = await databaseFactoryFfi.openDatabase(
        storeFile(folder).path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      // As a full disk can do it.
      await plain.execute(
        'CREATE TRIGGER gives_up BEFORE INSERT ON pot '
        "BEGIN SELECT RAISE(ROLLBACK, 'made up'); END",
      );
      await plain.close();

      final again = await open();
      await expectLater(
        again.write((c) async {
          try {
            await c.insert(SyncedTable.pot, rows[SyncedTable.pot]!);
          } on DatabaseException {
            // Goes on as if nothing had happened.
          }
          await c
              .insert(SyncedTable.recipe, rows[SyncedTable.recipe]!)
              .then((_) {}, onError: (_) {});
        }),
        throwsA(anything),
      );
      expect(await again.select('SELECT * FROM recipe'), isEmpty);
    });
  });

  group('one thing has one id', () {
    test('that every device makes the same way', () async {
      final db = await open();
      expect(
        [
          for (final table in SyncedTable.values)
            if (table.keyColumns.isNotEmpty) await insert(db, table),
        ],
        [
          'product:2900000000018',
          'unit_weight:tablespoon:basic:Q120000',
          'target:2026-03-01',
        ],
      );
      // Not twice, and what makes the id does not change.
      await expectLater(insert(db, SyncedTable.target), throwsA(anything));
      await expectLater(
        db.write(
          (c) => c.update(SyncedTable.target, 'target:2026-03-01', {
            'valid_from': '2026-03-02',
          }),
        ),
        throwsArgumentError,
      );
      // The table itself holds to it as well.
      await db.close();
      final plain = await databaseFactoryFfi.openDatabase(
        storeFile(folder).path,
      );
      addTearDown(plain.close);
      for (final (table, column, value) in [
        ('product', 'barcode', '1'),
        ('unit_weight', 'unit', 'cup'),
        ('target', 'valid_from', '2026-03-02'),
      ]) {
        await expectLater(
          plain.update(table, {column: value}),
          throwsA(isA<DatabaseException>()),
        );
      }
    });

    test('and comes back from the bin or after it with new values', () async {
      final db = await open();
      const target = SyncedTable.target;
      final id = await insert(db, target, {'kcal_max': 2100});
      await db.write((c) => c.delete(target, id));
      final deleted = await row(db, target, id);

      expect(await insert(db, target, {'kcal_min': 1800}), id);
      final again = await row(db, target, id);
      expect(again['deleted_at'], isNull);
      expect(again['kcal_min'], 1800.0);
      expect(again['kcal_max'], isNull); // not left over from before
      expect(again['change_no'], greaterThan(deleted['change_no']! as int));

      // Erased for good.
      await db.close();
      final plain = await databaseFactoryFfi.openDatabase(
        storeFile(folder).path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await plain.delete('target');
      await plain.insert('erased', {
        'id': id,
        'changed_by': newId(),
        'change_no': 1,
        'changed_at': 1,
        'deleted_at': 1,
        'table_name': 'target',
      });
      await plain.close();
      final later = await open();
      expect(await insert(later, target), id);
      expect(await later.select('SELECT * FROM erased'), isEmpty);
    });
  });

  test('a count is kept with its moment, also if nothing differs', () async {
    final db = await open();
    for (final portions in [0, -2, 1.5]) {
      final id = await insert(db, SyncedTable.potChange, {
        'kind': 'corrected',
        'portions': portions,
        'counted': 6.5,
        'counted_at': 1000,
      });
      final stored = await row(db, SyncedTable.potChange, id);
      expect(stored['counted'], 6.5);
      expect(stored['counted_at'], 1000);
    }
  });

  test('new values from a food change a recipe, but do not edit it', () async {
    final first = await open(now: DateTime.utc(2026, 3));
    late String recipe, ingredient;
    await first.write((c) async {
      final rows = sampleRows('');
      recipe = await c.insert(SyncedTable.recipe, rows[SyncedTable.recipe]!);
      ingredient = await c.insert(
        SyncedTable.recipeIngredient,
        sampleRows(recipe)[SyncedTable.recipeIngredient]!,
      );
    });
    await first.close();

    final db = await open(now: DateTime.utc(2026, 4));
    final before = await row(db, SyncedTable.recipe, recipe);
    expect(before['edited_no'], before['change_no']);
    await db.write(
      (c) => c.copyFoodInto(
        ingredient,
        foodName: 'Minced beef, lean',
        nutrients: '{"FE":2.0}',
      ),
    );
    final copied = await row(db, SyncedTable.recipe, recipe);
    expect(copied['change_no'], (before['change_no']! as int) + 1);
    expect(copied['changed_at'], isNot(before['changed_at']));
    for (final column in editColumns) {
      expect(copied[column], before[column], reason: column);
    }
    final stored = await row(db, SyncedTable.recipeIngredient, ingredient);
    expect(stored['food_name'], 'Minced beef, lean');
    expect(stored['nutrients'], '{"FE":2.0}');
    expect(stored['change_no'], copied['change_no']);

    await db.write(
      (c) => c.update(SyncedTable.recipeIngredient, ingredient, {'grams': 400}),
    );
    final edited = await row(db, SyncedTable.recipe, recipe);
    expect(edited['edited_by'], db.deviceId);
    expect(edited['edited_no'], edited['change_no']);
    expect(edited['edited_at'], edited['changed_at']);
  });
}
