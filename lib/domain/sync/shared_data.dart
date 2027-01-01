// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'content.dart';
import 'shared_view.dart';
import 'thing.dart';

/// One [SyncArea] as one device has it: what it knows, and all things.
final class AreaData {
  const AreaData({this.knowledge = const {}, this.things = const {}});

  final Knowledge knowledge;
  final Map<ThingKey, Thing> things;

  /// What a device has after reading the other. The order in which devices are
  /// read makes no difference, and reading one again changes nothing.
  ///
  /// Something that only one of them has stays, even if the other claims to
  /// know it. Whoever deletes leaves an entry, so there it was lost.
  AreaData joinedWith(AreaData other) => identical(this, other)
      ? this
      : AreaData(
          knowledge: {
            ...knowledge,
            for (final MapEntry(key: by, value: no) in other.knowledge.entries)
              if (no > (knowledge[by] ?? 0)) by: no,
          },
          things: {
            ...things,
            for (final MapEntry(:key, value: it) in other.things.entries)
              key:
                  things[key]?.joinedWith(it, knowledge, other.knowledge) ?? it,
          },
        );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AreaData &&
          sameMap(knowledge, other.knowledge) &&
          sameMap(things, other.things);

  @override
  int get hashCode => Object.hash(knowledge.length, things.length);
}

/// Everything that one device has of the shared data, also what lies in the bin
/// and what is left of erased things. This is what it writes for the others.
final class SharedData {
  const SharedData([this.areas = const {}]);

  final Map<SyncArea, AreaData> areas;

  AreaData operator [](SyncArea area) => areas[area] ?? const AreaData();

  Thing? thing(SyncKind kind, String id) => this[kind.area].things[(kind, id)];

  Iterable<(String, Thing)> all(SyncKind kind) => [
    for (final MapEntry(key: (its, id), value: thing)
        in this[kind.area].things.entries)
      if (its == kind) (id, thing),
  ];

  /// Only some areas: the others are as if nobody had said anything of them.
  SharedData only(Set<SyncArea> areas) => SharedData({
    for (final MapEntry(key: area, :value) in this.areas.entries)
      if (areas.contains(area)) area: value,
  });

  SharedData joinedWith(SharedData other) {
    final all = _joinedWith(other);
    // Of two corrections of a package, one that is erased must not go before the
    // one that is in use. So it is the package again before the two are compared.
    final view = SharedView(all);
    final mine = _withPackages(view), theirs = other._withPackages(view);
    return identical(mine, this) && identical(theirs, other)
        ? all
        : mine._joinedWith(theirs);
  }

  SharedData _joinedWith(SharedData other) => SharedData({
    ...areas,
    for (final MapEntry(key: area, :value) in other.areas.entries)
      area: this[area].joinedWith(value),
  });

  /// The same object if nothing is to do.
  SharedData _withPackages(SharedView view) {
    final changed = {
      for (final (id, recipe) in all(SyncKind.recipe))
        if (recipe.mapped((it) {
              final content = it.content;
              if (content == null) return it;
              final now = view.withPackages(content);
              return identical(now, content) ? it : it.withContent(now);
            })
            case final now when !identical(now, recipe))
          (SyncKind.recipe, id): now,
    };
    return changed.isEmpty ? this : withThings(changed);
  }

  SharedData withThings(Map<ThingKey, Thing> changed) => SharedData({
    ...areas,
    for (final area in {for (final (kind, _) in changed.keys) kind.area})
      area: AreaData(
        knowledge: this[area].knowledge,
        things: {
          ...this[area].things,
          for (final MapEntry(:key, :value) in changed.entries)
            if (key.$1.area == area) key: value,
        },
      ),
  });

