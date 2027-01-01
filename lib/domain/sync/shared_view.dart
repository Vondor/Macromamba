// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../pot.dart';
import 'content.dart';
import 'shared_data.dart';
import 'thing.dart';

/// A version that another one was used in place of. [since] is null until
/// [SharedData.tidied] has seen it.
typedef OlderVersion = ({WriteId id, Content content, int? since});

/// What the user sees of the shared data. It only depends on the data, so two
/// devices with the same data show the same.
final class SharedView {
  SharedView(this.data);

  final SharedData data;

  /// Whether it is in use, neither in the bin nor gone.
  bool isInUse(SyncKind kind, String id) {
    final thing = data.thing(kind, id);
    if (thing == null || thing.content == null) return false;
    return switch (kind) {
      // Whoever took a portion while somebody else deleted the pot still has it.
      SyncKind.pot =>
        thing.isInUse || (_changes[id] ?? const []).any(_holdsPot),
      _ => thing.isInUse,
    };
  }

  bool isInBin(SyncKind kind, String id) {
    final thing = data.thing(kind, id);
    return thing != null &&
        thing.content != null &&
        !thing.isInUse &&
        !thing.isGone &&
        !isInUse(kind, id);
  }

  bool isGone(SyncKind kind, String id) =>
      (data.thing(kind, id)?.isGone ?? false) && !isInUse(kind, id);

  /// What is used of it, also from the bin. Every ingredient of an own food has
  /// the name and values that the food has now.
  Content? content(SyncKind kind, String id) {
    final its = data.thing(kind, id)?.content;
    return its == null ? null : _withFoods(its);
  }

  /// The ids of all in use.
  Set<String> inUse(SyncKind kind) => {
    for (final (id, _) in data.all(kind))
      if (isInUse(kind, id)) id,
  };

  Set<String> inBin(SyncKind kind) => {
    for (final (id, _) in data.all(kind))
      if (isInBin(kind, id)) id,
  };

  List<OlderVersion> older(SyncKind kind, String id) {
    final thing = data.thing(kind, id);
    return [
      for (final it in thing?.older ?? const <Version>[])
        (
          id: it.id,
          content: _withFoods(it.content!),
          since: thing!.olderSince(it),
        ),
    ];
  }

  /// The folder of a recipe, or null if it is in none or that is not in use.
  String? folderOf(String recipeId) =>
      switch (data.thing(SyncKind.recipe, recipeId)?.folderId) {
        final id? when isInUse(SyncKind.folder, id) => id,
        _ => null,
      };

  /// What is left in a pot, as in [leftIn].
  Portions leftInPot(String potId) {
    final (:from, :taken) = countOfPot(potId);
    return leftWithoutCorrections(from, taken);
  }

  /// How many portions there were, as cooked or as last counted, and what was
  /// taken out of these.
  ({Portions from, List<PotChange> taken}) countOfPot(String potId) {
    final changes = _countedOf(potId);
    final cooked = Portions.of(
      content(SyncKind.pot, potId)!['portions']! as num,
    );
    final count = newestCorrection([for (final it in changes) it.first]);
    if (count == null) {
      return (from: cooked, taken: [for (final it in changes) it.first]);
    }
    final counts = changes.firstWhere((it) => it.first.id == count.id);
    final knew = data
        .thing(SyncKind.potChange, count.id)!
        .contents
        .values
        .map((it) => it.knew)
        .nonNulls;
    // The device that counted has written down which portions were gone. Of what
    // it did not know, only what was eaten before.
    bool isIn(List<PotChange> change) => knew.isEmpty
        // One that came through a file was written on each phone. The numbers of
        // any one of them say which was first.
        ? change.any((one) => counts.any((other) => isInCount(one, other)))
        : knew.any((it) => it.contains(change.first.id)) ||
              isEarlier(
                (change.first.day, change.first.time),
                (count.day, count.time),
              );
    return (
      from: count.counted!,
      taken: [
        for (final it in changes)
          if (!isIn(it)) it.first,
      ],
    );
  }

