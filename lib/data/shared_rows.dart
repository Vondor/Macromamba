// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import '../domain/sync/content.dart';
import '../domain/sync/shared_data.dart';
import '../domain/sync/shared_view.dart';
import '../domain/sync/thing.dart';
import 'device_id.dart';
import 'stored_values.dart';
import 'tables.dart';
import 'versions.dart';

/// Everything that this phone has of what own devices share, as the rules in
/// `lib/domain/sync/` have it. Nothing of the unfinished meal, of changes that
/// nobody has kept and of the settings is in it.
Future<SharedData> readShared(Reader select) async =>
    (await _read(select)).data;

Future<({SharedData data, Map<ThingKey, Content> rows})> _read(
  Reader select,
) async {
  final areas = {for (final it in SyncArea.values) it: <ThingKey, Thing>{}};
  final rows = <ThingKey, Content>{};
  for (final kind in SyncKind.values) {
    final contents = await readContents(select, kind);
    final things = await readVersions(select, kind);
    for (final MapEntry(key: id, value: it) in things.entries) {
      areas[kind.area]![(kind, id)] = withRow(it, contents[id]);
    }
    for (final MapEntry(key: id, value: it) in contents.entries) {
      if (things.containsKey(id)) rows[(kind, id)] = it;
    }
  }
  // Whoever has this database has all that was ever written in it.
  final own = {
    for (final row in await select(
      'SELECT device_id, last_change_no FROM own_device '
      'WHERE last_change_no > 0',
    ))
      row['device_id']! as String: row['last_change_no']! as int,
  };
  final knowledge = {
    for (final it in SyncArea.values) it: {...own},
  };
  for (final row in await select(
    'SELECT device_id, area, change_no FROM sync_state',
  )) {
    final its = knowledge[SyncArea.values.asNameMap()[row['area']]];
    final id = row['device_id']! as String, no = row['change_no']! as int;
    if (its != null && no > (its[id] ?? 0)) its[id] = no;
  }
  return (
    data: SharedData({
      for (final it in SyncArea.values)
        it: AreaData(knowledge: knowledge[it]!, things: areas[it]!),
    }),
    rows: rows,
  );
}

/// Makes the database what [data] says: what came of [readShared] and the data of
/// the other devices. What is the same already is not touched, and nothing of it
/// is a change of this phone.
///
/// An own food gives its name and values to everything that is made of it, also
/// to the unfinished meal.
Future<void> writeShared(
  Transaction txn,
  String deviceId,
  SharedData data,
) async {
  final (data: before, :rows) = await _read(txn.rawQuery);
  final view = SharedView(data), viewBefore = SharedView(before);
  for (final kind in SyncKind.values) {
    final batch = txn.batch();
    for (final (id, thing) in data.all(kind)) {
      final key = (kind, id);
      final old = before.thing(kind, id);
      final row = rows[key];
      final content = view.isGone(kind, id) ? null : view.content(kind, id);
      if (content == null) {
        if (row != null || thing.isGone && !(old?.isGone ?? false)) {
          await _removeRow(txn, kind, id, thing);
        }
      } else if (row != content ||
          view.isInUse(kind, id) != viewBefore.isInUse(kind, id) ||
          !view.isInUse(kind, id) && thing.deletedAt != old?.deletedAt ||
          thing.folderId != old?.folderId) {
        await writeRow(
          txn,
          kind,
          id,
          thing,
          content: content,
          isInUse: view.isInUse(kind, id),
        );
      }
      if (kind == SyncKind.food && (content == null || content != row)) {
        await _passOnFood(txn, view, id, content, row);
      }
      if (!identical(thing, old)) {
        writeVersions(batch, kind, id, before: old, now: thing, row: content);
      }
    }
    await batch.commit(noResult: true);
  }
  await _writeKnowledge(txn, deviceId, data);
}

/// To what stays on this phone, and to ingredients that were taken out and can
/// be put back. A saved recipe gets it with its row.
Future<void> _passOnFood(
  Transaction txn,
  SharedView view,
  String id,
  Content? now,
  Content? before,
) async {
  if (now != null) {
    await txn.rawUpdate(
      '''
UPDATE recipe_ingredient SET food_name = ?, nutrients = ?
  WHERE food_source = 'own' AND food_key = ?
    AND (food_name <> ? OR nutrients <> ?)''',
      [now['name'], now['nutrients'], id, now['name'], now['nutrients']],
    );
  } else if (before != null &&
      before['copied_from_source'] == 'product' &&
      view.isInUse(SyncKind.product, '${before['copied_from_key']}')) {
    // Erased: only the package says now where the values come from.
    await txn.rawUpdate(
      '''
UPDATE recipe_ingredient SET food_source = 'product', food_key = ?
  WHERE food_source = 'own' AND food_key = ?''',
      [before['copied_from_key'], id],
    );
  }
}

