// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// A number of portions, also a part of one, to a thousandth. Counted in whole
/// thousandths, so that adding and taking away never leaves the noise of binary
/// numbers behind.
extension type const Portions._(int thousandths) {
  const Portions.whole(int count) : thousandths = count * 1000;

  /// A stored or typed number.
  Portions.of(num count) : thousandths = (count * 1000).round();

  static const none = Portions.whole(0);
  static const half = Portions._(500);
  static const one = Portions.whole(1);
  static const two = Portions.whole(2);

  Portions operator +(Portions other) =>
      Portions._(thousandths + other.thousandths);
  Portions operator -(Portions other) =>
      Portions._(thousandths - other.thousandths);
  bool operator <(Portions other) => thousandths < other.thousandths;
  bool operator >(Portions other) => thousandths > other.thousandths;

  bool get isWhole => thousandths % 1000 == 0;

  /// For the store and for showing it, never to count with.
  num get number => isWhole ? thousandths ~/ 1000 : thousandths / 1000;

  /// The next whole number, for a button.
  Portions get more => Portions.whole((thousandths / 1000).floor() + 1);
  Portions get less => Portions.whole((thousandths / 1000).ceil() - 1);

  /// The same, but never past [stop], so that both buttons together lead back
  /// to a number such as 13.5.
  Portions moreBy(Portions stop) => this < stop && stop < more ? stop : more;
  Portions lessBy(Portions stop) => this > stop && stop > less ? stop : less;
}

enum PotChangeKind {
  eaten,

  /// Somebody else had it.
  given,
  thrown,

  /// Somebody counted what is there.
  corrected,
}

/// What changed the number of portions in a pot (docs/DATA_FORMAT.md, "What is
/// left in a pot"). [portions] were taken out; in a correction they are what
/// the pot would have left without any correction, minus what was counted.
/// [day] and [time] are the user's own. [counted], what the user said is there,
/// and [countedAt] are there only in a correction, and always. The device [by]
/// has written it as its change [no].
typedef PotChange = ({
  String id,
  String by,
  int no,
  PotChangeKind kind,
  Portions portions,
  String day,
  String time,
  Portions? counted,
  int? countedAt,
});

/// What is left of [cooked] portions after the [changes] in use, in any order.
/// Below nothing if more was taken than there was; pages show nothing then.
///
/// Who counts sees what is there. So from the newest count on only that number
/// matters and what was taken after it, never what was gone by then, even if
/// somebody logs, corrects or removes that later.
Portions leftIn(Portions cooked, Iterable<PotChange> changes) =>
    switch (newestCorrection(changes)) {
      final count? => leftWithoutCorrections(
        count.counted!,
        changes.where((it) => !isInCount(it, count)),
      ),
      null => leftWithoutCorrections(cooked, changes),
    };

/// Whether the portions of [change] were gone already when somebody counted, so
/// that the number of [count] is without them. It is so if the same device had
/// written them before, or if they were eaten at an earlier time than that of
/// the count. In the same minute they were eaten after it: rather one portion
/// too few than one that nobody finds.
bool isInCount(PotChange change, PotChange count) =>
    change.by == count.by && change.no < count.no ||
    isEarlier((change.day, change.time), (count.day, count.time));

/// Whether [one], a day and a time as they are stored, is before [other].
bool isEarlier((String, String) one, (String, String) other) =>
    '${one.$1} ${one.$2}'.compareTo('${other.$1} ${other.$2}') < 0;

/// The same as if nobody had ever counted.
Portions leftWithoutCorrections(Portions cooked, Iterable<PotChange> changes) =>
    changes
        .where((it) => it.kind != PotChangeKind.corrected)
        .fold(cooked, (left, it) => left - it.portions);

/// The only correction that counts, or null.
PotChange? newestCorrection(Iterable<PotChange> changes) {
  PotChange? newest;
  for (final it in changes) {
    if (it.kind != PotChangeKind.corrected) continue;
    final isNewer = switch (newest) {
      null => true,
      final other when it.countedAt == other.countedAt =>
        it.id.compareTo(other.id) > 0,
      final other => it.countedAt! > other.countedAt!,
    };
    if (isNewer) newest = it;
  }
  return newest;
}

/// For how many whole days [left] portions last, if somebody eats [perDay] a
/// day. 0 if not even for one.
int daysOf(Portions left, {required int perDay}) =>
    left < Portions.none ? 0 : left.thousandths ~/ (perDay * 1000);
