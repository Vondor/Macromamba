// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/pot.dart';

var _no = 0;

/// Each is written after the one before, by the same phone if none is given.
PotChange _change(
  PotChangeKind kind,
  num portions, {
  String id = 'a',
  num? counted,
  int? countedAt,
  String day = '2027-03-01',
  String time = '12:00',
  String by = 'phone',
}) => (
  id: id,
  by: by,
  no: _no++,
  kind: kind,
  portions: Portions.of(portions),
  day: day,
  time: time,
  counted: counted == null ? null : Portions.of(counted),
  countedAt: countedAt,
);

void main() {
  const eaten = PotChangeKind.eaten;
  const corrected = PotChangeKind.corrected;
  const fourteen = Portions.whole(14);

  test('14 portions, 5 taken: 9; half a portion more: 8.5; two more: 6.5', () {
    final changes = [
      for (var i = 0; i < 3; i++) _change(eaten, 1),
      _change(PotChangeKind.given, 1),
      _change(PotChangeKind.thrown, 1),
    ];
    expect(leftIn(fourteen, changes).number, 9);
    changes.add(_change(eaten, 0.5));
    expect(leftIn(fourteen, changes).number, 8.5);
    changes.add(_change(eaten, 2));
    expect(leftIn(fourteen, changes).number, 6.5);
  });

  test('a hundred times a tenth leaves no noise behind', () {
    final changes = [for (var i = 0; i < 100; i++) _change(eaten, 0.1)];
    expect(leftIn(const Portions.whole(10), changes), Portions.none);
  });

  // The example of docs/DATA_FORMAT.md.
  test('only the newest correction counts, in any order', () {
    final changes = [
      for (var i = 0; i < 5; i++) _change(eaten, 1),
      _change(corrected, 1, counted: 8, countedAt: 100, id: 'z'),
      _change(corrected, 2, counted: 7, countedAt: 200, id: 'b'),
    ];
    expect(leftIn(fourteen, changes).number, 7);
    expect(leftIn(fourteen, changes.reversed).number, 7);
    expect(leftIn(fourteen, [...changes, _change(eaten, 1)]).number, 6);
  });

  group('what was gone when somebody counted is not taken off again:', () {
    final count = _change(
      corrected,
      0,
      counted: 9,
      countedAt: 100,
      day: '2027-03-03',
      time: '18:00',
    );
    num left(PotChange change) => leftIn(fourteen, [count, change]).number;

    test('eaten before it, noted after it', () {
      for (final (day, time) in [
        ('2027-03-02', '19:00'),
        ('2027-03-03', '17:59'),
        ('2026-12-31', '23:59'),
      ]) {
        expect(left(_change(eaten, 1, day: day, time: time)), 9);
      }
    });

    test('eaten after it, or in the same minute', () {
      for (final (day, time) in [
        ('2027-03-03', '18:00'),
        ('2027-03-03', '18:01'),
        ('2027-03-04', '08:00'),
      ]) {
        expect(left(_change(eaten, 1, day: day, time: time)), 8);
      }
    });

    test('noted before it by the same phone, whatever its clock said', () {
      final before = _change(eaten, 1, day: '2027-03-09');
      final count = _change(corrected, 0, counted: 9, countedAt: 100);
      expect(leftIn(fourteen, [before, count]).number, 9);
    });

    test('of another phone only the time says it', () {
      expect(left(_change(eaten, 1, day: '2027-03-02', by: 'tablet')), 9);
      expect(left(_change(eaten, 1, day: '2027-03-04', by: 'tablet')), 8);
    });
  });

  test('of two corrections at the same moment the greater id counts', () {
    final changes = [
      _change(corrected, 1, counted: 1, countedAt: 100, id: 'b'),
      _change(corrected, 2, counted: 1, countedAt: 100, id: 'a'),
    ];
    expect(newestCorrection(changes)!.id, 'b');
    expect(newestCorrection(changes.reversed)!.id, 'b');
  });

  test('whole days only, and none below nothing', () {
    expect(daysOf(const Portions.whole(9), perDay: 3), 3);
    expect(daysOf(Portions.of(8.5), perDay: 3), 2);
    expect(daysOf(Portions.half, perDay: 1), 0);
    expect(daysOf(Portions.of(-2), perDay: 1), 0);
  });

  test('the buttons stop at the stored number on the way past it', () {
    final stored = Portions.of(13.5);
    expect(stored.lessBy(stored).number, 13);
    expect(const Portions.whole(13).moreBy(stored), stored);
    expect(stored.moreBy(stored).number, 14);
    expect(const Portions.whole(14).lessBy(stored), stored);
    expect(const Portions.whole(12).moreBy(stored).number, 13);
    expect(const Portions.whole(15).lessBy(stored).number, 14);
    expect(const Portions.whole(13).moreBy(Portions.two).number, 14);
  });

  test('the buttons go to the next whole number', () {
    expect(Portions.of(8.5).more.number, 9);
    expect(Portions.of(8.5).less.number, 8);
    expect(const Portions.whole(8).more.number, 9);
    expect(const Portions.whole(8).less.number, 7);
    expect(Portions.half.less, Portions.none);
  });
}