  /// What happens to the bin after reading, and whenever the app starts. An
  /// older version that this device has only just heard of lies there from [now]
  /// on, the same date as for something deleted at that moment. What went there
  /// at a moment that [isOver] is erased. The caller says what that means,
  /// because a phone's clock can be wrong (docs/DATA_FORMAT.md, "How 28 days are
  /// counted"); emptying the bin means all of it.
  SharedData tidied({required int now, required bool Function(int) isOver}) {
    final marked = _changedBy((key, thing) => _markOlder(thing, now, isOver));
    final view = SharedView(marked);
    final erased = marked._changedBy((key, thing) {
      final date = thing.deletedAt;
      return thing.isDeleted &&
              !view.isInUse(key.$1, key.$2) &&
              date != null &&
              isOver(date)
          ? thing.mapped((it) => it.erased())
          : thing;
    });
    return erased._withPackages(SharedView(erased))._withoutLeftovers();
  }

  static Thing _markOlder(Thing its, int now, bool Function(int) isOver) {
    // Deleted, and the file did not know. It lies in the bin from now on, so
    // that nothing vanishes that somebody has just brought along.
    final thing = its.isInUse || !its.isEverDeleted
        ? its
        : its.mapped((it) => it.isCopy ? it.deleted(now) : it);
    final used = thing.used;
    if (used == null) return thing;
    final older = {for (final it in thing.older) it.id};
    final marked = thing.mapped((it) {
      // A move can have the number of the version it was written with.
      if (!identical(thing.contents[it.id], it)) return it;
      if (older.contains(it.id)) {
        final since = thing.olderSince(it) ?? now;
        final marked = it.beaten(used.id, since);
        return isOver(since) ? marked.erased().withContent(null) : marked;
      }
      // Another device still had it.
      return it.isErased &&
              it.content != null &&
              (it.id != used.id || thing.seen != null)
          ? it.withContent(null)
          : it;
    });
    // Without its content, another one is used in its place.
    return marked.used!.id == used.id
        ? marked
        : _markOlder(marked, now, isOver);
  }

  /// Takes the words and numbers out of what is gone. What reading an old state
  /// has brought back goes here again.
  SharedData _withoutLeftovers() {
    final view = SharedView(this);
    // A recipe shows what its own foods say, also after they are erased.
    final needed = {
      for (final (_, recipe) in all(SyncKind.recipe))
        if (!recipe.isGone)
          for (final version in recipe.all)
            for (final part in version.content?.parts ?? const [])
              if (part['food_source'] == 'own') part['food_key'],
    };
    return _changedBy((key, thing) {
      final (kind, id) = key;
      final isLeftover = switch (kind) {
        SyncKind.unitWeight => thing.isGone || view.isOfGoneFood(thing),
        SyncKind.potChange =>
          thing.isGone || view.isOfGonePot(thing) && !view.isOnDay(id, thing),
        SyncKind.pot => view.isGone(kind, id),
        _ => thing.isGone,
      };
      if (!isLeftover) return thing;
      // Day and pot go by the portion that an entry names, also if somebody has
      // deleted that portion without knowing the entry as it is now.
      final isNeeded =
          kind == SyncKind.food && needed.contains(id) ||
          kind == SyncKind.potChange && view.isOnDay(id, thing);
      final used = thing.used;
      bool isKept(Version it) =>
          isNeeded &&
          (used?.content == null
              ? it.content == thing.content
              : identical(it, used));
      return thing.mapped(
        (it) => it.content == null || isKept(it) ? it : it.withContent(null),
      );
    });
  }

  /// For a device whose clock has set dates of the bin too far ahead: those
  /// after [limit] become [to]. The others take them over.
  SharedData redated({required int limit, required int to}) => _changedBy(
    (_, thing) => thing.mapped((it) => it.redated(limit: limit, to: to)),
  );

  SharedData _changedBy(Thing Function(ThingKey, Thing) change) => withThings({
    for (final area in areas.values)
      for (final MapEntry(:key, value: thing) in area.things.entries)
        if (change(key, thing) case final now when !identical(now, thing))
          key: now,
  });

  @override
  bool operator ==(Object other) =>
      other is SharedData &&
      SyncArea.values.every((it) => this[it] == other[it]);

  @override
  int get hashCode => Object.hashAll(SyncArea.values.map((it) => this[it]));
}
