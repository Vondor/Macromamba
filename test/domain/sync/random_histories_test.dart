// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/shared_device.dart';
import 'package:macromamba/domain/sync/shared_view.dart';
import 'package:macromamba/domain/sync/thing.dart';

import 'made_up.dart';

/// Another one can be tried with `--dart-define=SEED=...`; it is the seed of
/// the first history, and each following one adds 1.
const _seed = int.fromEnvironment('SEED', defaultValue: 20270301);
const _histories = int.fromEnvironment('HISTORIES', defaultValue: 3000);

void main() {
  test('three devices, random histories: all end with the same, in every order '
      'of reading, and nothing is lost', () {
    final seen = _Seen();
    for (var i = 0; i < _histories; i++) {
      final seed = _seed + i;
      try {
        _History(seed, seen)
          ..run()
          ..check();
      } catch (_) {
        // So that it can be tried alone.
        // ignore: avoid_print
        print('Failed: --dart-define=SEED=$seed --dart-define=HISTORIES=1');
        rethrow;
      }
    }
    // Otherwise the histories would prove little.
    if (_histories >= 1000) {
      for (final (what, count) in [
        ('unknown edits of the same thing', seen.conflicts),
        ('things kept by a change against a deletion', seen.kept),
        ('things that were gone', seen.gone),
        ('pots compared', seen.pots),
        ('stale files read', seen.stale),
        ('first joins', seen.firstJoins),
        ('things out of a file', seen.copies),
        ('counts compared', seen.counts),
      ]) {
        expect(count, greaterThan(100), reason: what);
      }
    }
  });
}

final class _Seen {
  int conflicts = 0, kept = 0, gone = 0, pots = 0, stale = 0, firstJoins = 0;
  int copies = 0, counts = 0;
}

enum _What { put, delete, bringBack, move }

/// What somebody did, written down beside the rules, to work out from it alone
/// what has to come out.
final class _Done {
  _Done(
    this.what,
    this.id,
    this.at,
    this.known, {
    this.content,
    this.folder,
    this.over,
    this.from,
    this.isCopy = false,
    this.gone = const {},
  });

  final _What what;
  final WriteId id;
  final int at;

  /// What the device knew before.
  final Knowledge known;
  final Content? content;
  final String? folder;

  /// The content that was replaced knowingly.
  final Content? over;

  /// Set if it was begun from an older version.
  final WriteId? from;

  /// Out of a file.
  final bool isCopy;

  /// Of a count: the changes that the days or the pot showed.
  final Set<String> gone;

  bool knew(_Done other) => isKnown(known, other.id);
}

final class _User {
  _User(this.device, this.clock);

  SharedDevice device;

  /// How far its clock is off.
  final int clock;

  /// What it has put into the cloud, the newest last.
  final files = <SharedData>[];
  ({String id, WriteId from})? begun;
}

final class _History {
  _History(int seed, this.seen) : random = Random(seed);

  final Random random;
  final _Seen seen;
  final done = <ThingKey, List<_Done>>{};
  late final List<_User> users;
  var now = start;
  var _next = 0;
  late final isLong = random.nextInt(3) == 0;
  late final isFirstJoin = random.nextInt(4) == 0;

  /// Half of the histories are about one kind only, so that devices often change
  /// the same things.
  late final only = _oneOf<SyncKind?>([
    null,
    null,
    SyncKind.pot,
    SyncKind.recipe,
  ]);
  late final hasCounts = random.nextInt(3) == 0;

  String _new(String kind) => '$kind${_next++}';

  T _oneOf<T>(Iterable<T> its) => its.elementAt(random.nextInt(its.length));

