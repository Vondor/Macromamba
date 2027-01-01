// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:sqflite/sqlite_api.dart';

import '../domain/sync/content.dart';
import '../domain/sync/shared_data.dart';
import '../domain/sync/shared_device.dart';
import '../domain/sync/shared_view.dart';
import '../domain/sync/thing.dart';
import 'clock.dart';
import 'shared_rows.dart';
import 'tables.dart';
import 'versions.dart';

/// Keeps the table `version` in step with one write (docs/DATA_FORMAT.md, "Who
/// wrote what"). What a change means for the versions of a thing is not decided
/// here but by [SharedChange], from which every device has it. It gets only the
/// things that the write is about: of a pot also its portions and what was eaten
/// of them.
///
/// Recipes that are not saved stay on this phone, so nothing is noted of them.
final class VersionKeeper {
  VersionKeeper(this._txn, this._deviceId, this._at);

  final Transaction _txn;
  final String _deviceId;
  final int _at;
  SharedChange? _rules;

  /// As they are in the table, of all that [_rules] has.
  final _stored = <ThingKey, Thing>{};

  /// Those of which the content itself was read, and not only that there is one.
  final _withContent = <ThingKey>{};
  final _pots = <String>{};

  /// New in this write, and nothing but that was noted.
  final _isNew = <ThingKey>{};
  final _isSaved = <String, bool>{};

  /// The version that somebody has changed, by the recipe, if another device
  /// has changed that since.
  final _begunFrom = <String, WriteId>{};

  SharedChange get _its => _rules!;
  WriteId get _writeId => _its.writeId;

  /// To be called before every step, with the number of the write.
  Future<void> begin(int changeNo) async => _rules ??= SharedDevice(
    _deviceId,
    lastNo: changeNo - 1,
  ).begin(_at, binDate: await dateForBin(_txn, _at));

  /// What leads back to this moment if the next step fails.
  void Function() remember() {
    final rules = _rules, toRules = rules?.remember();
    final stored = {..._stored}, isSaved = {..._isSaved};
    final begunFrom = {..._begunFrom}, pots = {..._pots};
    final withContent = {..._withContent}, isNew = {..._isNew};
    return () {
      _rules = rules;
      toRules?.call();
      _stored
        ..clear()
        ..addAll(stored);
      _isSaved
        ..clear()
        ..addAll(isSaved);
      _begunFrom
        ..clear()
        ..addAll(begunFrom);
      _pots
        ..clear()
        ..addAll(pots);
      _withContent
        ..clear()
        ..addAll(withContent);
      _isNew
        ..clear()
        ..addAll(isNew);
    };
  }

  Thing? _thing(SyncKind kind, String id) => _its.data.thing(kind, id);

  /// Reads what is known of a thing. To be called before its row changes. A
  /// further [isEdit] of something new has nothing to say.
  Future<void> load(SyncKind kind, String id, {bool isEdit = false}) async {
    if (_thing(kind, id) != null) return;
    if (isEdit && _isNew.contains((kind, id))) return;
    switch (kind) {
      case SyncKind.pot:
        await _loadPot(id);
      case SyncKind.potChange:
        final row = await _txn.rawQuery(
          'SELECT pot_id FROM pot_change WHERE id = ?',
          [id],
        );
        if (row.isNotEmpty) await _loadPot(row.single['pot_id']! as String);
      case _:
        await _add(kind, [id]);
    }
  }

  Future<void> _loadPot(String id) async {
    if (!_pots.add(id)) return;
    await _add(SyncKind.pot, [id]);
    final rows = await _txn.rawQuery(
      'SELECT id, entry_id FROM pot_change WHERE pot_id = ?',
      [id],
    );
    await _add(SyncKind.potChange, [
      for (final it in rows) it['id']! as String,
    ]);
    await _add(SyncKind.dayEntry, [
      for (final it in rows) ?it['entry_id'] as String?,
    ]);
  }

  Future<void> _add(SyncKind kind, Iterable<String> ids) async {
    final things = await readVersions(
      _txn.rawQuery,
      kind,
      ids: {
        for (final id in ids)
          if (_thing(kind, id) == null) id,
      },
    );
    // The rules look into what was taken out of a pot, and compare whatever
    // there is more than one version of.
    final isLookedInto =
        kind == SyncKind.potChange || kind == SyncKind.dayEntry;
    final full = [
      for (final MapEntry(key: id, value: it) in things.entries)
        if (isLookedInto || _begunFrom.containsKey(id) || hasOwnContents(it))
          id,
    ];
    final contents = await readContents(_txn.rawQuery, kind, ids: full);
    for (final id in full) {
      things[id] = withRow(things[id]!, contents[id]);
      _withContent.add((kind, id));
    }
    final all = {
      for (final MapEntry(key: id, value: it) in things.entries) (kind, id): it,
    };
    _stored.addAll(all);
    _its.add(all);
  }

