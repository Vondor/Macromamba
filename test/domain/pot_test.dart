// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/pot.dart';

PotChange _change(
  PotChangeKind kind,
  num portions, {
  String id = 'a',
  int? countedAt,
}) => (
  id: id,
  kind: kind,
  portions: Portions.of(portions),
  day: '2027-03-01',
  time: '12:00',
  counted: null,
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
      _change(corrected, 1, countedAt: 100, id: 'z'),
      _change(corrected, 2, countedAt: 200, id: 'b'),
    ];
    expect(leftIn(fourteen, changes).number, 7);
    expect(leftIn(fourteen, changes.reversed).number, 7);
    expect(leftIn(fourteen, [...changes, _change(eaten, 1)]).number, 6);
  });

  test('of two corrections at the same moment the greater id counts', () {
    final changes = [
      _change(corrected, 1, countedAt: 100, id: 'b'),
      _change(corrected, 2, countedAt: 100, id: 'a'),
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