  void run() {
    users = [
      for (final name in ['a', 'b', 'c'])
        _User(SharedDevice(name), switch (random.nextInt(5)) {
          0 => year,
          1 => -year,
          2 => (random.nextInt(20) - 10) * day,
          _ => 0,
        }),
    ];
    if (isFirstJoin) seen.firstJoins++;
    final steps = 15 + random.nextInt(35);
    for (var step = 0; step < steps; step++) {
      now += isLong && random.nextInt(6) == 0
          ? random.nextInt(200) * day
          : random.nextInt(90) * minute;
      final user = _oneOf(users);
      switch (random.nextInt(10)) {
        case 0 || 1:
          user.files.add(user.device.data);
        case 2 || 3 when !isFirstJoin:
          _readSome(user);
        case 4 when random.nextInt(6) == 0 && !isFirstJoin:
          // Its data on another phone, which goes on in its place or beside it.
          // The third device has given its data to another one then.
          final other = _oneOf(users);
          other.device = SharedDevice(
            _new('copy'),
            data: user.device.data.joinedWith(other.device.data),
          );
        case 5 when random.nextInt(3) == 0:
          _takeFromFile(user, _oneOf(users));
        case 6 when random.nextInt(9) == 0 && !isFirstJoin:
          // A new phone, filled from an old file. The old phone has given all
          // it knew to another one before.
          final other = _oneOf(users);
          if (other == user) continue;
          other.device.readAt(now, [user.device.data]);
          user
            ..device = SharedDevice(_new('new'))
            ..begun = null;
          _takeFromFile(user, other);
        default:
          _change(user);
      }
    }
  }

  void _readSome(_User user) {
    final files = [
      for (final it in users)
        if (it != user && it.files.isNotEmpty)
          _oneOf(it.files.reversed.take(3)),
    ];
    if (files.isEmpty) return;
    seen.stale++;
    user.device.readAt(now, files);
  }

  /// The one way to write, which also writes it down.
  void _write(_User user, void Function(_Pen) action) {
    final before = user.device.data;
    // The bin goes by a clock that is believed (docs/DATA_FORMAT.md).
    user.device.write(
      now + user.clock,
      (change) => action(_Pen(this, user, change, before)),
      binDate: now,
    );
  }

  void _change(_User user) {
    final view = user.device.view;
    final SyncKind kind = only ?? _oneOf(_kinds);
    // What was eaten from a pot goes together with its portion (_usePot).
    bool isAlone(String id) => view.content(kind, id)!['source_key'] == null;
    final inUse = view.inUse(kind).where(isAlone);
    final inBin = view.inBin(kind).where(isAlone);
    if (kind == SyncKind.pot) return _usePot(user);
    _write(user, (pen) {
      switch (random.nextInt(12)) {
        case 0 || 1 || 2 when inUse.isNotEmpty:
          pen.put(kind, _oneOf(inUse), _contentOf(user, kind));
        case 3 || 4 when inUse.isNotEmpty:
          pen.delete(kind, _oneOf(inUse));
        case 5 || 6 when inBin.isNotEmpty:
          pen.bringBack(kind, _oneOf(inBin));
        case 7 || 8 when kind == SyncKind.recipe && inUse.isNotEmpty:
          pen.move(
            _oneOf(inUse),
            _oneOf([null, ...view.inUse(SyncKind.folder)]),
          );
        case 9 when kind == SyncKind.recipe && inUse.isNotEmpty:
          final id = _oneOf(inUse);
          final used = user.device.data.thing(kind, id)!.used!;
          user.begun = (id: id, from: used.id);
        case 10 when kind == SyncKind.recipe && user.begun != null:
          final (:id, :from) = user.begun!;
          user.begun = null;
          pen.put(kind, id, _contentOf(user, kind), from: from);
        default:
          final id = switch (kind) {
            SyncKind.bodyData => bodyId,
            SyncKind.target ||
            SyncKind.product ||
            SyncKind.unitWeight => '${kind.name}:${random.nextInt(3)}',
            _ => _new(kind.name),
          };
          pen.put(kind, id, _contentOf(user, kind));
      }
    });
  }

  static const _kinds = [
    SyncKind.recipe,
    SyncKind.recipe,
    SyncKind.recipe,
    SyncKind.pot,
    SyncKind.pot,
    SyncKind.pot,
    SyncKind.folder,
    SyncKind.food,
    SyncKind.product,
    SyncKind.unitWeight,
    SyncKind.dayEntry,
    SyncKind.target,
    SyncKind.bodyData,
    SyncKind.device,
  ];

