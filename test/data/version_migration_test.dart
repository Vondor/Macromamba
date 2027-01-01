// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

@Timeout(Duration(minutes: 3))
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_view.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'store_helper.dart';

/// What version 5 says of data that is older: what is known, and nothing else.
void main() {
  final moment = DateTime.utc(2027, 3, 1, 12);
  final at = moment.millisecondsSinceEpoch;
  final phone = 'a' * 32, before = 'b' * 32, file = 'f' * 32;
  final binDate = at - const Duration(days: 5).inMilliseconds;
  String id(String letter) => letter.padLeft(32, '0');

  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('mm-v5'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// A file as version 4 has left it.
  Future<void> makeOld() async {
    final db = await databaseFactoryFfi.openDatabase(
      storeFile(folder).path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    await db.execute('PRAGMA journal_mode = DELETE');
    await db.transaction((txn) async {
      for (final it in migrations.take(4)) {
        await it(txn);
      }
    });
    await db.execute('PRAGMA user_version = 4');
    Future<void> add(
      String table,
      String id,
      int no,
      Map<String, Object?> values, {
      String? by,
      int? deletedAt,
    }) => db.insert(table, {
      'id': id,
      'changed_by': by ?? phone,
      'change_no': no,
      'changed_at': at - 100000 + no,
      'deleted_at': deletedAt,
      ...values,
    });
    for (final (id, no, isRetired) in [
      (phone, 100, 0),
      (before, 50, 1),
      (file, 9, 1),
    ]) {
      await db.insert('own_device', {
        'device_id': id,
        'last_change_no': no,
        'is_retired': isRetired,
      });
    }
    await db.delete('clock');
    await db.insert('clock', {'seen_at': at - 1000});
    await add('device', before, 1, {}, by: before);
    await add('device', phone, 1, {});

    Map<String, Object?> recipe(
      String name, {
      required int edited,
      String kind = 'saved',
      Map<String, Object?> more = const {},
    }) => {
      'kind': kind,
      'name': name,
      'portions': 4.0,
      'edited_by': before,
      'edited_no': edited,
      'edited_at': at - 900000,
      ...more,
    };
    await add('folder', id('f1'), 10, {'name': 'Soups'});
    // Written on the phone before this one, and then moved here.
    await add(
      'recipe',
      id('1'),
      20,
      recipe(
        'Chili',
        edited: 7,
        more: {'folder_id': id('f1'), 'folder_set_at': at - 5000},
      ),
    );
    // Moved, later brought back out of the bin, and now in no folder.
    await add(
      'recipe',
      id('2'),
      21,
      recipe('Soup', edited: 8, more: {'folder_set_at': at - 6000}),
    );
    await add(
      'recipe',
      id('3'),
      22,
      recipe('Gone', edited: 9),
      deletedAt: binDate,
    );
    // Two that somebody is changing, one deleted with its recipe, and one that
    // was forgotten.
    for (final (draft, origin, edited, deletedAt) in [
      ('d1', '1', 3, null),
      ('d3', '3', 9, binDate),
      ('d2', '2', 4, binDate),
    ]) {
      await add(
        'recipe',
        id(draft),
        23,
        recipe(
          'x',
          edited: edited,
          kind: 'draft',
          more: {'origin_id': id(origin), 'note': 'Mine'},
        ),
        deletedAt: deletedAt,
      );
    }
    for (final (pot, deletedAt) in [('b1', null), ('b2', binDate)]) {
      await add('pot', id(pot), 30, {
        'name': 'Soup',
        'cooked_on': '2027-02-27',
        'portions': 9.0,
        'ingredients': '[]',
      }, deletedAt: deletedAt);
    }
    Future<void> change(
      String name,
      int no,
      String pot,
      Map<String, Object?> values, {
      String? by,
      int? deletedAt,
    }) => add(
      'pot_change',
      id(name),
      no,
      {
        'pot_id': id(pot),
        'kind': 'eaten',
        'portions': 1.0,
        'day': '2027-02-28',
        'time': '12:00',
        ...values,
      },
      by: by,
      deletedAt: deletedAt,
    );
    Future<void> entry(String name, int no, String change, {String? by}) =>
        add('day_entry', id(name), no, {
          'day': '2027-02-28',
          'time': '12:00',
          'kind': 'pot',
          'source_key': id('b1'),
          'pot_change_id': id(change),
          'name': 'Soup',
          'amount': 1.0,
          'unit': 'portion',
          'nutrients': '{}',
        }, by: by);
    await change('c1', 31, 'b1', {});
    await entry('e1', 31, 'c1');
    await change('c2', 32, 'b1', {
      'kind': 'corrected',
      'portions': 3.0,
      'counted': 5.0,
      'counted_at': at - 2000,
    });
    await change('c3', 33, 'b1', {'portions': 2.0});
    await change('c4', 34, 'b1', {}, deletedAt: binDate);
    await change('c5', 35, 'b2', {});
    // Out of a file, as were the day's entry and its pot, which is not here.
    await change('c6', 3, 'b9', {}, by: file);
    await entry('e6', 3, 'c6', by: file);
    await add('erased', id('9'), 40, {
      'table_name': 'food',
    }, deletedAt: binDate);
    await db.close();
    await DeviceIdFile(Directory('${folder.path}/no_backup')).write(phone);
  }

  Future<Map<String, Map<String, Object?>>> versions(
    AppDatabase store,
  ) async => {
    for (final row in await store.select('SELECT * FROM version'))
      '${row['part']} ${(row['id']! as String).replaceFirst(RegExp('^0+'), '')}':
          row,
  };

  test('it notes what is known, and nothing else', () async {
    await makeOld();
    final store = await openStore(folder, now: moment);
    addTearDown(store.close);
    final all = await versions(store);
    expect(all.keys.toSet(), {
      'content $before',
      'content $phone',
      for (final it in [
        ...['1', '2', '3', 'f1', 'b1', 'b2', 'e1', 'e6', '9'],
        for (var i = 1; i < 7; i++) 'c$i',
      ])
        'content $it',
      'move 1',
      'move 2',
    });
    void expectRow(String key, Map<String, Object?> what) => expect(all[key], {
      ...all[key]!,
      'is_in_row': key.startsWith('content') && key != 'content 9' ? 1 : 0,
      'content': null,
      'folder_id': null,
      'deleted_at': null,
      'beaten_by': null,
      'passed_at': null,
      'is_erased': 0,
      'is_gone_with_pot': 0,
      'is_replaced': 0,
      'is_copy': 0,
      'knew': null,
      ...what,
    }, reason: key);
    // Who edited it, and not who moved or deleted it.
    expectRow('content 1', {
      'written_by': before,
      'written_no': 7,
      'written_at': at - 900000,
    });
    expectRow('content 2', {'written_by': before, 'written_no': 8});
    expectRow('content 3', {
      'written_by': before,
      'written_no': 9,
      'deleted_at': binDate,
    });
    expectRow('move 1', {
      'written_by': phone,
      'written_no': 20,
      'written_at': at - 5000,
      'folder_id': id('f1'),
      'is_replaced': 1,
    });
    expectRow('move 2', {'written_at': at - 6000, 'is_replaced': 1});
    for (final it in ['f1', 'b1', 'e1', 'c1', 'c2', 'c3']) {
      expectRow('content $it', {});
    }
    expectRow('content b2', {'deleted_at': binDate});
    expectRow('content c4', {'deleted_at': binDate});
    expectRow('content c5', {'is_gone_with_pot': 1});
    expectRow('content c6', {
      'is_copy': 1,
      'is_gone_with_pot': 1,
      'written_by': file,
      'written_no': 3,
    });
    expectRow('content e6', {'is_copy': 1, 'written_by': file});
    expectRow('content 9', {'is_erased': 1, 'deleted_at': binDate});

    expect(
      {
        for (final row in await store.select(
          'SELECT id, begun_by, begun_no FROM recipe',
        ))
          if (row['begun_by'] != null) row['id']: row['begun_no'],
      },
      {id('d1'): 7, id('d3'): 9},
    );
    expect(
      {
        for (final row in await store.select(
          'SELECT id, entry_id FROM pot_change WHERE entry_id IS NOT NULL',
        ))
          row['id']: row['entry_id'],
      },
      {id('c1'): id('e1'), id('c6'): id('e6')},
    );
  });

  test('the rules say of it what the pages show', () async {
    await makeOld();
    final store = await openStore(folder, now: moment);
    addTearDown(store.close);
    Future<SharedView> view() async =>
        SharedView(await store.write((change) => change.readShared()));
    final its = await view();
    expect(its.inUse(SyncKind.recipe), {id('1'), id('2')});
    expect(its.folderOf(id('1')), id('f1'));
    expect(its.inBin(SyncKind.recipe), {id('3')});
    expect(its.data.thing(SyncKind.recipe, id('3'))!.deletedAt, binDate);
    expect(its.isGone(SyncKind.food, id('9')), isTrue);
    // 5 were counted, and then 2 eaten.
    final pot = (await PotStore(store).readAll()).single;
    expect(pot.left, Portions.whole(3));
    expect(its.leftInPot(id('b1')), Portions.whole(3));
    expect(its.inBin(SyncKind.pot), {id('b2')});

    // Later changes go on from there.
    final recipes = RecipeStore(store);
    await recipes.keep(id('d1'));
    await recipes.bringBack(id('3'));
    expect((await recipes.read(id('3'))).isChanged, isTrue);
    await PotStore(store).bringBack(id('b2'));
    expect((await view()).leftInPot(id('b2')), Portions.whole(8));
    expect((await view()).older(SyncKind.recipe, id('1')), isEmpty);
  });

  test('killed in the middle of it, the old file is as it was', () async {
    await makeOld();
    final bytes = storeFile(folder).readAsBytesSync();
    final process = await Process.start(
      '${Platform.environment['FLUTTER_ROOT']}/bin/cache/dart-sdk/bin/dart',
      ['run', 'test/data/store_process.dart', 'migrate-real', folder.path],
    );
    addTearDown(process.kill);
    final errors = process.stderr.transform(utf8.decoder).join();
    final said = await process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .firstWhere((line) => line.startsWith('midway'), orElse: () => '');
    if (said.isEmpty) fail('did not get midway: ${await errors}');
    Process.killPid(int.parse(said.split(' ').last), ProcessSignal.sigkill);
    expect(await process.exitCode, isNot(0));
    // The copy of before is there already.
    expect(File('${storeFile(folder).path}.v4.copy').readAsBytesSync(), bytes);

    // As the version before sees it: nothing of the new one is there.
    final old = await databaseFactoryFfi.openDatabase(
      storeFile(folder).path,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    expect(await old.getVersion(), 4);
    expect(
      await old.rawQuery("SELECT 1 FROM sqlite_master WHERE name = 'version'"),
      isEmpty,
    );
    await old.close();
    final store = await openStore(folder, now: moment);
    expect(await versions(store), hasLength(19));
    await store.close();
  });
}
