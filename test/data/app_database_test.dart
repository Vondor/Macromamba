// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';

import 'store_helper.dart';

/// Tables that never leave the phone, so without the columns for syncing.
const onThisPhoneOnly = {
  'own_device', // which ids this database was written under, and how often
  'clock', // when this phone's app was started last
  'setting', // docs/BUILD_PLAN.md section 7: settings stay on the device
  'sync_state', // what this phone has read from the others
  'version', // who wrote the rows of the other tables, with its own columns
};

const soup = {'kind': 'saved', 'name': 'Soup', 'portions': 4.0};

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('mm-store'));
  tearDown(() => folder.deleteSync(recursive: true));

  Future<AppDatabase> open({Directory? idFolder, DateTime? now}) async {
    final db = await openStore(folder, idFolder: idFolder, now: now);
    addTearDown(db.close);
    return db;
  }

  Future<List<String>> tableNames(AppDatabase db) async => [
    for (final row in await db.select(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    ))
      row['name']! as String,
  ];

  Future<Map<String, Object?>> row(
    AppDatabase db,
    SyncedTable table,
    String id,
  ) async => (await db.select('SELECT * FROM ${table.sqlName} WHERE id = ?', [
    id,
  ])).single;

  group('rows that can be synced', () {
    test(
      'every table has the five columns, or never leaves the phone',
      () async {
        final db = await open();
        final names = await tableNames(db);
        expect(names, containsAll(onThisPhoneOnly));
        expect(names, containsAll(SyncedTable.values.map((t) => t.sqlName)));

        for (final name in names) {
          if (onThisPhoneOnly.contains(name)) continue;
          final columns = {
            for (final column in await db.select(
              "SELECT * FROM pragma_table_info('$name')",
            ))
              column['name']: column,
          };
          expect(columns.keys, containsAll(syncColumns), reason: name);
          expect(columns['id']!['pk'], 1, reason: name);
          for (final column in syncColumns) {
            expect(
              columns[column]!['notnull'],
              column == 'deleted_at' ? 0 : 1,
              reason: '$name.$column',
            );
          }
        }
      },
    );

    test('every written row has them filled', () async {
      final now = DateTime.utc(2026, 3, 1, 12);
      final db = await open(now: now);
      final ids = <String>{};
      await db.write((change) async {
        final recipe = await change.insert(SyncedTable.recipe, soup);
        final samples = sampleRows(recipe);
        expect(samples.keys, SyncedTable.values);
        for (final MapEntry(key: table, value: values) in samples.entries) {
          final id = await change.insert(table, values);
          expect(
            id,
            table.keyColumns.isEmpty
                ? matches(RegExp(r'^[0-9a-f]{32}$'))
                : startsWith('${table.sqlName}:'),
          );
          expect(ids.add(id), isTrue);
        }
      });
      for (final (i, table) in SyncedTable.values.indexed) {
        final written = await row(db, table, ids.elementAt(i));
        expect(written['changed_by'], db.deviceId);
        expect(written['change_no'], isPositive);
        expect(written['changed_at'], now.millisecondsSinceEpoch);
        expect(written['deleted_at'], isNull);
      }
    });

    test(
      'the counter goes up with every write, also after a restart',
      () async {
        final first = await openStore(folder);
        final id = await first.write((c) => c.insert(SyncedTable.recipe, soup));
        final before = (await row(first, SyncedTable.recipe, id))['change_no']!;
        await first.close();

        final db = await open();
        await db.write(
          (c) => c.update(SyncedTable.recipe, id, {'name': 'Stew'}),
        );
        final after = (await row(db, SyncedTable.recipe, id))['change_no']!;
        expect(after, (before as int) + 1);
      },
    );

    test('deleting only marks the row, and it can be brought back', () async {
      final now = DateTime.utc(2026, 3, 1);
      final db = await open(now: now);
      final id = await db.write((c) => c.insert(SyncedTable.recipe, soup));
      final before = await row(db, SyncedTable.recipe, id);

      await db.write((c) => c.delete(SyncedTable.recipe, id));
      final deleted = await row(db, SyncedTable.recipe, id);
      expect(deleted['deleted_at'], now.millisecondsSinceEpoch);
      expect(deleted['name'], 'Soup');
      expect(deleted['change_no'], greaterThan(before['change_no']! as int));

      await db.write((c) => c.restore(SyncedTable.recipe, id));
      expect((await row(db, SyncedTable.recipe, id))['deleted_at'], isNull);
    });

    test('a changed ingredient is a change of its recipe', () async {
      final db = await open();
      late String recipe, other, ingredient;
      await db.write((change) async {
        recipe = await change.insert(SyncedTable.recipe, soup);
        other = await change.insert(SyncedTable.recipe, soup);
        ingredient = await change.insert(
          SyncedTable.recipeIngredient,
          sampleRows(recipe)[SyncedTable.recipeIngredient]!,
        );
      });
      Future<Object?> number(String id) async =>
          (await row(db, SyncedTable.recipe, id))['change_no'];

      final changes = <Future<void> Function(Change)>[
        (c) => c.update(SyncedTable.recipeIngredient, ingredient, {
          'grams': 400.0,
        }),
        (c) => c.delete(SyncedTable.recipeIngredient, ingredient),
        (c) => c.restore(SyncedTable.recipeIngredient, ingredient),
      ];
      for (final action in changes) {
        final before = (await number(recipe))! as int;
        await db.write(action);
        expect(await number(recipe), before + 1);
        expect(
          (await row(
            db,
            SyncedTable.recipeIngredient,
            ingredient,
          ))['change_no'],
          before + 1,
        );
      }
      // Moved to another recipe: both have changed.
      await db.write(
        (c) => c.update(SyncedTable.recipeIngredient, ingredient, {
          'recipe_id': other,
        }),
      );
      expect(await number(recipe), await number(other));
    });

    test('nobody writes the five columns by hand', () async {
      final db = await open();
      for (final column in syncColumns) {
        await expectLater(
          db.write((c) => c.insert(SyncedTable.recipe, {...soup, column: 'x'})),
          throwsArgumentError,
        );
      }
    });
  });

  test('0, no value and 0.7 come back as exactly these three', () async {
    const values = {
      'NACL': NutrientValue.exact(0),
      'FE': NutrientValue.unknown,
      'SUGAR': NutrientValue.exact(0.7),
    };
    final first = await openStore(folder);
    final id = await first.write(
      (c) => c.insert(SyncedTable.food, {
        'name': 'Example food',
        'nutrients': encodeNutrients(values),
      }),
    );
    await first.close();

    final db = await open();
    final stored = await row(db, SyncedTable.food, id);
    final read = decodeNutrients(stored['nutrients']! as String);
    expect(read, values);
    expect(read['NACL']!.amount, 0);
    expect(read['FE']!.amount, isNull);
    expect(read['SUGAR']!.amount, 0.7);
  });

  test('a number column keeps 0, nothing and 0.7 apart as well', () async {
    final db = await open();
    final amounts = <Object?>[];
    for (final amount in [0.0, null, 0.7]) {
      final id = await db.write((change) async {
        final recipe = await change.insert(SyncedTable.recipe, soup);
        return change.insert(SyncedTable.recipeIngredient, {
          ...sampleRows(recipe)[SyncedTable.recipeIngredient]!,
          'amount': amount,
        });
      });
      amounts.add((await row(db, SyncedTable.recipeIngredient, id))['amount']);
    }
    expect(amounts, [0.0, null, 0.7]);

    // SQLite itself would store these two as "nothing" and as a text.
    for (final wrong in [double.nan, 'much']) {
      await expectLater(
        db.write(
          (c) => c.insert(SyncedTable.recipe, {
            ...soup,
            'finished_weight_g': wrong,
          }),
        ),
        throwsA(anything),
        reason: '$wrong',
      );
    }
  });

  group('the id of the device', () {
    test('stays the same on the same phone', () async {
      final first = await openStore(folder);
      await first.close();
      expect((await open()).deviceId, first.deviceId);
    });

    test('is new when the data arrive on a phone without it', () async {
      final old = await openStore(folder);
      final id = await old.write((c) => c.insert(SyncedTable.recipe, soup));
      await old.close();

      final newPhone = Directory('${folder.path}/new_phone');
      final db = await open(idFolder: newPhone);
      expect(db.deviceId, isNot(old.deviceId));
      expect((await row(db, SyncedTable.recipe, id))['name'], 'Soup');
      expect(
        (await row(db, SyncedTable.recipe, id))['changed_by'],
        old.deviceId,
      );

      await db.write((c) => c.update(SyncedTable.recipe, id, {'name': 'Stew'}));
      expect(
        (await row(db, SyncedTable.recipe, id))['changed_by'],
        db.deviceId,
      );
      expect(await DeviceIdFile(newPhone).read(), db.deviceId);
    });

    test('is new when the phone had the app before the data arrived', () async {
      final old = await openStore(folder);
      await old.close();
      final idFolder = Directory('${folder.path}/new_phone');
      final before = newId();
      await DeviceIdFile(idFolder).write(before);

      final db = await open(idFolder: idFolder);
      expect(db.deviceId, isNot(anyOf(before, old.deviceId)));
    });

    test('is new when its file is damaged', () async {
      final first = await openStore(folder);
      await first.close();
      File('${folder.path}/no_backup/device_id').writeAsBytesSync([0, 255]);
      expect((await open()).deviceId, isNot(first.deviceId));
    });
  });

  test('settings are kept, and are no change for other devices', () async {
    final first = await openStore(folder);
    expect(await first.readSetting(SettingKey.language), isNull);
    await first.writeSetting(SettingKey.language, 'de');
    await first.writeSetting(SettingKey.language, 'pl');
    await first.close();
    final db = await open();
    expect(await db.readSetting(SettingKey.language), 'pl');
    final counter = await db.select('SELECT last_change_no FROM own_device');
    expect(counter.single.values.single, 1); // the device's own row
  });

  test('has no place for pregnancy, passwords, keys or addresses', () async {
    final db = await open();
    final names = [
      for (final key in SettingKey.values) key.name,
      for (final table in await tableNames(db)) ...[
        table,
        for (final column in await db.select(
          "SELECT * FROM pragma_table_info('$table')",
        ))
          column['name']! as String,
      ],
    ];
    expect(names, contains('wanted_weight_kg'));
    final forbidden = RegExp(
      'pregnan|schwanger|password|token|secret|credential|mail|address|url',
      caseSensitive: false,
    );
    expect(names.where(forbidden.hasMatch), isEmpty);
  });

  test('a failed write leaves nothing behind', () async {
    final db = await open();
    await expectLater(
      db.write((change) async {
        await change.insert(SyncedTable.recipe, soup);
        await change.insert(SyncedTable.recipe, {...soup, 'portions': 0.0});
      }),
      throwsA(isA<StoreException>()),
    );
    await expectLater(
      db.write((c) => c.update(SyncedTable.recipe, newId(), {'name': 'x'})),
      throwsStateError,
    );
    expect(await db.select('SELECT * FROM recipe'), isEmpty);
    final counter = await db.select('SELECT last_change_no FROM own_device');
    expect(counter.single.values.single, 1);
  });

  test('an error does not print what the user typed', () async {
    final db = await open();
    try {
      await db.write(
        (c) => c.insert(SyncedTable.recipe, {
          ...soup,
          'name': 'MARKED',
          'portions': 0.0,
        }),
      );
      fail('must not work');
    } on StoreException catch (error) {
      expect('$error', isNot(contains('MARKED')));
    }
  });
}
