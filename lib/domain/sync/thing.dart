// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'content.dart';

/// One write of one device: the device and its change number.
typedef WriteId = ({String by, int no});

/// Up to which change number everything of each device is known.
typedef Knowledge = Map<String, int>;

bool isKnown(Knowledge knowledge, WriteId id) =>
    id.no <= (knowledge[id.by] ?? 0);

/// Something written about a thing: its content, that it was brought back, or
/// that it was moved. It never gets another [id] or [at]. What is said about it
/// later can only be added, so two devices always agree by putting together
/// what each of them has.
final class Version {
  const Version(
    this.id, {
    required this.at,
    this.content,
    this.folderId,
    this.deletedAt,
    this.beatenBy = const {},
    this.passedAt,
    this.isErased = false,
    this.isGoneWithPot = false,
    this.isReplaced = false,
    this.isCopy = false,
    this.knew,
  });

  final WriteId id;

  /// The writer's clock. It decides only between writes of devices that did not
  /// know of each other.
  final int at;

  /// Null once it is erased or not needed. In what was brought back or moved: the
  /// content the user had in front of them, for the case that the others have
  /// erased it since.
  final Content? content;

  /// Only of a move; null for no folder.
  final String? folderId;

  /// When somebody who knew this version deleted it.
  final int? deletedAt;

  /// Since when it lies in the bin as an older version, by the version that is
  /// used in its place.
  final Map<WriteId, int> beatenBy;

  /// The same date once somebody went on with the other version. From then on
  /// this one is never used again by itself.
  final int? passedAt;

  /// Its time in the bin is over.
  final bool isErased;

  /// Only of a change of a pot: the pot was deleted by somebody who knew it.
  final bool isGoneWithPot;

  /// Only of a move: somebody who knew it has changed the recipe since, so its
  /// [content] is not needed any more.
  final bool isReplaced;

  /// It came out of a file. Nobody knows what happened since that was saved, so
  /// it takes the place of nothing that a user has written, and holds nothing
  /// against a deletion.
  final bool isCopy;

  /// Only of a count of a pot: the ids of the changes whose portions were gone
  /// already, as far as the counting device knew. Null if nobody has written that
  /// down.
  final Set<String>? knew;

  bool get isLive => deletedAt == null && passedAt == null;

  bool isNewerThan(Version other) {
    final byTime = at.compareTo(other.at);
    if (byTime != 0) return byTime > 0;
    final byDevice = id.by.compareTo(other.id.by);
    return byDevice != 0 ? byDevice > 0 : id.no > other.id.no;
  }

  Version withContent(Content? content) => _with(content: (content,));
  Version deleted(int at) => deletedAt == null ? _with(deletedAt: at) : this;
  Version beaten(WriteId by, int at) =>
      beatenBy.containsKey(by) ? this : _with(beatenBy: {...beatenBy, by: at});
  Version passed(int at) => passedAt == null ? _with(passedAt: at) : this;
  Version erased() => isErased ? this : _with(isErased: true);
  Version replaced() => isReplaced && content == null
      ? this
      : _with(content: (null,), isReplaced: true);
  Version goneWithPot() => isGoneWithPot ? this : _with(isGoneWithPot: true);

  /// The same with every date of the bin after [limit] set to [to].
  Version redated({required int limit, required int to}) {
    int? dated(int? date) => date != null && date > limit ? to : date;
    return _with(
      deletedAt: dated(deletedAt),
      passedAt: dated(passedAt),
      beatenBy: beatenBy.map((by, date) => MapEntry(by, dated(date)!)),
    );
  }

  Version _with({
    (Content?,)? content,
    int? deletedAt,
    Map<WriteId, int>? beatenBy,
    int? passedAt,
    bool? isErased,
    bool? isGoneWithPot,
    bool? isReplaced,
  }) => Version(
    id,
    at: at,
    content: content == null ? this.content : content.$1,
    folderId: folderId,
    deletedAt: deletedAt ?? this.deletedAt,
    beatenBy: beatenBy ?? this.beatenBy,
    passedAt: passedAt ?? this.passedAt,
    isErased: isErased ?? this.isErased,
    isGoneWithPot: isGoneWithPot ?? this.isGoneWithPot,
    isReplaced: isReplaced ?? this.isReplaced,
    isCopy: isCopy,
    knew: knew,
  );