  Content _contentOf(_User user, SyncKind kind) {
    final name = _new('content');
    if (kind != SyncKind.recipe) return named(name);
    return recipe(name, [
      for (final food in user.device.view.inUse(SyncKind.food))
        if (random.nextBool()) ofFood(food),
    ]);
  }

  void _usePot(_User user) {
    final view = user.device.view;
    final pots = view.inUse(SyncKind.pot);
    if (pots.isEmpty || random.nextInt(only == null ? 8 : 20) == 0) {
      return _write(user, (pen) {
        final bin = view.inBin(SyncKind.pot);
        if (bin.isNotEmpty && random.nextBool()) {
          pen.bringBack(SyncKind.pot, _oneOf(bin));
        } else {
          pen.put(SyncKind.pot, _new('pot'), pot(4 + random.nextInt(20)));
        }
      });
    }
    final id = _oneOf(pots);
    bool isFromPot(String entry) =>
        view.content(SyncKind.dayEntry, entry)!['source_key'] == id;
    final entries = view.inUse(SyncKind.dayEntry).where(isFromPot);
    final removed = view.inBin(SyncKind.dayEntry).where(isFromPot);
    final at = dayTimeOf(now + user.clock);
    final portions = 1 + random.nextInt(3);
    _write(user, (pen) {
      switch (random.nextInt(10)) {
        case 0 || 1 when entries.isNotEmpty:
          final entry = _oneOf(entries);
          final old = view.content(SyncKind.dayEntry, entry)!['pot_change_id'];
          if (view.isInUse(SyncKind.potChange, '$old')) {
            pen.delete(SyncKind.potChange, '$old');
          }
          pen.eat(id, portions, entry: entry, change: _new('change'), at: at);
        case 2 when entries.isNotEmpty:
          final entry = _oneOf(entries);
          final old = view.content(SyncKind.dayEntry, entry)!['pot_change_id'];
          pen.delete(SyncKind.dayEntry, entry);
          for (final change in view.changesOf(id)) {
            if (view.isInUse(SyncKind.potChange, change) &&
                (change == old ||
                    view.content(SyncKind.potChange, change)!['entry_id'] ==
                        entry)) {
              pen.delete(SyncKind.potChange, change);
            }
          }
        case 6 when removed.isNotEmpty:
          final entry = _oneOf(removed);
          final old = view.content(SyncKind.dayEntry, entry)!['pot_change_id'];
          pen.bringBack(SyncKind.dayEntry, entry);
          if (view.isInBin(SyncKind.potChange, '$old')) {
            pen.bringBack(SyncKind.potChange, '$old');
          }
        case 3:
          pen.give(id, portions, change: _new('change'), at: at);
        case 4 when hasCounts:
          pen.count(
            id,
            random.nextInt(9),
            change: _new('change'),
            at: now + user.clock,
          );
        case 5:
          pen.delete(SyncKind.pot, id);
        default:
          pen.eat(
            id,
            portions,
            entry: _new('entry'),
            change: _new('change'),
            at: at,
          );
      }
    });
  }

  /// As the file to take along: the same ids, written anew by this device.
  void _takeFromFile(_User user, _User from) {
    if (user == from) return;
    final view = SharedView(_oneOf([from.device.data, ...from.files]));
    final savedAt = now - random.nextInt(40) * day;
    _write(user, (pen) {
      for (final kind in _kinds.toSet().followedBy([SyncKind.potChange])) {
        for (final id in view.inUse(kind)) {
          final content = view.content(kind, id)!;
          // Nor does a file bring another portion for an entry that is here.
          final entry = '${content['entry_id']}';
          if (pen.before.thing(kind, id) == null &&
              pen.before.thing(SyncKind.dayEntry, entry) == null) {
            seen.copies++;
            pen.takeFromFile(
              kind,
              id,
              content,
              savedAt: savedAt,
              folder: view.data.thing(kind, id)!.folderId,
              knew: view.data
                  .thing(kind, id)!
                  .contents
                  .values
                  .map((it) => it.knew)
                  .nonNulls
                  .firstOrNull,
            );
          }
        }
      }
    });
  }