  /// The changes that count for a pot, each as every device has written it. A
  /// portion of one entry of a day counts once, also if two devices corrected
  /// the entry and each took the portions out anew: it is the change that the
  /// entry names, so day and pot agree. If the entry is not in use any more, it
  /// is the newest that nobody has put back.
  List<List<PotChange>> _countedOf(String potId) {
    final counted = <Object, (String, Thing)>{};
    final its = [
      for (final it in _changes[potId] ?? const <(String, Thing)>[])
        if (it.$2.content != null) it,
    ];
    final ids = {for (final (id, _) in its) id};
    for (final (id, thing) in its) {
      final entry = thing.content!['entry_id'];
      final named = entry is String && isInUse(SyncKind.dayEntry, entry)
          ? content(SyncKind.dayEntry, entry)!['pot_change_id']
          : null;
      if (ids.contains(named) ? id != named : !thing.isInUse) continue;
      final other = counted[entry ?? id];
      if (other == null || thing.used!.isNewerThan(other.$2.used!)) {
        counted[entry ?? id] = (id, thing);
      }
    }
    return [
      for (final (id, thing) in counted.values)
        [
          _potChange(id, thing.used!, thing.content!),
          for (final it in thing.contents.values)
            if (it.id != thing.used!.id) _potChange(id, it, thing.content!),
        ],
    ];
  }

  static PotChange _potChange(String id, Version it, Content content) => (
    id: id,
    by: it.id.by,
    no: it.id.no,
    kind: PotChangeKind.values.byName(content['kind']! as String),
    portions: Portions.of(content['portions']! as num),
    day: content['day']! as String,
    time: content['time']! as String,
    counted: switch (content['counted']) {
      final num counted => Portions.of(counted),
      _ => null,
    },
    countedAt: content['counted_at'] as int?,
  );

  late final Map<Object?, List<(String, Thing)>> _changes = () {
    final byPot = <Object?, List<(String, Thing)>>{};
    for (final (id, thing) in data.all(SyncKind.potChange)) {
      if (thing.content?['pot_id'] case final pot?) {
        (byPot[pot] ??= []).add((id, thing));
      }
    }
    return byPot;
  }();

  static bool _holdsPot((String, Thing) change) =>
      change.$2.isInUse &&
      change.$2.contents.values
          .followedBy(change.$2.returns.values)
          .any((it) => it.isLive && !it.isGoneWithPot && !it.isCopy);

  /// The ids of all changes of a pot.
  Iterable<String> changesOf(String potId) => [
    for (final (id, _) in _changes[potId] ?? const <(String, Thing)>[]) id,
  ];

  /// An own weight goes with its own food.
  bool isOfGoneFood(Thing weight) =>
      weight.content?['food_source'] == 'own' &&
      isGone(SyncKind.food, '${weight.content!['food_key']}');

  bool isOfGonePot(Thing change) =>
      isGone(SyncKind.pot, '${change.content?['pot_id']}');

  /// Whether what was eaten with this change of a pot still stands on a day, or
  /// can again with an older version of that entry.
  bool isOnDay(String id, Thing change) =>
      switch (change.content?['entry_id']) {
        final String entry =>
          isInUse(SyncKind.dayEntry, entry) &&
              data
                  .thing(SyncKind.dayEntry, entry)!
                  .all
                  .any((it) => it.content?['pot_change_id'] == id),
        _ => false,
      };

  /// The changes of a pot whose portions are out of it, for a count.
  Set<String> takenFrom(String potId) => {
    for (final (id, thing) in _changes[potId] ?? const <(String, Thing)>[])
      if (thing.isInUse) id,
    for (final it in _countedOf(potId)) it.first.id,
  };

  Content _withFoods(Content content) => content.parts.isEmpty
      ? content
      : Content(
          content.values,
          parts: [for (final it in content.parts) _withFood(it)],
        );

  /// [content] with the package in the place of each of its corrections that is
  /// erased, or the same if there is none.
  Content withPackages(Content content) =>
      _packages.isEmpty ||
          !content.parts.any(
            (it) =>
                it['food_source'] == 'own' &&
                _packages.contains(it['food_key']),
          )
      ? content
      : Content(
          content.values,
          parts: [
            for (final it in content.parts)
              _packages.contains(it['food_key']) ? _withFood(it) : it,
          ],
        );

  /// The own foods that are erased and were corrections of a package. Once that
  /// is so, only the package names the source.
  late final _packages = {
    for (final (id, food) in data.all(SyncKind.food))
      if (food.content case final its?
          when its['copied_from_source'] == 'product' &&
              isGone(SyncKind.food, id) &&
              isInUse(SyncKind.product, '${its['copied_from_key']}'))
        id,
  };

  Map<String, Object?> _withFood(Map<String, Object?> part) {
    final id = '${part['food_key']}';
    if (part['food_source'] != 'own') return part;
    final food = data.thing(SyncKind.food, id)?.content;
    if (food == null) return part;
    return {
      ...part,
      if (_packages.contains(id)) ...{
        'food_source': 'product',
        'food_key': food['copied_from_key'],
      },
      'food_name': food['name'],
      'nutrients': food['nutrients'],
    };
  }
}