  /// The same version on another device. Of two dates the earlier one counts: a
  /// device that corrects a date a wrong clock has set ahead makes it earlier,
  /// and the wrong one must not come back.
  ///
  /// A content that one of them has comes back, although the other has erased
  /// it: somebody may have changed the thing meanwhile. If nobody has, it is not
  /// shown, and erased again. But a content that a move no longer needs stays
  /// away.
  Version joinedWith(Version other) {
    if (identical(this, other)) return this;
    final mine = content, theirs = other.content;
    return Version(
      id,
      at: at,
      content: isReplaced || other.isReplaced
          ? null
          : mine != null && theirs != null
          ? mine.joinedWith(theirs)
          : mine ?? theirs,
      folderId: folderId,
      deletedAt: _earlier(deletedAt, other.deletedAt),
      beatenBy: {
        ...beatenBy,
        for (final MapEntry(key: by, value: at) in other.beatenBy.entries)
          by: _earlier(at, beatenBy[by])!,
      },
      passedAt: _earlier(passedAt, other.passedAt),
      isErased: isErased || other.isErased,
      isGoneWithPot: isGoneWithPot || other.isGoneWithPot,
      isReplaced: isReplaced || other.isReplaced,
      isCopy: isCopy,
      knew: knew ?? other.knew,
    );
  }

  static int? _earlier(int? one, int? other) =>
      one == null || other != null && other < one ? other : one;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Version &&
          id == other.id &&
          at == other.at &&
          content == other.content &&
          folderId == other.folderId &&
          deletedAt == other.deletedAt &&
          sameMap(beatenBy, other.beatenBy) &&
          passedAt == other.passedAt &&
          isErased == other.isErased &&
          isGoneWithPot == other.isGoneWithPot &&
          isReplaced == other.isReplaced &&
          isCopy == other.isCopy &&
          _isSameSet(knew, other.knew);

  static bool _isSameSet(Set<String>? one, Set<String>? other) =>
      identical(one, other) ||
      one != null &&
          other != null &&
          one.length == other.length &&
          one.containsAll(other);

  @override
  int get hashCode => Object.hash(id, at, deletedAt, passedAt, isErased);
}

typedef Versions = Map<WriteId, Version>;

/// All that counts of one thing: usually one version of its content, more only
/// if devices wrote without knowing of each other. A thing is never dropped, so
/// one that is missing somewhere is missing by mistake and not deleted.
final class Thing {
  Thing({
    this.contents = const {},
    this.returns = const {},
    this.moves = const {},
  });

  final Versions contents;

  /// That somebody brought it back from the bin. No content of its own, so it
  /// never competes with an edit.
  final Versions returns;
  final Versions moves;

  Iterable<Version> get all =>
      contents.values.followedBy(returns.values).followedBy(moves.values);

  /// Whether it is in use: something was written about it that nobody has
  /// deleted who knew of it. What came out of a file only counts if nobody has
  /// ever deleted the thing.
  late final bool isInUse =
      contents.values.any(
        (it) => it.isLive && it.content != null && !it.isCopy,
      ) ||
      returns.values.any((it) => it.isLive) ||
      moves.values.any((it) => it.isLive && !it.isCopy) ||
      contents.values.any((it) => it.isLive && it.content != null) &&
          !isEverDeleted;

  /// Whether somebody has deleted anything of it that still counts.
  late final bool isEverDeleted = all.any((it) => it.deletedAt != null);

  /// The version whose content is used, also in the bin: the newest that nobody
  /// has deleted, otherwise the newest. One out of a file is only taken if no
  /// user has written another one, or that is erased. One that somebody has passed over is only
  /// taken if there is no other: two devices can have deleted the thing, each
  /// with another version in front.
  late final Version? used = contents.values.fold<Version?>(
    null,
    (best, it) => best == null || _goesBefore(it, best) ? it : best,
  );

  static bool _goesBefore(Version one, Version other) {
    if ((one.passedAt == null) != (other.passedAt == null)) {
      return one.passedAt == null;
    }
    if ((one.content == null) != (other.content == null)) {
      return one.content != null;
    }
    if (one.isCopy != other.isCopy) return other.isCopy;
    if ((one.deletedAt == null) != (other.deletedAt == null)) {
      return one.deletedAt == null;
    }
    if (one.isErased != other.isErased) return other.isErased;
    return one.isNewerThan(other);
  }