  void check() {
    final [a, b, c] = [for (final it in users) it.device.data];
    final together = a.joinedWith(b).joinedWith(c);
    for (final (one, two, three) in [
      (a, c, b),
      (b, a, c),
      (b, c, a),
      (c, a, b),
      (c, b, a),
    ]) {
      _expectSame(one.joinedWith(two).joinedWith(three), together);
      _expectSame(one.joinedWith(two.joinedWith(three)), together);
    }
    for (final it in [a, b, c, together]) {
      _expectSame(together.joinedWith(it), together);
      _expectSame(it.joinedWith(together), together);
    }
    // An old file still has the words of what was erased since.
    SharedData tidied(SharedData it) =>
        it.tidied(now: now, isOver: overAt(now));
    final tidy = tidied(together);
    _expectSame(tidied(tidy), tidy);
    final view = SharedView(tidy);
    for (final it in users.expand((it) => it.files)) {
      final again = tidied(tidy.joinedWith(it));
      if (!isLong) _expectSame(again, tidy);
      final viewAgain = SharedView(again);
      // An old file still has words that were erased here without being deleted:
      // of a portion whose pot is gone, or an older version after its four
      // weeks. They come back only if the pot or the recipe does. What was
      // deleted never does.
      for (final area in tidy.areas.values) {
        for (final (kind, id) in area.things.keys) {
          final isDeleted = area.things[(kind, id)]!.all.every(
            (it) => !it.isLive,
          );
          if (!isDeleted || view.isInUse(kind, id)) continue;
          expect(viewAgain.isInUse(kind, id), isFalse, reason: '$kind $id');
        }
      }
    }

    // As in the app: each reads the others' files, in its own order.
    for (var round = 0; round < 2; round++) {
      final files = [for (final it in users) it.device.data];
      for (final it in users) {
        it.device.readAt(now, files.toList()..shuffle(random));
      }
    }
    final result = users.first.device;
    for (final it in users) {
      _expectSame(it.device.data, result.data);
      it.device.readAt(now, [for (final it in users) it.device.data]);
      _expectSame(it.device.data, result.data);
    }
    for (final MapEntry(:key, value: its) in done.entries) {
      _checkThing(result, key, its);
    }
    if (!isLong) _checkPots(result);
    if (!isLong) _checkFoods(result);
  }

  static void _expectSame(SharedData one, SharedData other) {
    if (one != other) fail(difference(one, other));
  }

