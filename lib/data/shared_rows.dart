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
  // Whoever has this database has all that was ever written in it. But only what
  // was written in an area is said there: the last number of this phone goes up
  // with every meal that is logged, and whoever gets only the recipes must not
  // see that. A write that replaces another has a higher number, so the highest
  // one that is left says it, together with what was noted in `sync_state`
  // before another device replaced something.
  final knowledge = {for (final it in SyncArea.values) it: <String, int>{}};
  for (final it in SyncArea.values) {
    final its = knowledge[it]!;
    for (final thing in areas[it]!.values) {
      for (final Version(:id) in thing.all) {
        if (id.no > (its[id.by] ?? 0)) its[id.by] = id.no;
      }
    }
  }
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

/// What the rules say of the pots, or of the one [potId], or null as long as
/// this phone has never read the days of another device: then what the rows say is
/// enough, and nobody has to wait for more.
Future<SharedView?> readPots(Reader select, {String? potId}) async {
  final others = await select(
    "SELECT 1 FROM sync_state WHERE area = 'days' "
    'AND device_id NOT IN (SELECT device_id FROM own_device) LIMIT 1',
  );
  if (others.isEmpty) return null;
  final things = <ThingKey, Thing>{};
  Future<Iterable<Content>> read(SyncKind kind, Iterable<String>? ids) async {
    final contents = await readContents(select, kind, ids: ids);
    final its = (await readVersions(
      select,
      kind,
      ids: ids,
    )).map((id, it) => MapEntry((kind, id), withRow(it, contents[id])));
    things.addAll(its);
    return its.values.map((it) => it.content).nonNulls;
  }

  await read(SyncKind.pot, potId == null ? null : [potId]);
  final changes = await read(SyncKind.potChange, switch (potId) {
    null => null,
    // Also one whose row is gone, but that an entry of a day still names.
    final id => {
      for (final row in await select(
        '''
SELECT id FROM pot_change WHERE pot_id = ?
  UNION SELECT id FROM version WHERE table_name = 'pot_change'
    AND content IS NOT NULL AND instr(content, ?) > 0''',
        [id, id],
      ))
        row['id']! as String,
    },
  });
  await read(SyncKind.dayEntry, {
    for (final it in changes) ?it['entry_id'] as String?,
  });
  return SharedView(const SharedData().withThings(things));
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
  SharedData data, {
  void Function(double done)? onProgress,
}) async {
  final (data: before, :rows) = await _read(txn.rawQuery);
  final view = SharedView(data), viewBefore = SharedView(before);
  final count = data.areas.values.fold(0, (all, it) => all + it.things.length);
  var done = 0;
  for (final kind in SyncKind.values) {
    var batch = txn.batch();
    for (final (id, thing) in data.all(kind)) {
      if (++done % _atOnce == 0) {
        await batch.commit(noResult: true);
        batch = txn.batch();
        onProgress?.call(done / count);
        // The pages stay alive between two of them.
        await Future<void>.delayed(Duration.zero);
      }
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

const _atOnce = 200;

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
      if (by == deviceId && no > (own[by] ?? 0)) {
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