  /// What the user had in front of them when they last brought it back or moved
  /// it, if that still counts.
  late final Content? seen = _newestSeen((it) => it.isLive);

  Content? _newestSeen(bool Function(Version) counts) => newestOf(
    returns.values
        .followedBy(moves.values)
        .where((it) => it.content != null && counts(it)),
  )?.content;

  /// The content that is used. If it was erased while another device brought the
  /// thing back or moved it, it is what the user had seen there, also after it
  /// was deleted again. That goes before what comes out of a file, too.
  late final Content? content = switch (used) {
    Version(isErased: false, isCopy: false, :final content?) => content,
    final used => seen ?? used?.content ?? _newestSeen((_) => true),
  };

  /// The last move, whatever else happened. The folder that a file names counts
  /// only if nobody has moved it.
  late final String? folderId =
      (newestOf(moves.values.where((it) => !it.isCopy)) ??
              newestOf(moves.values))
          ?.folderId;

  /// What another version was used in place of. In the bin for four weeks.
  late final List<Version> older = [
    for (final it in contents.values)
      if (!it.isErased &&
          it.content != null &&
          (content == null || !it.content!.isSameAs(content!)))
        it,
  ];

  /// Since when an [older] version lies in the bin, or null if this device has
  /// only just heard of it.
  int? olderSince(Version it) => it.passedAt ?? it.beatenBy[used?.id];

  /// When it went to the bin, if it is not in use.
  late final int? deletedAt = all.fold(null, (last, it) {
    final date = it.deletedAt;
    return last == null || date != null && date > last ? date : last;
  });

  /// Whether nothing holds it that is not deleted or erased. The weight of an
  /// erased food, for example, is not in use, but was never deleted itself.
  late final bool isDeleted = all.every((it) => !it.isLive || it.isErased);

  /// Whether nothing of it is left but this entry.
  late final bool isGone = !isInUse && all.every((it) => it.isErased);

  Thing changed({Versions? contents, Versions? returns, Versions? moves}) =>
      Thing(
        contents: contents ?? this.contents,
        returns: returns ?? this.returns,
        moves: moves ?? this.moves,
      );

  Thing mapped(Version Function(Version) change) {
    var isSame = true;
    Versions each(Versions its) => {
      for (final MapEntry(:key, :value) in its.entries)
        key: () {
          final now = change(value);
          isSame = isSame && identical(now, value);
          return now;
        }(),
    };
    final now = Thing(
      contents: each(contents),
      returns: each(returns),
      moves: each(moves),
    );
    return isSame ? this : now;
  }

  Thing joinedWith(Thing other, Knowledge mine, Knowledge theirs) {
    if (identical(this, other)) return this;
    final its = _join(contents, other.contents, mine, theirs);
    return Thing(
      // If each claims to know what the other has, one of them is wrong: somebody
      // has made up a number, as the devices never do that. Then nothing goes.
      contents: its.isEmpty
          ? _join(contents, other.contents, const {}, const {})
          : its,
      returns: _join(returns, other.returns, mine, theirs),
      moves: _join(moves, other.moves, mine, theirs),
    );
  }

  /// What only one of them has stays, unless the other knew it: then that one
  /// has written something in its place.
  static Versions _join(
    Versions one,
    Versions other,
    Knowledge mine,
    Knowledge theirs,
  ) => {
    for (final MapEntry(key: id, value: it) in one.entries)
      if (other[id] case final same?)
        id: it.joinedWith(same)
      else if (!isKnown(theirs, id))
        id: it,
    for (final MapEntry(key: id, value: it) in other.entries)
      if (!one.containsKey(id) && !isKnown(mine, id)) id: it,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Thing &&
          sameMap(contents, other.contents) &&
          sameMap(returns, other.returns) &&
          sameMap(moves, other.moves);

  @override
  int get hashCode => Object.hashAllUnordered(contents.keys);
}

Version? newestOf(Iterable<Version> versions) => versions.fold(
  null,
  (newest, it) => newest == null || it.isNewerThan(newest) ? it : newest,
);