  void _checkThing(SharedDevice device, ThingKey key, List<_Done> its) {
    final (kind, id) = key;
    final reason = '$key';
    final view = device.view;
    final deletions = its.where((it) => it.what == _What.delete);
    bool isDeleted(_Done it) => deletions.any((by) => by.knew(it));
    final puts = its.where((it) => it.what == _What.put);

    // In use, if something was written that nobody deleted who knew it.
    // Out of a file only if it was never deleted.
    final stays = its.any(
      (it) =>
          it.what != _What.delete &&
          !isDeleted(it) &&
          (!it.isCopy || deletions.isEmpty),
    );
    final latest = [
      for (final it in puts)
        if (!puts.any((by) => by.from == null ? by.knew(it) : by.from == it.id))
          it,
    ];
    if (latest.length > 1) seen.conflicts++;
    if (stays && deletions.isNotEmpty) seen.kept++;
    // Pots have rules of their own, and their changes go with them. An older
    // version that was erased here can no longer take the place of one that was
    // deleted there.
    if (kind != SyncKind.pot &&
        (!isLong || latest.length == 1 && kind != SyncKind.potChange)) {
      expect(view.isInUse(kind, id), stays, reason: reason);
    }
    if (kind == SyncKind.pot && stays) {
      expect(view.isInUse(kind, id), isTrue, reason: reason);
    }
    if (view.isGone(kind, id)) {
      seen.gone++;
    } else if (kind != SyncKind.potChange) {
      expect(view.content(kind, id), isNotNull, reason: '$reason is empty');
    }

    if (view.isInUse(kind, id)) {
      final written = latest.where((it) => !it.isCopy);
      final undeleted = (written.isEmpty ? latest : written).where(
        (it) => !isDeleted(it),
      );
      if (undeleted.isNotEmpty && !isLong) {
        final newest = undeleted.reduce(_newer);
        expect(
          device.data.thing(kind, id)!.content!.isSameAs(newest.content!),
          isTrue,
          reason: '$reason is not the newest',
        );
      }
    }

    // The last move, whatever happened to the content.
    final allMoves = its.where((it) => it.what == _What.move);
    final ownMoves = allMoves.where((it) => !it.isCopy);
    final moves = ownMoves.isEmpty ? allMoves : ownMoves;
    final lastMoves = moves.where((it) => !moves.any((by) => by.knew(it)));
    if (kind == SyncKind.recipe && lastMoves.length == 1) {
      expect(
        device.data.thing(kind, id)!.folderId,
        lastMoves.single.folder,
        reason: reason,
      );
    }

    // Nothing is lost: whatever nobody has knowingly replaced is there.
    if (isLong) return;
    final there = [
      device.data.thing(kind, id)!.content!,
      for (final it in device.data.thing(kind, id)!.older) it.content!,
    ];
    for (final it in puts) {
      final isReplaced = puts.any(
        (by) =>
            by.from == it.id ||
            by.knew(it) && (by.over?.isSameAs(it.content!) ?? false),
      );
      if (isReplaced) continue;
      expect(
        there.any((its) => its.isSameAs(it.content!)),
        isTrue,
        reason: '$reason has lost ${it.content!.values}',
      );
    }
  }

  static _Done _newer(_Done one, _Done other) {
    final order = one.at != other.at
        ? one.at.compareTo(other.at)
        : one.id.by != other.id.by
        ? one.id.by.compareTo(other.id.by)
        : one.id.no.compareTo(other.id.no);
    return order > 0 ? one : other;
  }

  /// Day and pot say the same, whatever was corrected or removed where.
  void _checkPots(SharedDevice device) {
    final view = device.view;
    for (final id in view.inUse(SyncKind.pot)) {
      seen.pots++;
      var left = view.content(SyncKind.pot, id)!['portions']! as num;
      final taken = <(String, Content)>[
        for (final entry in view.inUse(SyncKind.dayEntry))
          if (view.content(SyncKind.dayEntry, entry)! case final its
              when its['source_key'] == id)
            ('${its['pot_change_id']}', its),
        for (final change in view.inUse(SyncKind.potChange))
          if (view.content(SyncKind.potChange, change)! case final its
              when its['pot_id'] == id && its['kind'] == 'given')
            (change, its),
      ];
      final counts = [
        for (final change in view.inUse(SyncKind.potChange))
          if (view.content(SyncKind.potChange, change)! case final its
              when its['pot_id'] == id && its['kind'] == 'corrected')
            (change, its),
      ];
      int at((String, Content) it) => it.$2['counted_at']! as int;
      var gone = <String>{};
      var before = '';
      if (counts.isNotEmpty) {
        seen.counts++;
        final last = counts.map(at).reduce(max);
        final newest = counts.where((it) => at(it) == last);
        if (newest.length > 1) continue;
        final (change, its) = newest.single;
        left = its['counted']! as num;
        before = '${its['day']} ${its['time']}';
        // One out of a file has it from the one that counted.
        gone = {
          for (final it in done[(SyncKind.potChange, change)]!) ...it.gone,
        };
      }
      for (final (change, its) in taken) {
        final when = '${its['day']} ${its['time']}';
        if (gone.contains(change) || when.compareTo(before) < 0) continue;
        left -= (its['amount'] ?? its['portions'])! as num;
      }
      expect(leftIn(device, id), left, reason: id);
    }
  }