  /// Whether the recipe is one that is shared.
  Future<bool> _isShared(SyncKind kind, String id) async =>
      kind != SyncKind.recipe ||
      (_isSaved[id] ??= (await _txn.rawQuery(
        "SELECT 1 FROM recipe WHERE id = ? AND kind = 'saved'",
        [id],
      )).isNotEmpty);

  /// To be called when the column `kind` of a recipe is written.
  void forgetKind(String id) => _isSaved.remove(id);

  /// Somebody keeps changes of a recipe that they began with the version [from].
  /// If another device has changed the recipe since, they have not seen that. To
  /// be called before anything of it is written.
  Future<void> beginFrom(String recipeId, WriteId from) async {
    await load(SyncKind.recipe, recipeId);
    final thing = _thing(SyncKind.recipe, recipeId);
    if (thing == null || thing.used?.id == from) return;
    _begunFrom[recipeId] = from;
    final content = (await readContents(
      _txn.rawQuery,
      SyncKind.recipe,
      ids: [recipeId],
    ))[recipeId];
    final now = withRow(thing, content);
    final key = (SyncKind.recipe, recipeId);
    _withContent.add(key);
    _stored[key] = now;
    _its.add({key: now});
  }

  /// The row was written by the user. With [savedAt] it came out of a file that
  /// was saved then, and is nothing that they have written themselves.
  Future<void> edited(SyncKind kind, String id, {int? savedAt}) async {
    if (!await _isShared(kind, id)) return;
    final key = (kind, id);
    if (_isNew.contains(key) && _thing(kind, id) == null) return;
    final before = _thing(kind, id);
    if (before == null && kind != SyncKind.potChange) {
      _isNew.add(key);
      return _insertNew(kind, id, savedAt);
    }
    final hasContent = _withContent.contains(key) || before == null;
    if (!hasContent &&
        before.returns.isEmpty &&
        before.contents.length == 1 &&
        (before.contents[_writeId]?.isLive ?? false)) {
      return;
    }
    final content = hasContent
        ? (await readContents(_txn.rawQuery, kind, ids: [id]))[id]!
        : contentOfRow;
    if (before == null) {
      _withContent.add(key);
      await _loadPot(content['pot_id']! as String);
    }
    if (savedAt != null && (before?.used?.isCopy ?? false)) {
      // It is still only what files say.
      _its.add({
        key: before!.changed(
          contents: {
            _writeId: Version(
              _writeId,
              at: savedAt,
              content: content,
              isCopy: true,
            ),
          },
        ),
      });
    } else {
      _its.put(kind, id, content, from: _begunFrom[id]);
    }
    await _store();
    if (kind == SyncKind.recipe) await _seenBy(id, before!.used?.id);
  }

  /// Somebody who is changing the recipe has seen what happens to it on this
  /// phone.
  Future<void> _seenBy(String recipeId, WriteId? before) async {
    if (before == null || before == _writeId) return;
    await _txn.rawUpdate(
      "UPDATE recipe SET begun_by = ?, begun_no = ? WHERE kind = 'draft' "
      'AND origin_id = ? AND begun_by = ? AND begun_no = ?',
      [_writeId.by, _writeId.no, recipeId, before.by, before.no],
    );
  }

  Future<void> _insertNew(SyncKind kind, String id, int? savedAt) async {
    Object? folderId;
    var movedAt = savedAt ?? _at;
    if (kind == SyncKind.recipe) {
      final row = (await _txn.rawQuery(
        'SELECT folder_id, folder_set_at FROM recipe WHERE id = ?',
        [id],
      )).single;
      folderId = row['folder_id'];
      movedAt = row['folder_set_at'] as int? ?? movedAt;
      if (folderId != null) {
        await _txn.update(
          'recipe',
          {'folder_set_at': movedAt},
          where: 'id = ?',
          whereArgs: [id],
        );
      }
    }
    final batch = _txn.batch();
    insertVersion(batch, kind, id, _writeId, at: _at, savedAt: savedAt);
    if (folderId != null) {
      insertVersion(
        batch,
        kind,
        id,
        _writeId,
        at: movedAt,
        savedAt: savedAt,
        folderId: folderId as String,
      );
    }
    await batch.commit(noResult: true);
  }

