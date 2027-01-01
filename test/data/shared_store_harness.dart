// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/clock.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/data/target_store.dart';
import 'package:macromamba/data/unit_weight_store.dart';
import 'package:macromamba/data/versions.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/shared_device.dart';
import 'package:macromamba/domain/sync/shared_view.dart';
import 'package:macromamba/domain/sync/thing.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'store_helper.dart';

/// 2027-03-01, in the middle of the day.
final firstMoment = DateTime.utc(2027, 3, 1, 12);

Nutrients kcal(num calories) =>
    Nutrients({Nutrient.calories: Amount.known(calories.toDouble())});

/// A phone with the real store, and [memory]: what the rules alone say about the
/// same writes.
class SharedPhone {
  SharedPhone._(this.folder, this.now, this.store);

  static Future<SharedPhone> open({DateTime? at}) async {
    final folder = Directory.systemTemp.createTempSync('mm-shared');
    addTearDown(() => folder.deleteSync(recursive: true));
    final clock = [at ?? firstMoment];
    return SharedPhone._(folder, clock, await _open(folder, clock));
  }

  static Future<AppDatabase> _open(Directory folder, List<DateTime> clock) =>
      AppDatabase.open(
        factory: databaseFactoryFfi,
        path: storeFile(folder).path,
        idFile: DeviceIdFile(Directory('${folder.path}/no_backup')),
        now: () => clock.single,
      );

  final Directory folder;
  final List<DateTime> now;
  AppDatabase store;

  late SharedData memory;

  String get id => store.deviceId;
  int get at => now.single.millisecondsSinceEpoch;
  void wait(Duration time) => now[0] = now.single.add(time);

  RecipeStore get recipes => RecipeStore(store);
  OwnFoodStore get foods => OwnFoodStore(store);
  FolderStore get folders => FolderStore(store);
  ProductStore get products => ProductStore(store, now: () => now.single);
  PotStore get pots => PotStore(store, now: () => now.single);
  DayStore get days => DayStore(store);
  TargetStore get targets => TargetStore(store);
  UnitWeightStore get weights => UnitWeightStore(store);
  OpenMealStore get meals => OpenMealStore(store);

  Future<void> reopen() async {
    await store.close();
    store = await _open(folder, now);
  }

  Future<SharedData> read() => store.write((change) => change.readShared());
  Future<SharedView> view() async => SharedView(await read());

  /// Reads the others and writes what comes of it, as a later step will.
  Future<void> get(
    Iterable<SharedData> others, {
    bool Function(int at)? isOver,
  }) => store.write((change) async {
    final mine = await change.readShared();
    await change.writeShared(
      others
          .fold(mine, (all, it) => all.joinedWith(it))
          .tidied(now: at, isOver: isOver ?? _isOver),
    );
  });

  bool _isOver(int date) => date < at - keptFor.inMilliseconds;

  Future<Content> row(SyncKind kind, String id) async =>
      (await readContents(store.select, kind, ids: [id]))[id]!;

  Future<Map<String, Object?>> columns(String table, String id) async =>
      (await store.select('SELECT * FROM $table WHERE id = ?', [id])).single;

  Future<List<Map<String, Object?>>> versions(String id) => store.select(
    'SELECT * FROM version WHERE id = ? ORDER BY part, written_by, written_no',
    [id],
  );

  /// The same in [memory] as the last write of the store.
  Future<void> remember(void Function(SharedChange change) action) async {
    final no =
        (await store.select(
              'SELECT last_change_no FROM own_device WHERE device_id = ?',
              [id],
            )).single.values.single!
            as int;
    final device = SharedDevice(id, data: memory, lastNo: no - 1)
      ..write(at, action);
    memory = device.data;
  }

  /// Makes a saved recipe of [parts].
  Future<String> recipe(
    String name,
    List<Map<String, Object?>> parts, {
    String? folderId,
  }) => store.write((change) async {
    final id = await change.insert(SyncedTable.recipe, {
      'kind': 'saved',
      'name': name,
      'portions': 4,
      'folder_id': folderId,
    });
    for (final (i, it) in parts.indexed) {
      await change.insert(SyncedTable.recipeIngredient, {
        ...it,
        'recipe_id': id,
        'position': i,
      });
    }
    return id;
  });
}

