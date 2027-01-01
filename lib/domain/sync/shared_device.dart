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
  ///
  /// A store that does not read everything says with [lastNo] which number it has
  /// given out last.
  SharedDevice(this.id, {this.data = const SharedData(), int? lastNo})
    : _lastNo =
          lastNo ??
          data.areas.values.fold(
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
    final change = begin(at, binDate: binDate);
    final result = action(change);
    data = change.done();
    return result;
  }

  /// The same as [write] in single steps, for a store that has to read between
  /// them. Nothing of it is in [data]: what comes of it, [SharedChange.done]
  /// says.
  SharedChange begin(int at, {int? binDate}) =>
      SharedChange._(this, (by: id, no: ++_lastNo), at, binDate ?? at);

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

  /// Pots of which a portion was put back, and those that were deleted.
  final _putBackInto = <String>{}, _deletedPots = <String>{};

  /// What the data are after the steps so far.
  SharedData get data => _data;

  /// Adds things as they were before this write, which the store has read only
  /// now.
  void add(Map<ThingKey, Thing> things) {
    _device.data = _device.data.withThings(things);
    _data = _data.withThings(things);
  }

  /// What leads back to this moment, if one of the next steps fails.
  void Function() remember() {
    final data = _data, areas = {..._areas};
    final putBackInto = {..._putBackInto}, deletedPots = {..._deletedPots};
    void setTo(Set<Object> now, Set<Object> before) => now
      ..clear()
      ..addAll(before);
    return () {
      _data = data;
      setTo(_areas, areas);
      setTo(_putBackInto, putBackInto);
      setTo(_deletedPots, deletedPots);
    };
  }

  /// The end of the write.
  SharedData done() {
    for (final pot in _putBackInto.difference(_deletedPots)) {
      // Only that portion kept a pot that another device had deleted.
      if (_wasInUse(pot) && !SharedView(_data).isInUse(SyncKind.pot, pot)) {
        _toBinNow(SyncKind.pot, pot);
      }
    }
    return SharedData({
      ..._data.areas,
      for (final area in _areas)
        area: AreaData(
          knowledge: {..._data[area].knowledge, _device.id: writeId.no},
          things: _data[area].things,
        ),
    });
  }

  /// Before this write. Correcting a portion takes the old one out first, which
  /// may be all that keeps the pot.
  bool _wasInUse(String pot) =>
      SharedView(_device.data).isInUse(SyncKind.pot, pot);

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
    var written = Version(
      writeId,
      at: _at,
      content: content,
      knew: content['kind'] == 'corrected' && kind == SyncKind.potChange
          ? SharedView(_data).takenFrom('${content['pot_id']}')
          : null,
    );
    if (kind == SyncKind.potChange) written = _ofPot(written, content);
    final used = thing.used;
    final began = thing.contents[from]?.content;
    // A second step of this write changes the same version again.
    final isAgain = thing.contents.containsKey(writeId);
    if (from != null &&
        !isAgain &&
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
        contents: {
          ...isAgain ? thing.contents : _passed(thing),
          writeId: written,
        },
        moves: thing.moves.map((id, it) => MapEntry(id, it.replaced())),
      ),
    );
  }

  /// Something out of a file that was saved at [savedAt], with the folder of a
  /// recipe. What this device knows already stays as it is, also in the bin and
  /// erased. Another device may know something newer: then that counts, and what
  /// it has deleted stays deleted, but lies in the bin here for four weeks.
  ///
  /// [knew] is what a count of a pot had taken in, worked out from the order in
  /// the file.
  void takeFromFile(
    SyncKind kind,
    String id,
    Content content, {
    required int savedAt,
    String? folderId,
    Set<String>? knew,
  }) {
    if (_data.thing(kind, id) != null) return;
    _set(
      kind,
      id,
      Thing(
        contents: {
          writeId: Version(
            writeId,
            at: savedAt,
            content: content,
            isCopy: true,
            knew: knew,
          ),
        },
        moves: {
          if (folderId != null)
            writeId: Version(
              writeId,
              at: savedAt,
              folderId: folderId,
              isCopy: true,
            ),
        },
      ),
    );
  }

  /// Only a portion taken from a pot that is in use keeps that pot. Whoever
  /// corrects what was eaten from a deleted one does not want it back, and
  /// neither does a file with a portion of a pot that is not here.
  Version _ofPot(Version it, Content change) {
    final pot = '${change['pot_id']}';
    return SharedView(_data).isInUse(SyncKind.pot, pot) ||
            !_deletedPots.contains(pot) && _wasInUse(pot)
        ? it
        : it.goneWithPot();
  }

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
  ///
  /// If two devices corrected an entry of a day, each took its portions out of
  /// the pot anew. The entry names only one of these changes; deleting that one
  /// deletes the others too, or they would be left when the entry is removed.
  void delete(SyncKind kind, String id) {
    _deleteOne(kind, id);
    if (kind != SyncKind.potChange) return;
    final change = _data.thing(kind, id)!.content;
    if (change == null) return;
    final pot = '${change['pot_id']}', entry = change['entry_id'];
    _putBackInto.add(pot);
    if (entry == null) return;
    for (final other in SharedView(_data).changesOf(pot)) {
      final its = _data.thing(kind, other)!;
      if (its.isInUse &&
          its.content!['entry_id'] == entry &&
          !its.contents.containsKey(writeId)) {
        _deleteOne(kind, other);
      }
    }
  }

  void _deleteOne(SyncKind kind, String id) {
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
      _toBinNow(kind, id);
    }
    if (kind != SyncKind.pot) return;
    _deletedPots.add(id);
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

  /// Its four weeks begin now.
  void _toBinNow(SyncKind kind, String id) {
    final thing = _data.thing(kind, id)!;
    final again = Version(writeId, at: _at, content: thing.content);
    _set(kind, id, thing.changed(returns: {writeId: again.deleted(_binDate)}));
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

  /// Uses an older version again. The one used so far takes its place in the bin.
  void useOlder(SyncKind kind, String id, WriteId version) {
    final now = _data.thing(kind, id)!;
    final it = now.contents[version]!, used = now.used!;
    put(kind, id, it.content!);
    final thing = _data.thing(kind, id)!;
    _set(
      kind,
      id,
      thing.changed(
        contents: {
          ...thing.contents,
          if (used.id != version && used.content != null)
            used.id: used.passed(_binDate),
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
  /// of the recipes. An ingredient of an earlier correction that is erased counts
  /// as one of the package, since that is what the recipe shows.
  ///
  /// The id of the new food has to come after those of the erased ones, because
  /// of two own foods in the same version the one with the later id is used
  /// ([Content.joinedWith]).
  void useOwnFood(String source, String key, String foodId) {
    final view = SharedView(_data);
    final gone = {
      for (final (id, food) in _data.all(SyncKind.food))
        if (source == 'product' &&
            food.content?['copied_from_source'] == source &&
            food.content?['copied_from_key'] == key &&
            view.isGone(SyncKind.food, id))
          id,
    };
    bool isIt(Map<String, Object?> part) =>
        part['food_source'] == source && part['food_key'] == key ||
        part['food_source'] == 'own' && gone.contains(part['food_key']);
    for (final (id, recipe) in _data.all(SyncKind.recipe)) {
      final now = recipe.mapped((it) {
        final content = it.content;
        if (content == null || !content.parts.any(isIt)) return it;
        return it.withContent(
          Content(
            content.values,
            parts: [
              for (final it in content.parts)
                isIt(it)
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