  /// A recipe says what its own foods say now.
  void _checkFoods(SharedDevice device) {
    final view = device.view;
    for (final id in view.inUse(SyncKind.recipe)) {
      for (final part in view.content(SyncKind.recipe, id)!.parts) {
        expect(part['food_name'], startsWith('content'), reason: id);
      }
    }
  }
}

/// Writes with the rules and writes down what was done.
final class _Pen {
  _Pen(this.history, this.user, this.change, this.before);

  final _History history;
  final _User user;
  final SharedChange change;
  final SharedData before;

  void _note(
    _What what,
    SyncKind kind,
    String id, {
    Content? content,
    String? folder,
    WriteId? from,
    int? savedAt,
    Set<String> gone = const {},
  }) {
    final thing = before.thing(kind, id);
    // Begun from what is still used: an edit like any other.
    final began = thing?.contents[from]?.content;
    final isOld =
        from != null &&
        thing?.used?.id != from &&
        (began == null || !began.isSameAs(thing!.content!));
    (history.done[(kind, id)] ??= []).add(
      _Done(
        what,
        change.writeId,
        savedAt ?? history.now + user.clock,
        before[kind.area].knowledge,
        content: content,
        folder: folder,
        over: isOld ? null : thing?.content,
        from: isOld ? from : null,
        isCopy: savedAt != null,
        gone: gone,
      ),
    );
  }

  void takeFromFile(
    SyncKind kind,
    String id,
    Content content, {
    required int savedAt,
    String? folder,
    Set<String>? knew,
  }) {
    _note(_What.put, kind, id, content: content, savedAt: savedAt);
    if (folder != null) {
      _note(_What.move, kind, id, folder: folder, savedAt: savedAt);
    }
    change.takeFromFile(
      kind,
      id,
      content,
      savedAt: savedAt,
      folderId: folder,
      knew: knew,
    );
  }

  void put(
    SyncKind kind,
    String id,
    Content content, {
    WriteId? from,
    Set<String> gone = const {},
  }) {
    _note(_What.put, kind, id, content: content, from: from, gone: gone);
    change.put(kind, id, content, from: from);
  }

  void delete(SyncKind kind, String id) {
    _note(_What.delete, kind, id);
    if (kind == SyncKind.potChange) {
      // All that were taken out for the same entry.
      final view = SharedView(before);
      final its = view.content(kind, id)!;
      for (final other in view.changesOf('${its['pot_id']}')) {
        if (other != id &&
            its['entry_id'] != null &&
            view.isInUse(kind, other) &&
            view.content(kind, other)!['entry_id'] == its['entry_id']) {
          _note(_What.delete, kind, other);
        }
      }
    }
    change.delete(kind, id);
  }

  void bringBack(SyncKind kind, String id) {
    _note(_What.bringBack, kind, id);
    change.bringBack(kind, id);
  }

  void move(String id, String? folder) {
    _note(_What.move, SyncKind.recipe, id, folder: folder);
    change.move(id, folder);
  }

  void eat(
    String potId,
    num portions, {
    required String entry,
    required String change,
    required (String, String) at,
  }) {
    final (potChange, dayEntry) = eaten(
      potId,
      portions,
      entry: entry,
      change: change,
      at: at,
    );
    put(SyncKind.potChange, change, potChange);
    put(SyncKind.dayEntry, entry, dayEntry);
  }

  void give(
    String potId,
    num portions, {
    required String change,
    required (String, String) at,
  }) => put(SyncKind.potChange, change, given(potId, portions, at: at));

  void count(
    String potId,
    num number, {
    required String change,
    required int at,
  }) {
    final view = SharedView(before);
    put(
      SyncKind.potChange,
      change,
      counted(potId, number, at: at),
      gone: {
        for (final entry in view.inUse(SyncKind.dayEntry))
          if (view.content(SyncKind.dayEntry, entry)! case final its
              when its['source_key'] == potId)
            '${its['pot_change_id']}',
        for (final id in view.inUse(SyncKind.potChange))
          if (view.content(SyncKind.potChange, id)! case final its
              when its['pot_id'] == potId)
            id,
      },
    );
  }
}
