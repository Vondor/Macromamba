// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'content.dart';
import 'shared_data.dart';
import 'shared_view.dart';
import 'thing.dart';

/// One device with its [data]. It writes only that and reads that of the
/// others. All in memory: what the store must do is the same.
final class SharedDevice {
  /// With [data] of a copy or an older state it needs a new [id], because the
  /// numbers of the old one may be in use elsewhere.
  SharedDevice(this.id, {this.data = const SharedData()})
    : _lastNo = data.areas.values.fold(
        0,
        (last, it) => math.max(last, it.knowledge[id] ?? 0),
      );

  final String id;
  SharedData data;
  int _lastNo;

  SharedView get view => SharedView(data);

  /// Everything in [action] is one write at the time [at] of this device's
  /// clock. [binDate] is what it writes for something that goes to the bin, if
  /// that clock is not believed (docs/DATA_FORMAT.md, "How 28 days are counted").
  T write<T>(int at, T Function(SharedChange change) action, {int? binDate}) {
    final change = SharedChange._(
      this,
      (by: id, no: ++_lastNo),
      at,
      binDate ?? at,
    );
    final result = action(change);
    data = change._done();
    return result;
  }

  /// Takes over what the [others] have written, however old that is, and then
  /// tidies the bin ([SharedData.tidied]).
  void read(
    Iterable<SharedData> others, {
    required int now,
    required bool Function(int) isOver,
  }) => data = others
      .fold(data, (all, it) => all.joinedWith(it))
      .tidied(now: now, isOver: isOver);
}

/// What the user can do, in one write.
final class SharedChange {
  SharedChange._(this._device, this.writeId, this._at, this._binDate)
    : _data = _device.data;

  final SharedDevice _device;

  /// The number of this write, for whoever has to remember it.
  final WriteId writeId;
  final int _at;
  final int _binDate;
  SharedData _data;
  final _areas = <SyncArea>{};

  SharedData _done() => SharedData({
    ..._data.areas,
    for (final area in _areas)
      area: AreaData(
        knowledge: {..._data[area].knowledge, _device.id: writeId.no},
        things: _data[area].things,
      ),
  });

  void _set(SyncKind kind, String id, Thing thing) {
    _areas.add(kind.area);
    _data = _data.withThings({(kind, id): thing});
  }

  /// Makes a new thing or changes one. One in the bin, or an erased one, is in
  /// use again with only the new content.
  ///
  /// [from] is the version that somebody began to change, if that was a while
  /// ago. If another device has changed the thing since, the user has not seen
  /// that, so both stay and count as written without knowing of each other.
  void put(SyncKind kind, String id, Content content, {WriteId? from}) {
    final thing = _data.thing(kind, id) ?? Thing();
    var written = Version(writeId, at: _at, content: content);
    if (kind == SyncKind.potChange) written = _ofPot(written, content);
    final used = thing.used;
    final began = thing.contents[from]?.content;
    if (from != null &&
        used?.content != null &&
        used!.id != from &&
        (began == null || !used.content!.isSameAs(began))) {
      final contents = {...thing.contents, writeId: written}..remove(from);
      return _set(kind, id, thing.changed(contents: contents));
    }
    _set(
      kind,
      id,
      Thing(
        contents: {..._passed(thing), writeId: written},
        moves: thing.moves.map((id, it) => MapEntry(id, it.withContent(null))),
      ),
    );
  }

  /// Only a portion taken from a pot that is in use keeps that pot. Whoever
  /// corrects what was eaten from a deleted one does not want it back, and
  /// neither does a file with a portion of a pot that is not here.
  Version _ofPot(Version it, Content change) =>
      SharedView(_data).isInUse(SyncKind.pot, '${change['pot_id']}')
      ? it
      : it.goneWithPot();

  /// The older versions of [thing], which lie in the bin and stay there.
  Versions _passed(Thing thing) => {
    for (final it in thing.older)
      it.id: it.passed(thing.olderSince(it) ?? _binDate),
  };