Future<void> _removeRow(
  Transaction txn,
  SyncKind kind,
  String id,
  Thing thing,
) async {
  final table = SyncedTable.of(kind).sqlName;
  if (kind == SyncKind.recipe) {
    await txn.delete(
      'recipe_ingredient',
      where: 'recipe_id = ?',
      whereArgs: [id],
    );
  }
  await txn.delete(table, where: 'id = ?', whereArgs: [id]);
  final last = newestOf(thing.all);
  if (!thing.isGone || last == null || thing.deletedAt == null) return;
  await txn.insert('erased', {
    'id': id,
    'table_name': table,
    'changed_by': last.id.by,
    'change_no': last.id.no,
    'changed_at': last.at,
    'deleted_at': thing.deletedAt,
  }, conflictAlgorithm: ConflictAlgorithm.replace);
}

/// Writes the row of a thing with its [content]. The columns that say who wrote
/// it are those of the version that is used, so that a count of a pot finds what
/// was written before it.
Future<void> writeRow(
  Transaction txn,
  SyncKind kind,
  String id,
  Thing thing, {
  required Content content,
  required bool isInUse,
}) async {
  final table = SyncedTable.of(kind).sqlName;
  final used = thing.used!;
  final move =
      newestOf(thing.moves.values.where((it) => !it.isCopy)) ??
      newestOf(thing.moves.values);
  final values = {
    ...storedValues(content.values),
    'changed_by': used.id.by,
    'change_no': used.id.no,
    'changed_at': used.at,
    'deleted_at': isInUse ? null : thing.deletedAt ?? used.at,
    if (kind == SyncKind.recipe) ...{
      'kind': 'saved',
      'folder_id': move?.folderId,
      'folder_set_at': move?.at,
      'edited_by': used.id.by,
      'edited_no': used.id.no,
      'edited_at': used.at,
    },
  };
  await txn.delete(
    'erased',
    where: 'id = ? AND table_name = ?',
    whereArgs: [id, table],
  );
  final count = await txn.update(
    table,
    values,
    where: 'id = ?',
    whereArgs: [id],
  );
  if (count == 0) await txn.insert(table, {...values, 'id': id});
  if (kind == SyncKind.recipe) await _writeParts(txn, id, used, content.parts);
}

/// The ingredients that are there already keep their rows.
Future<void> _writeParts(
  Transaction txn,
  String recipeId,
  Version used,
  List<Map<String, Object?>> parts,
) async {
  Object placeOf(Map<String, Object?> it) => (
    it['position'],
    // An own food can have taken the place of a package, and the other way
    // round.
    it['food_source'] == 'basic' ? it['food_key'] : null,
  );
  final there = <Object, List<Map<String, Object?>>>{};
  for (final row in await txn.query(
    'recipe_ingredient',
    where: 'recipe_id = ? AND deleted_at IS NULL',
    whereArgs: [recipeId],
    orderBy: 'position, id',
  )) {
    (there[placeOf(row)] ??= []).add(row);
  }
  final batch = txn.batch();
  final stamp = {
    'changed_by': used.id.by,
    'change_no': used.id.no,
    'changed_at': used.at,
  };
  for (final part in parts) {
    final values = storedValues(part);
    final its = there[placeOf(part)];
    if (its == null || its.isEmpty) {
      batch.insert('recipe_ingredient', {
        ...values,
        ...stamp,
        'id': newId(),
        'recipe_id': recipeId,
      });
      continue;
    }
    final row = its.removeAt(0);
    if (values.entries.every((it) => row[it.key] == it.value)) continue;
    batch.update(
      'recipe_ingredient',
      {...values, ...stamp},
      where: 'id = ?',
      whereArgs: [row['id']],
    );
  }
  for (final row in there.values.expand((it) => it)) {
    batch.delete('recipe_ingredient', where: 'id = ?', whereArgs: [row['id']]);
  }
  await batch.commit(noResult: true);
}

Future<void> _writeKnowledge(
  Transaction txn,
  String deviceId,
  SharedData data,
) async {
  final own = {
    for (final row in await txn.query('own_device'))
      row['device_id']: row['last_change_no']! as int,
  };
  for (final MapEntry(key: area, value: it) in data.areas.entries) {
    for (final MapEntry(key: by, value: no) in it.knowledge.entries) {
      if (no <= (own[by] ?? 0)) continue;
      if (by == deviceId) {
        // Then somebody else writes under this id.
        throw StateError('a number that was not given out yet');
      }
      final count = await txn.rawUpdate(
        'UPDATE sync_state SET change_no = MAX(change_no, ?) '
        'WHERE device_id = ? AND area = ?',
        [no, by, area.name],
      );
      if (count == 0) {
        await txn.insert('sync_state', {
          'device_id': by,
          'area': area.name,
          'change_no': no,
        });
      }
    }
  }
}
