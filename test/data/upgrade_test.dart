// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/domain/sync/content.dart' show bodyId;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'store_helper.dart';

/// What somebody has who comes from an earlier version: every table with every
/// column filled, and with everything empty that can be. Written with SQL alone,
/// in the tables as they were handed out, so that nothing of today's app helps.
void main() {
  final moment = DateTime.utc(2027, 3, 1, 12);
  final at = moment.millisecondsSinceEpoch;
  final phone = 'a' * 32;
  var number = 0;
  String id() => (++number).toRadixString(16).padLeft(32, '0');
  const values = '{"ENERCC":212.1,"FAT":"traces","FE":{"at_least":0.30000004}}';

  Map<String, Object?> row(
    Map<String, Object?> columns, {
    bool isDeleted = false,
    String? key,
  }) => {
    'id': key ?? id(),
    'changed_by': phone,
    'change_no': ++number,
    'changed_at': at - number,
    'deleted_at': isDeleted ? at - 1000 : null,
    ...columns,
  };
  Map<String, Object?> recipe(
    String kind,
    Map<String, Object?> columns, {
    bool isDeleted = false,
  }) => row(isDeleted: isDeleted, {
    'kind': kind,
    'edited_by': 'b' * 32,
    'edited_no': ++number,
    'edited_at': at - 5000,
    'portions': 14.0,
    ...columns,
  });

  /// All rows that version 1 can hold.
  Map<String, List<Map<String, Object?>>> version1() {
    final chili = recipe('saved', {
      'name': "Chili 'extra' 🌶 żółć",
      'origin_id': id(),
      'meals_per_day': 2,
      'finished_weight_g': 1900.7,
      'is_shared': 1,
    });
    final recipes = [
      chili,
      recipe('saved', {'name': 'Soup'}, isDeleted: true),
      recipe('draft', {'portions': 0.1}),
      recipe('draft', {'origin_id': chili['id']}),
      recipe('older', {
        'origin_id': chili['id'],
        'name': 'Chili',
      }, isDeleted: true),
    ];
    return {
      'own_device': [
        {'device_id': phone, 'last_change_no': 100000, 'is_retired': 0},
        {'device_id': 'b' * 32, 'last_change_no': 77, 'is_retired': 1},
      ],
      'clock': [
        {'seen_at': at, 'doubted_at': null},
      ],
      'setting': [
        {'name': 'one', 'value': '', 'set_at': at},
        {'name': 'two', 'value': '{"a": "ü"}', 'set_at': 0},
      ],
      'sync_state': [
        {
          'device_id': 'b' * 32,
          'area': 'recipes',
          'change_no': 3,
          'last_success_at': at,
          'last_error': 'none',
        },
        {
          'device_id': 'c' * 32,
          'area': 'recipes',
          'change_no': 0,
          'last_success_at': null,
          'last_error': null,
        },
      ],
      'device': [
        row({'name': 'Test phone'}, key: phone),
        row({'name': null}, key: 'b' * 32),
      ],
      'erased': [
        row({'table_name': 'recipe'}, isDeleted: true),
      ],
      'food': [
        row({
          'name': 'Skyr',
          'barcode': '2900000000018',
          'copied_from_source': 'product',
          'copied_from_key': 'product:2900000000018',
          'nutrients': values,
        }),
        row({'name': 'Skyr', 'nutrients': '{}'}, isDeleted: true),
        // The copies: what its label says in version 3 is in its name.
        for (final (key, source, from, word) in [
          ('1', 'basic', 'X000000', 'g'),
          ('2', 'own', '1' * 32, 'g'),
          ('3', 'product', 'product:2900000000018', null),
          ('4', 'own', '3' * 32, null),
          ('5', 'own', '4' * 32, null),
          ('6', 'own', '9' * 32, null),
          ('7', 'own', '7' * 32, 'g'),
        ])
          row({
            'name': 'Copy $word',
            'copied_from_source': source,
            'copied_from_key': from,
            'nutrients': '{}',
          }, key: key * 32),
      ],
      'product': [
        row({
          'barcode': '2900000000018',
          'name': 'Example bar',
          'source': 'open_food_facts',
          'fetched_at': at,
          'nutrients': values,
        }, key: 'product:2900000000018'),
      ],
      'unit_weight': [
        for (final (unit, isDeleted) in [('piece', false), ('cup', true)])
          row(
            {
              'food_source': 'product',
              'food_key': 'product:2900000000018',
              'unit': unit,
              'grams': 12.25,
            },
            key: 'unit_weight:$unit:product:product:2900000000018',
            isDeleted: isDeleted,
          ),
      ],
      'recipe': recipes,
      'recipe_ingredient': [
        for (final it in recipes)
          for (var i = 0; i < 2; i++)
            row({
              'recipe_id': it['id'],
              'position': i,
              'food_source': ['basic', 'product'][i],
              'food_key': ['X000000', 'product:2900000000018'][i],
              'food_name': 'Onion $i',
              'nutrients': values,
              'amount': [null, 0.5][i],
              'unit': ['g', 'piece'][i],
              'grams': 0.1 + 0.2,
            }, isDeleted: i == 1 && it == chili),
      ],
      'pot': [
        row({
          'recipe_id': chili['id'],
          'name': 'Chili',
          'cooked_on': '2027-02-28',
          'portions': 14.0,
          'meals_per_day': 2,
          'finished_weight_g': 1900.7,
          'ingredients': '[]',
        }),
        row({
          'name': 'Soup',
          'cooked_on': '2027-02-28',
          'portions': 1.5,
          'ingredients': '[]',
        }, isDeleted: true),
      ],
      'pot_change': [
        row({
          'pot_id': id(),
          'kind': 'eaten',
          'portions': 1.5,
          'day': '2027-02-28',
          'time': '23:59',
        }),
        row({
          'pot_id': id(),
          'kind': 'corrected',
          'portions': -2.0,
          'day': '2027-03-01',
          'time': '00:00',
          'counted': 3.0,
          'counted_at': at,
        }, isDeleted: true),
      ],
      'day_entry': [
        row({
          'day': '2027-02-28',
          'time': '18:30',
          'kind': 'pot',
          'source_key': id(),
          'pot_change_id': id(),
          'name': 'Chili',
          'amount': 1.5,
          'unit': 'portion',
          'grams': 203.6,
          'nutrients': values,
          'whole_portions': 14.0,
          'whole_grams': 1900.7,
        }),
        row({
          'day': '2027-02-28',
          'time': '18:30',
          'kind': 'number',
          'name': 'Restaurant',
          'unit': 'whole',
          'nutrients': '{"ENERCC":800}',
        }, isDeleted: true),
      ],
      'target': [
        row({
          'valid_from': '2027-02-28',
          'goal': 'lean',
          'is_own': 1,
          'kcal_min': 1800.0,
          'kcal_max': 2000.0,
          'protein_min_g': 90.0,
          'protein_max_g': 120.5,
          'meal_kcal': 600.0,
          'meal_protein_g': 30.0,
        }, key: 'target:2027-02-28'),
      ],
      'body_data': [
        row({
          'age': 34,
          'sex': 'x',
          'height_cm': 168.0,
          'weight_kg': 70.5,
          'wanted_weight_kg': 68.0,
          'slim_weight_kg': 65.0,
          'activity': 'some',
          'training': 'none',
        }),
      ],
    };
  }

  /// What each later version has more. A new version gets its rows here, and
  /// the test below then comes from it too.
  final later = <int, void Function(Map<String, List<Map<String, Object?>>>)>{
    2: (rows) {
      final soups = row({'name': 'Soups'});
      rows['folder'] = [
        soups,
        row({'name': 'Old'}, isDeleted: true),
      ];
      rows['recipe']!.first.addAll({
        'folder_id': soups['id'],
        'folder_set_at': at,
      });
    },
    3: (rows) {
      rows['food']!.first['values_per'] = 'ml';
      rows['food']!.last['values_per'] = 'g';
      rows['product']!.first['values_per'] = 'ml';
    },
    4: (rows) {
      rows['recipe']!.first['note'] = 'Fry the onion.\n\nSimmer for 20 min 🌶';
    },
    5: (rows) {
      final [chili, _, _, changes, ...] = rows['recipe']!;
      changes.addAll({
        'begun_by': chili['edited_by'],
        'begun_no': chili['edited_no'],
      });
      rows['pot_change']!.first['entry_id'] = id();
      rows['body_data']!.first['id'] = bodyId;
      rows['version'] = [
        {
          'table_name': 'recipe',
          'id': chili['id'],
          'part': 'move',
          'written_by': phone,
          'written_no': 7,
          'written_at': at,
          'is_in_row': 0,
          'content': '{"values":{}}',
          'folder_id': chili['folder_id'],
          'deleted_at': at,
          'beaten_by': '[]',
          'passed_at': at,
          'is_erased': 0,
          'is_gone_with_pot': 0,
          'is_replaced': 0,
          'is_copy': 0,
          'knew': '[]',
        },
      ];
    },
  };

  /// All rows of [tables], each value with its type. Of [columns] only, which
  /// says for each table what its version had.
  Future<Map<String, List<String>>> read(
    Database db,
    Map<String, List<String>> columns,
  ) async => {
    for (final MapEntry(key: table, value: its) in columns.entries)
      table: [
        for (final row in await db.rawQuery(
          'SELECT ${[for (final it in its) '$it, typeof($it) AS "type_of_$it"'].join(', ')} '
          'FROM $table ORDER BY rowid',
        ))
          '$row',
      ],
  };

  for (var version = 1; version < migrations.length; version++) {
    test('from version $version, nothing that was there changes', () async {
      final folder = Directory.systemTemp.createTempSync('mm-upgrade');
      addTearDown(() => folder.deleteSync(recursive: true));
      final file = storeFile(folder);
      final rows = version1();
      for (var i = 2; i <= version; i++) {
        later[i]!(rows);
      }

      final old = await databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      // The file as the app makes it, without its code for opening.
      await old.execute('PRAGMA journal_mode = DELETE');
      final sql = File('test/data/schema_v$version.sql')
          .readAsLinesSync()
          .where((it) => !it.startsWith('--'))
          .join('\n');
      for (final it in sql.split(';\n').where((it) => it.trim() != '')) {
        // An index is above its table in there.
        if (it.trim().startsWith('CREATE TABLE')) await old.execute(it);
      }
      for (final it in sql.split(';\n')) {
        if (it.trim().startsWith('CREATE INDEX')) await old.execute(it);
      }
      final columns = {
        for (final row in await old.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row['name']! as String: [
            for (final it in await old.rawQuery(
              'PRAGMA table_info(${row['name']})',
            ))
              it['name']! as String,
          ],
      };
      expect(columns.keys.toSet(), rows.keys.toSet(), reason: 'all are filled');
      for (final MapEntry(key: table, value: its) in rows.entries) {
        final filled = {for (final it in its) ...it.keys};
        expect(filled, {...columns[table]!}, reason: table);
        for (final it in its) {
          await old.insert(table, it);
        }
      }
      await old.execute('PRAGMA user_version = $version');
      final before = await read(old, columns);
      await old.close();
      final bytes = file.readAsBytesSync();
      await DeviceIdFile(Directory('${folder.path}/no_backup')).write(phone);

      final db = await openStore(folder, now: moment);
      await db.close();
      expect(File('${file.path}.v$version.copy').readAsBytesSync(), bytes);

      final now = await databaseFactoryFfi.openDatabase(
        file.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      addTearDown(now.close);
      final after = await read(now, columns);
      if (version < 5) {
        // The answers about the body are one thing, with the same id everywhere.
        expect('${after['body_data']}', contains('{id: $bodyId,'));
        before['body_data'] = [
          for (final it in before['body_data']!)
            it.replaceFirst(RegExp('id: [0-9a-f]{32}'), 'id: $bodyId'),
        ];
      }
      expect(after, before);
      Future<List<Object?>> pragma(String it) async => [
        for (final row in await now.rawQuery('PRAGMA $it')) ...row.values,
      ];
      expect(await pragma('user_version'), [migrations.length]);
      expect(await pragma('integrity_check'), ['ok']);
      expect(await pragma('foreign_key_check'), isEmpty);
      if (version < 2) {
        expect(await now.query('folder'), isEmpty);
        expect(
          {
            for (final row in await now.query(
              'recipe',
              columns: ['folder_id', 'folder_set_at'],
            ))
              ...row.values,
          },
          {null},
        );
      }
      if (version < 3) {
        // What was typed in is for 100 g. Nobody knows it of a package.
        final foods = await now.query('food');
        expect(foods, hasLength(9));
        for (final row in foods) {
          final word = switch (row['name']) {
            'Copy null' => null,
            _ when row['barcode'] != null => null,
            _ => 'g',
          };
          expect(row['values_per'], word, reason: '$row');
        }
        final products = await now.query('product');
        expect({for (final row in products) row['values_per']}, {null});
      }
      if (version < 4) {
        final recipes = await now.query('recipe', columns: ['note']);
        expect({for (final row in recipes) row['note']}, {null});
      }
    });
  }

  test('there are rows for every version', () {
    expect(later.keys, [for (var i = 2; i <= migrations.length; i++) i]);
  });
}