  /// Into a folder, or into none. No edit: an edit on another device stays.
  void move(String recipeId, String? folderId) {
    final thing = _data.thing(SyncKind.recipe, recipeId)!;
    final last = newestOf(thing.moves.values);
    // Later than the last one, whatever the clock says.
    final at = last == null || last.at < _at ? _at : last.at + 1;
    _set(
      SyncKind.recipe,
      recipeId,
      thing.changed(
        moves: {
          writeId: Version(
            writeId,
            at: at,
            content: thing.content,
            folderId: folderId,
          ),
        },
      ),
    );
  }

  /// Into the bin. That holds for what this device knows of the thing; what
  /// another one writes without knowing of it keeps the thing in use.
  void delete(SyncKind kind, String id) {
    final thing = _data.thing(kind, id)!;
    final older = _passed(thing);
    _set(
      kind,
      id,
      thing
          .changed(contents: {...thing.contents, ...older})
          .mapped((it) => it.deleted(_binDate)),
    );
    if (!_data.thing(kind, id)!.all.any(_wentNow)) {
      // It was in the bin before, and kept only by what another device wrote.
      // Its four weeks begin now.
      final again = Version(writeId, at: _at, content: thing.content);
      _set(
        kind,
        id,
        _data
            .thing(kind, id)!
            .changed(returns: {writeId: again.deleted(_binDate)}),
      );
    }
    if (kind != SyncKind.pot) return;
    for (final change in SharedView(_data).changesOf(id)) {
      _set(
        SyncKind.potChange,
        change,
        _data
            .thing(SyncKind.potChange, change)!
            .mapped((it) => it.goneWithPot()),
      );
    }
  }

  bool _wentNow(Version it) =>
      it.deletedAt == _binDate && it.passedAt == null && !it.isErased;

  /// Out of the bin again, as it was.
  void bringBack(SyncKind kind, String id) {
    final thing = _data.thing(kind, id)!;
    final content = thing.content;
    if (content == null) throw StateError('erased');
    final back = Version(writeId, at: _at, content: content);
    _set(
      kind,
      id,
      thing.changed(
        returns: {
          writeId: kind == SyncKind.potChange ? _ofPot(back, content) : back,
        },
      ),
    );
  }

  /// Makes an older version of a recipe a recipe of its own beside it, with
  /// [newId] and in the same folder.
  void bringBackOlder(String recipeId, WriteId version, String newId) {
    final thing = _data.thing(SyncKind.recipe, recipeId)!;
    final it = thing.contents[version]!;
    put(SyncKind.recipe, newId, it.content!);
    if (thing.folderId case final folder?) move(newId, folder);
    _set(
      SyncKind.recipe,
      recipeId,
      thing.changed(
        contents: {
          ...thing.contents,
          version: it
              .passed(thing.olderSince(it) ?? _binDate)
              .erased()
              .withContent(null),
        },
      ),
    );
  }

  /// Every ingredient made of the food [source] [key] is one of the own food
  /// [foodId] from now on, as when somebody corrects a package. That is no edit
  /// of the recipes.
  void useOwnFood(String source, String key, String foodId) {
    for (final (id, recipe) in _data.all(SyncKind.recipe)) {
      final now = recipe.mapped((it) {
        final content = it.content;
        if (content == null ||
            !content.parts.any(
              (it) => it['food_source'] == source && it['food_key'] == key,
            )) {
          return it;
        }
        return it.withContent(
          Content(
            content.values,
            parts: [
              for (final it in content.parts)
                it['food_source'] == source && it['food_key'] == key
                    ? {...it, 'food_source': 'own', 'food_key': foodId}
                    : it,
            ],
          ),
        );
      });
      if (!identical(now, recipe)) _set(SyncKind.recipe, id, now);
    }
  }
}