  /// The row went to the bin.
  Future<void> deleted(SyncKind kind, String id) async {
    if (!await _isShared(kind, id) || _thing(kind, id) == null) return;
    _its.delete(kind, id);
    await _store(written: (kind, id));
  }

  /// The row came back.
  Future<void> restored(SyncKind kind, String id) async {
    if (!await _isShared(kind, id) || _thing(kind, id) == null) return;
    _its.bringBack(kind, id);
    await _store(written: (kind, id));
  }

  Future<void> moved(String recipeId, String? folderId) async {
    if (!await _isShared(SyncKind.recipe, recipeId)) return;
    if (_thing(SyncKind.recipe, recipeId) == null) return;
    _its.move(recipeId, folderId);
    await _store();
  }

  /// What can only be said at the end: whether a pot has lost the last portion
  /// that kept it, and whether what somebody has kept is used.
  Future<void> finish() async {
    if (_rules == null) return;
    _its.done();
    await _store();
    await _keepPots();
    for (final id in _begunFrom.keys) {
      final thing = _thing(SyncKind.recipe, id)!;
      if (thing.used?.id == _writeId || thing.content == null) continue;
      await writeRow(
        _txn,
        SyncKind.recipe,
        id,
        thing,
        content: thing.content!,
        isInUse: thing.isInUse,
      );
    }
  }

  /// A pot is in use as long as somebody has a portion of it, so its row can
  /// change with those of its portions. Not before the end: a portion that is
  /// corrected is taken out of the pot and then taken anew.
  Future<void> _keepPots() async {
    final view = SharedView(_its.data);
    for (final id in _pots) {
      final thing = _thing(SyncKind.pot, id);
      final row = await _txn.rawQuery(
        'SELECT deleted_at FROM pot WHERE id = ?',
        [id],
      );
      if (thing == null || row.isEmpty) continue;
      final isInUse = view.isInUse(SyncKind.pot, id);
      if (isInUse == (row.single['deleted_at'] == null)) continue;
      final batch = _txn.batch();
      _setInUse(batch, SyncKind.pot, id, thing, isInUse: isInUse);
      await batch.commit(noResult: true);
    }
  }

  void _setInUse(
    Batch batch,
    SyncKind kind,
    String id,
    Thing thing, {
    required bool isInUse,
  }) => batch.update(
    SyncedTable.of(kind).sqlName,
    {
      'deleted_at': isInUse ? null : thing.deletedAt,
      'changed_by': _writeId.by,
      'change_no': _writeId.no,
      'changed_at': _at,
    },
    where: 'id = ?',
    whereArgs: [id],
  );

  /// Writes what the rules have changed. Something else than the [written] row
  /// can go to the bin, or come back, with it.
  Future<void> _store({ThingKey? written}) async {
    final changed = <ThingKey, Thing>{
      for (final area in _its.data.areas.values)
        for (final MapEntry(:key, value: it) in area.things.entries)
          if (!identical(it, _stored[key])) key: it,
    };
    if (changed.isEmpty) return;
    final before = SharedView(const SharedData().withThings(_stored));
    final now = SharedView(_its.data);
    final batch = _txn.batch();
    for (final MapEntry(:key, value: it) in changed.entries) {
      final (kind, id) = key;
      final old = _stored[key];
      writeVersions(batch, kind, id, before: old, now: it, row: it.content);
      if (old == null || key == written || kind == SyncKind.pot) continue;
      final isInUse = now.isInUse(kind, id);
      if (isInUse == before.isInUse(kind, id)) continue;
      _setInUse(batch, kind, id, it, isInUse: isInUse);
    }
    await batch.commit(noResult: true);
    _stored.addAll(changed);
  }
}

/// Notes that the row [id] is new, or with [folderId] that it was moved there.
/// With [savedAt] both came out of a file.
void insertVersion(
  Batch batch,
  SyncKind kind,
  String id,
  WriteId writeId, {
  required int at,
  int? savedAt,
  String? folderId,
  Set<String>? knew,
}) => batch.insert(
  'version',
  rowOfVersion(
    SyncedTable.of(kind).sqlName,
    id,
    folderId == null ? 'content' : 'move',
    Version(
      writeId,
      at: savedAt ?? at,
      content: folderId != null && savedAt != null ? null : contentOfRow,
      folderId: folderId,
      isCopy: savedAt != null,
      knew: knew,
    ),
    row: contentOfRow,
  ),
  conflictAlgorithm: ConflictAlgorithm.replace,
);