Map<String, Object?> part(
  String source,
  String key, {
  String name = 'Onion',
  num grams = 100,
}) => {
  'food_source': source,
  'food_key': key,
  'food_name': name,
  'nutrients': '{"ENERCC":30.0}',
  'amount': grams,
  'unit': 'g',
  'grams': grams,
};

/// Everything in [data] as text by what it is about, so that a failed test says
/// what is different. The name and values of an own food in a recipe are only
/// copies, and the store lets a gone one be a package, as the pages show it. What
/// is left of gone things is not compared word by word: the store drops a food's
/// name earlier.
Map<String, List<String>> told(SharedData data) {
  final view = SharedView(data);
  String tellContent(Content? it) {
    if (it == null) return 'nothing';
    final parts = [
      for (final its in it.parts)
        () {
          final food = '${its['food_key']}';
          if (its['food_source'] != 'own') {
            return {...its}..removeWhere(
              (key, _) => key == 'food_name' || key == 'nutrients',
            );
          }
          final origin = data.thing(SyncKind.food, food)?.content;
          final isPackage =
              view.isGone(SyncKind.food, food) &&
              origin?['copied_from_source'] == 'product';
          return {
            ...its,
            if (isPackage) ...{
              'food_source': 'product',
              'food_key': origin!['copied_from_key'],
            },
          }..removeWhere((key, _) => key == 'food_name' || key == 'nutrients');
        }(),
    ];
    final values = it.values.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return '$values $parts';
  }

  return {
    for (final area in data.areas.values)
      for (final MapEntry(key: (kind, id), value: thing) in area.things.entries)
        '${kind.name} $id': [
          'in use ${view.isInUse(kind, id)}, gone ${view.isGone(kind, id)}',
          for (final (what, its) in [
            ('content', thing.contents),
            ('return', thing.returns),
            ('move', thing.moves),
          ])
            for (final it in its.values.toList()..sort(_byId))
              '$what ${it.id.by.substring(0, 4)} ${it.id.no} at ${it.at} '
                  'folder ${it.folderId} deleted ${it.deletedAt} '
                  'beaten ${(it.beatenBy.entries.map((it) => '${it.key} ${it.value}').toList()..sort())} '
                  'passed ${it.passedAt} erased ${it.isErased} '
                  'pot ${it.isGoneWithPot} replaced ${it.isReplaced} '
                  'copy ${it.isCopy} knew ${it.knew?.toList()?..sort()} '
                  '${view.isGone(kind, id) ? '' : tellContent(it.content)}',
        ],
  };
}

int _byId(Version a, Version b) => '${a.id.by} ${'${a.id.no}'.padLeft(9)}'
    .compareTo('${b.id.by} ${'${b.id.no}'.padLeft(9)}');

/// The rows that the pages read say the same as the rules.
Future<void> expectRowsFit(SharedPhone phone) async {
  final data = await phone.read();
  final view = SharedView(data);
  for (final kind in SyncKind.values) {
    final table = SyncedTable.of(kind).sqlName;
    final rows = {
      for (final row in await phone.store.select(
        'SELECT * FROM $table${kind == SyncKind.recipe ? " WHERE kind = 'saved'" : ''}',
      ))
        row['id']! as String: row,
    };
    expect(
      rows.keys.where((it) => data.thing(kind, it) == null),
      isEmpty,
      reason: '$table: all rows are known',
    );
    final contents = await readContents(phone.store.select, kind);
    for (final (id, thing) in data.all(kind)) {
      final row = rows[id];
      final reason = '${kind.name} $id ${told(data)['${kind.name} $id']}';
      final isThere = view.content(kind, id) != null && !view.isGone(kind, id);
      expect(row != null, isThere, reason: 'there: $reason');
      if (row == null) continue;
      expect(
        row['deleted_at'] == null,
        view.isInUse(kind, id),
        reason: 'in use: $reason',
      );
      expect(contents[id], view.content(kind, id), reason: reason);
      if (kind == SyncKind.recipe) {
        expect(row['folder_id'], thing.folderId, reason: reason);
      }
    }
  }
  final erased = await phone.store.select('SELECT * FROM erased');
  for (final row in erased) {
    final kind = SyncedTable.values
        .firstWhere((it) => it.sqlName == row['table_name'])
        .kind!;
    final id = row['id']! as String;
    expect(view.isInUse(kind, id), isFalse, reason: '$row');
  }
}

T pick<T>(Random random, List<T> all) => all[random.nextInt(all.length)];
