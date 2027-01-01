// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/shared_device.dart';

import 'made_up.dart';

const _recipe = SyncKind.recipe;

void main() {
  late SharedDevice phone, tablet, third;

  setUp(() {
    phone = SharedDevice('phone');
    tablet = SharedDevice('tablet');
    third = SharedDevice('third');
  });

  /// Everybody reads everybody, until nobody learns anything new.
  void meet(int now, [Iterable<SharedDevice>? devices]) {
    final all = [
      ...?devices,
      if (devices == null) ...[phone, tablet, third],
    ];
    for (var round = 0; round < 2; round++) {
      final files = [for (final it in all) it.data];
      for (final it in all) {
        it.readAt(now, files);
      }
    }
    for (final it in all) {
      expect(it.data, all.first.data);
    }
  }

  void onPhone(void Function(SharedChange) action, {int at = 0}) =>
      phone.write(start + at, action);
  void onTablet(void Function(SharedChange) action, {int at = 0}) =>
      tablet.write(start + at, action);

  test('a made-up number costs no thing, and all end up with the same', () {
    onTablet((it) => it.put(_recipe, 'r', recipe('Chili')));
    meet(start);
    // Somebody tells the phone that it knows all that the tablet ever writes.
    phone.readAt(start, const [
      SharedData({
        SyncArea.kitchen: AreaData(knowledge: {'tablet': 1 << 40}),
      }),
    ]);
    onTablet((it) => it.put(_recipe, 'r', recipe('Hot chili')), at: minute);
    // Each claims to know what the other has.
    phone.readAt(start + day, [tablet.data]);
    expect(phone.view.inUse(_recipe), {'r'});
    meet(start + 2 * day);
    for (final it in [phone, tablet, third]) {
      expect(it.view.inUse(_recipe), {'r'});
    }
  });

  group('pots', () {
    setUp(() {
      onPhone((it) => it.put(SyncKind.pot, 'pot', pot(9)));
      meet(start);
    });

    test('9 portions left and one logged on each of two devices: 7', () {
      final at = dayTimeOf(start + minute);
      onPhone((it) => it.eat('pot', 1, entry: 'e1', change: 'c1', at: at));
      onTablet((it) => it.eat('pot', 1, entry: 'e2', change: 'c2', at: at));
      expect(leftIn(phone, 'pot'), 8);
      expect(leftIn(tablet, 'pot'), 8);

      meet(start + day);

      expect(leftIn(phone, 'pot'), 7);
      expect(leftIn(tablet, 'pot'), 7);
      expect(phone.view.inUse(SyncKind.dayEntry), {'e1', 'e2'});
    });

    test('an entry corrected on two devices takes its portions once', () {
      final at = dayTimeOf(start + minute);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      meet(start + minute);
      void correct(SharedDevice on, int when, num portions, String change) =>
          on.write(start + when, (it) {
            it.delete(SyncKind.potChange, 'c1');
            it.eat('pot', portions, entry: 'e', change: change, at: at);
          });
      correct(phone, 3 * minute, 2, 'c2');
      correct(tablet, 2 * minute, 0.5, 'c3');

      meet(start + day);
      expect(leftIn(third, 'pot'), 7);

      // Nor after the older version of the entry is erased.
      meet(start + 60 * day);
      expect(leftIn(third, 'pot'), 7);
      // Nor if the entry is removed and its portion stays taken.
      onPhone((it) => it.delete(SyncKind.dayEntry, 'e'), at: 61 * day);
      meet(start + 61 * day);
      expect(leftIn(third, 'pot'), 7);
      meet(start + 99 * day);
      expect(third.view.isGone(SyncKind.dayEntry, 'e'), isTrue);
      expect(leftIn(third, 'pot'), 7);
    });

    test(
      'an entry brought back on one device, corrected and removed on others, '
      'takes out what it says',
      () {
        final at = dayTimeOf(start + minute);
        onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
        meet(start);
        phone.write(start + 2 * minute, (it) {
          it.delete(SyncKind.dayEntry, 'e');
          it.delete(SyncKind.potChange, 'c1');
        });
        phone.write(start + 3 * minute, (it) {
          it.bringBack(SyncKind.dayEntry, 'e');
          it.bringBack(SyncKind.potChange, 'c1');
        });
        tablet.write(start + 2 * minute, (it) {
          it.delete(SyncKind.potChange, 'c1');
          it.eat('pot', 2, entry: 'e', change: 'c2', at: at);
        });
        tablet.write(start + 3 * minute, (it) {
          it.delete(SyncKind.dayEntry, 'e');
          it.delete(SyncKind.potChange, 'c2');
        });
        meet(start + day);
        final amount = phone.view.content(SyncKind.dayEntry, 'e')!['amount'];
        expect(phone.view.isInUse(SyncKind.dayEntry, 'e'), isTrue);
        expect(leftIn(phone, 'pot'), 9 - (amount! as num));
      },
    );

    test('two counts: the newer one, minus what was eaten after it', () {
      onPhone(
        (it) =>
            it.eat('pot', 2, entry: 'e1', change: 'c1', at: dayTimeOf(start)),
      );
      onPhone(
        (it) => it.count('pot', 6, change: 'c2', at: start + 5 * minute),
        at: 5 * minute,
      );
      onTablet(
        (it) => it.count('pot', 5, change: 'c3', at: start + 9 * minute),
        at: 9 * minute,
      );
      meet(start + day);
      expect(leftIn(third, 'pot'), 5);
      third.write(
        start + day,
        (it) => it.eat(
          'pot',
          1,
          entry: 'e2',
          change: 'c4',
          at: dayTimeOf(start + day),
        ),
      );
      meet(start + day);
      expect(leftIn(phone, 'pot'), 4);
    });

    test('a count that does not say what it took in goes by the numbers of its '
        'device, also if another one has the portion from a file', () {
      final at = dayTimeOf(start);
      // As a file writes them: the same ids, but numbers of another device.
      onPhone((it) => it.give('pot', 1, change: 'c1', at: at));
      onPhone(
        (it) => it.takeFromFile(
          SyncKind.potChange,
          'c2',
          counted('pot', 8, at: start),
          savedAt: start,
        ),
      );
      onTablet(
        (it) => it.give('pot', 1, change: 'c1', at: at),
        at: day,
      );
      meet(start + day);
      expect(leftIn(tablet, 'pot'), 8);
      expect(leftIn(phone, 'pot'), 8);
    });

    test(
      'deleted on one device while another one took a portion: it stays, and '
      'deleted again it has four new weeks',
      () {
        onPhone((it) => it.delete(SyncKind.pot, 'pot'));
        onTablet(
          (it) => it.give('pot', 1, change: 'c1', at: dayTimeOf(start)),
          at: minute,
        );
        phone.readAt(start + 40 * day, const []);
        expect(phone.view.isGone(SyncKind.pot, 'pot'), isTrue);

        meet(start + 40 * day);
        expect(leftIn(phone, 'pot'), 8);
        onPhone((it) => it.delete(SyncKind.pot, 'pot'), at: 41 * day);
        meet(start + 42 * day);
        expect(tablet.view.isInBin(SyncKind.pot, 'pot'), isTrue);
        meet(start + 70 * day);
        expect(tablet.view.isGone(SyncKind.pot, 'pot'), isTrue);
      },
    );

    test('correcting what was eaten from a deleted pot does not bring the pot '
        'back', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      onPhone((it) => it.delete(SyncKind.pot, 'pot'));
      onPhone((it) {
        it.delete(SyncKind.potChange, 'c1');
        it.eat('pot', 2, entry: 'e', change: 'c2', at: at);
      });
      onPhone((it) => it.delete(SyncKind.potChange, 'c2'));
      onPhone((it) => it.bringBack(SyncKind.potChange, 'c2'));
      expect(phone.view.isInBin(SyncKind.pot, 'pot'), isTrue);
    });

    /// Deleted on the phone, and kept by a portion that the tablet took.
    void keepByPortion() {
      onPhone((it) => it.delete(SyncKind.pot, 'pot'), at: 1);
      onTablet(
        (it) =>
            it.eat('pot', 2, entry: 'e', change: 'c1', at: dayTimeOf(start)),
        at: 2,
      );
      meet(start + minute);
      expect(leftIn(phone, 'pot'), 7);
    }

    test('correcting the only portion that keeps a pot does not remove it', () {
      keepByPortion();
      onTablet((it) {
        it.delete(SyncKind.potChange, 'c1');
        it.eat('pot', 3, entry: 'e', change: 'c2', at: dayTimeOf(start));
      }, at: minute);
      expect(tablet.view.isInUse(SyncKind.pot, 'pot'), isTrue);
      expect(leftIn(tablet, 'pot'), 6);
      meet(start + day);
      expect(third.view.isInUse(SyncKind.pot, 'pot'), isTrue);
      expect(leftIn(third, 'pot'), 6);
      // The other way round it is the same.
      onTablet((it) {
        it.eat('pot', 1, entry: 'e', change: 'c3', at: dayTimeOf(start));
        it.delete(SyncKind.potChange, 'c2');
      }, at: day);
      expect(leftIn(tablet, 'pot'), 8);
      expect(tablet.view.isInUse(SyncKind.potChange, 'c3'), isTrue);
    });

    test('taking that portion back lays the pot in the bin for four weeks, '
        'however long ago it was deleted', () {
      keepByPortion();
      meet(start + 40 * day);
      expect(leftIn(phone, 'pot'), 7);
      onTablet((it) {
        it.delete(SyncKind.potChange, 'c1');
        it.delete(SyncKind.dayEntry, 'e');
      }, at: 40 * day);
      meet(start + 67 * day);
      expect(third.view.isInBin(SyncKind.pot, 'pot'), isTrue);
      onPhone((it) => it.bringBack(SyncKind.pot, 'pot'), at: 67 * day);
      meet(start + 67 * day);
      expect(leftIn(third, 'pot'), 9);
      onPhone((it) => it.delete(SyncKind.pot, 'pot'), at: 68 * day);
      meet(start + 97 * day);
      expect(third.view.isGone(SyncKind.pot, 'pot'), isTrue);
    });

    test('a pot deleted together with a new portion stays deleted', () {
      onPhone((it) {
        it.delete(SyncKind.pot, 'pot');
        it.eat('pot', 1, entry: 'e', change: 'c1', at: dayTimeOf(start));
      });
      expect(phone.view.isInBin(SyncKind.pot, 'pot'), isTrue);
    });

    test('a count takes in every portion that the device knew, whatever the '
        'clocks say', () {
      final ahead = dayTimeOf(start + 60 * minute);
      onPhone((it) => it.eat('pot', 2, entry: 'e', change: 'c1', at: ahead));
      meet(start);
      onTablet(
        (it) => it.count('pot', 7, change: 'c2', at: start + minute),
        at: minute,
      );
      expect(leftIn(tablet, 'pot'), 7);
      // The same portion, but unknown to the one that counted.
      third.write(
        start + minute,
        (it) => it.eat('pot', 1, entry: 'e2', change: 'c3', at: ahead),
      );
      meet(start + day);
      expect(leftIn(phone, 'pot'), 6);
    });

    test('a count and a portion before it in the same minute', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 2, entry: 'e', change: 'c1', at: at));
      meet(start);
      onTablet((it) => it.count('pot', 7, change: 'c2', at: start));
      meet(start);
      expect(leftIn(phone, 'pot'), 7);
    });

    test('a count out of a file knows what the file says', () {
      final at = dayTimeOf(start);
      onPhone((it) {
        for (final (id, change) in [
          ('c1', given('pot', 1, at: at)),
          ('c2', counted('pot', 6, at: start)),
          ('c3', given('pot', 1, at: at)),
        ]) {
          it.takeFromFile(
            SyncKind.potChange,
            id,
            change,
            savedAt: start,
            knew: id == 'c2' ? {'c1'} : null,
          );
        }
      });
      meet(start);
      expect(leftIn(tablet, 'pot'), 5);
    });

    test('an entry corrected on two devices and then removed gives back '
        'everything', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      onPhone((it) => it.eat('pot', 1, entry: 'e9', change: 'c9', at: at));
      meet(start);
      for (final (on, portions, change) in [
        (phone, 2, 'c2'),
        (tablet, 3, 'c3'),
      ]) {
        on.write(start + minute * portions, (it) {
          it.delete(SyncKind.potChange, 'c1');
          it.eat('pot', portions, entry: 'e', change: change, at: at);
        });
      }
      meet(start + day);
      expect(leftIn(phone, 'pot'), 5);
      // As the store does it: only the change that the entry names.
      onPhone((it) {
        it.delete(SyncKind.potChange, 'c3');
        it.delete(SyncKind.dayEntry, 'e');
      }, at: day);
      meet(start + day);
      expect(leftIn(third, 'pot'), 8);
    });

    test('day and pot still agree when the bin has run out', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      meet(start);
      onTablet((it) {
        it.delete(SyncKind.potChange, 'c1');
        it.eat('pot', 3, entry: 'e', change: 'c2', at: at);
      }, at: 1);
      onPhone((it) {
        final entry = phone.view.content(SyncKind.dayEntry, 'e')!;
        it.put(
          SyncKind.dayEntry,
          'e',
          Content({...entry.values, 'time': '11:00'}),
        );
      }, at: 2);
      for (final after in [1, 40, 80]) {
        meet(start + after * day);
        expect(third.view.content(SyncKind.dayEntry, 'e')!['amount'], 1);
        expect(leftIn(third, 'pot'), 8, reason: '$after');
      }
    });

    test('an older version of an entry can be used again, and the pot goes by '
        'it', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      meet(start);
      for (final (on, portions, change) in [
        (phone, 2, 'c2'),
        (tablet, 3, 'c3'),
      ]) {
        on.write(start + minute * portions, (it) {
          it.delete(SyncKind.potChange, 'c1');
          it.eat('pot', portions, entry: 'e', change: change, at: at);
        });
      }
      meet(start + day);
      expect(leftIn(phone, 'pot'), 6);
      final older = phone.view.older(SyncKind.dayEntry, 'e').single;
      onPhone(
        (it) => it.useOlder(SyncKind.dayEntry, 'e', older.id),
        at: 2 * day,
      );
      meet(start + 2 * day);
      expect(third.view.content(SyncKind.dayEntry, 'e')!['amount'], 2);
      expect(leftIn(third, 'pot'), 7);
    });

    test('also if its portion was deleted earlier than that version went to '
        'the bin', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      meet(start);
      onPhone((it) {
        it.delete(SyncKind.potChange, 'c1');
        it.eat('pot', 3, entry: 'e', change: 'c2', at: at);
      }, at: minute);
      onTablet((it) {
        final entry = tablet.view.content(SyncKind.dayEntry, 'e')!;
        it.put(
          SyncKind.dayEntry,
          'e',
          Content({...entry.values, 'time': '11:00'}),
        );
      });
      meet(start + 20 * day);
      expect(leftIn(third, 'pot'), 6);
      meet(start + 40 * day);
      final older = phone.view.older(SyncKind.dayEntry, 'e').single;
      onPhone(
        (it) => it.useOlder(SyncKind.dayEntry, 'e', older.id),
        at: 40 * day,
      );
      meet(start + 40 * day);
      expect(third.view.content(SyncKind.dayEntry, 'e')!['amount'], 1);
      expect(leftIn(third, 'pot'), 8);
    });

    test('brought back after another device had erased it, a pot keeps its '
        'content when it is deleted again elsewhere', () {
      onPhone((it) => it.delete(SyncKind.pot, 'pot'), at: 1);
      meet(start + 2);
      onTablet((it) => it.bringBack(SyncKind.pot, 'pot'), at: 27 * day);
      phone.readAt(start + 30 * day, const []);
      meet(start + 30 * day);
      expect(leftIn(third, 'pot'), 9);
      onPhone((it) => it.delete(SyncKind.pot, 'pot'), at: 30 * day + 1);
      third.write(
        start + 30 * day + 2,
        (it) =>
            it.eat('pot', 2, entry: 'e', change: 'c1', at: dayTimeOf(start)),
      );
      meet(start + 60 * day, [phone, tablet]);
      expect(phone.view.isGone(SyncKind.pot, 'pot'), isTrue);
      meet(start + 60 * day);
      expect(leftIn(phone, 'pot'), 7);
    });

    test('an erased pot leaves only the portions of what stands on a day', () {
      final at = dayTimeOf(start);
      onPhone((it) => it.eat('pot', 1, entry: 'e', change: 'c1', at: at));
      onPhone((it) => it.give('pot', 1, change: 'c2', at: at));
      onPhone((it) => it.delete(SyncKind.pot, 'pot'));
      meet(start + 30 * day);
      expect(phone.data.thing(SyncKind.pot, 'pot')!.content, isNull);
      expect(phone.data.thing(SyncKind.potChange, 'c1')!.content, isNotNull);
      expect(phone.data.thing(SyncKind.potChange, 'c2')!.content, isNull);
      expect(phone.view.isInUse(SyncKind.dayEntry, 'e'), isTrue);
    });
  });

  group('a recipe changed on two devices that did not know of each other', () {
    setUp(() {
      onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
      meet(start);
      onPhone((it) => it.put(_recipe, 'r', recipe('Hot chili')), at: minute);
      onTablet((it) => it.put(_recipe, 'r', recipe('Mild')), at: 2 * minute);
    });

    test('the newer one is used, the other one is in the bin for 4 weeks', () {
      meet(start + day);
      for (final it in [phone, tablet, third]) {
        expect(it.nameOf(_recipe, 'r'), 'Mild');
        expect(it.olderNames(_recipe, 'r'), ['Hot chili']);
        expect(it.view.older(_recipe, 'r').single.since, start + day);
      }
      meet(start + 29 * day);
      expect(phone.olderNames(_recipe, 'r'), ['Hot chili']);
      meet(start + 29 * day + minute);
      expect(phone.olderNames(_recipe, 'r'), isEmpty);
      expect(phone.nameOf(_recipe, 'r'), 'Mild');
      expect(
        phone.data
            .thing(_recipe, 'r')!
            .contents
            .values
            .where((it) => it.content?['name'] == 'Hot chili'),
        isEmpty,
      );
    });

    test(
      'whoever goes on with the used one leaves the other in the bin, and it '
      'is not used again by itself',
      () {
        meet(start + day);
        // This device's clock is behind both.
        onPhone((it) => it.put(_recipe, 'r', recipe('Milder')), at: -day);
        expect(phone.nameOf(_recipe, 'r'), 'Milder');
        expect(phone.olderNames(_recipe, 'r'), ['Hot chili']);
        onTablet((it) => it.delete(_recipe, 'r'), at: 2 * day);
        meet(start + 2 * day);
        expect(third.nameOf(_recipe, 'r'), 'Milder');
        expect(third.olderNames(_recipe, 'r'), ['Hot chili']);
        onPhone((it) => it.delete(_recipe, 'r'), at: 3 * day);
        meet(start + 3 * day);
        expect(third.view.isInBin(_recipe, 'r'), isTrue);
      },
    );

    test('if the used one is deleted by somebody who did not know the other, '
        'the other is used', () {
      phone.readAt(start + day, [tablet.data]);
      onTablet((it) => it.delete(_recipe, 'r'), at: day);
      meet(start + 2 * day);
      expect(third.nameOf(_recipe, 'r'), 'Hot chili');
      expect(third.olderNames(_recipe, 'r'), ['Mild']);
    });

    test('that still holds if one of them was erased here and the other '
        'there', () {
      phone.readAt(start + day, [tablet.data]);
      phone.readAt(start + 40 * day, const []);
      expect(phone.olderNames(_recipe, 'r'), isEmpty);
      final hot = SharedDevice('fourth')
        ..readAt(start, [third.data])
        ..write(start + minute, (it) => it.put(_recipe, 'r', recipe('Fourth')));
      onTablet((it) => it.delete(_recipe, 'r'), at: day);
      tablet.readAt(start + 2 * day, [hot.data]);
      tablet.readAt(start + 40 * day, const []);
      meet(start + 40 * day);
      expect(phone.nameOf(_recipe, 'r'), 'Fourth');
    });

    test('deleted on two devices, each with another version in front: it lies '
        'in the bin and has not lost its content', () {
      final files = (phone.data, tablet.data);
      onTablet((it) => it.delete(_recipe, 'r'), at: day);
      phone.readAt(start + day, [files.$2]);
      expect(phone.nameOf(_recipe, 'r'), 'Mild');
      onPhone((it) => it.delete(_recipe, 'r'), at: day);
      tablet.readAt(start + day, [files.$1]);
      expect(tablet.nameOf(_recipe, 'r'), 'Hot chili');
      onTablet((it) => it.delete(_recipe, 'r'), at: day);

      meet(start + 2 * day);
      expect(third.view.inBin(_recipe), {'r'});
      expect(third.view.content(_recipe, 'r')!['name'], 'Mild');
      expect(third.olderNames(_recipe, 'r'), ['Hot chili']);
      meet(start + 40 * day);
      expect(third.view.isGone(_recipe, 'r'), isTrue);
    });

    test(
      'the older one can be a recipe of its own again, beside the other',
      () {
        onPhone((it) => it.move('r', 'folder'));
        meet(start + day);
        final older = phone.view.older(_recipe, 'r').single;
        onPhone((it) => it.bringBackOlder('r', older.id, 'new'), at: 2 * day);
        meet(start + 2 * day);
        expect(tablet.nameOf(_recipe, 'r'), 'Mild');
        expect(tablet.olderNames(_recipe, 'r'), isEmpty);
        expect(tablet.nameOf(_recipe, 'new'), 'Hot chili');
        expect(tablet.data.thing(_recipe, 'new')!.folderId, 'folder');
      },
    );
  });

  test(
    'knowing the other change, the later one is used and nothing goes to the '
    'bin',
    () {
      onPhone((it) => it.put(_recipe, 'r', recipe('One')));
      meet(start);
      onPhone((it) => it.put(_recipe, 'r', recipe('Two')), at: day);
      meet(start + day);
      onTablet((it) => it.put(_recipe, 'r', recipe('Three')), at: 2 * day);
      meet(start + 2 * day);
      expect(phone.nameOf(_recipe, 'r'), 'Three');
      expect(phone.olderNames(_recipe, 'r'), isEmpty);
    },
  );

  test('a phone a year ahead does not win against a later change that knew its '
      'own, whatever the kind', () {
    onPhone((it) {
      it.put(_recipe, 'r', recipe('Ahead'));
      it.move('r', 'f1');
      it.put(SyncKind.folder, 'f1', named('F1'));
      it.put(SyncKind.folder, 'f2', named('F2'));
      it.put(SyncKind.target, 'target:2027-03-01', named('Ahead'));
      it.put(SyncKind.bodyData, bodyId, named('Ahead'));
    }, at: year);
    meet(start);
    onTablet((it) {
      it.put(_recipe, 'r', recipe('Later'));
      it.move('r', 'f2');
      it.put(SyncKind.target, 'target:2027-03-01', named('Later'));
      it.put(SyncKind.bodyData, bodyId, named('Later'));
    }, at: minute);
    meet(start + minute);
    expect(phone.nameOf(_recipe, 'r'), 'Later');
    expect(phone.olderNames(_recipe, 'r'), isEmpty);
    expect(phone.view.folderOf('r'), 'f2');
    expect(phone.nameOf(SyncKind.target, 'target:2027-03-01'), 'Later');
    expect(phone.nameOf(SyncKind.bodyData, bodyId), 'Later');
  });

  group('deleted on one device', () {
    setUp(() {
      onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
      meet(start);
      onPhone((it) => it.delete(_recipe, 'r'), at: 5 * minute);
    });

    test('and nothing else: it is in the bin of all, then gone', () {
      meet(start + day);
      expect(tablet.view.inBin(_recipe), {'r'});
      expect(tablet.view.inUse(_recipe), isEmpty);
      meet(start + 30 * day);
      expect(tablet.view.isGone(_recipe, 'r'), isTrue);
      expect(tablet.data.thing(_recipe, 'r')!.content, isNull);
    });

    test('and changed on another one before that: the changed one stays', () {
      onTablet((it) => it.put(_recipe, 'r', recipe('Changed')), at: minute);
      meet(start + day);
      expect(phone.nameOf(_recipe, 'r'), 'Changed');
      expect(phone.olderNames(_recipe, 'r'), isEmpty);
    });

    test('and only moved on another one: it stays, also after four weeks in '
        'the bin here', () {
      onTablet((it) => it.move('r', 'folder'), at: minute);
      phone.readAt(start + 40 * day, const []);
      expect(phone.view.isGone(_recipe, 'r'), isTrue);
      meet(start + 40 * day);
      expect(phone.nameOf(_recipe, 'r'), 'Chili');

      // Deleted again, it lies in the bin with all that was in it.
      onPhone((it) => it.delete(_recipe, 'r'), at: 41 * day);
      meet(start + 42 * day);
      expect(tablet.view.inBin(_recipe), {'r'});
      expect(tablet.view.content(_recipe, 'r')!['name'], 'Chili');
    });

    test('after a change, and erased, while another one moved it: it stays as '
        'that one saw it', () {
      final other = SharedDevice('other')..readAt(start, [tablet.data]);
      other.write(start, (it) => it.put(_recipe, 'r', recipe('Changed')));
      other.write(start, (it) => it.delete(_recipe, 'r'));
      other.readAt(start + 40 * day, const []);
      onTablet((it) => it.move('r', 'folder'));
      meet(start + 40 * day, [other, tablet]);
      expect(other.nameOf(_recipe, 'r'), 'Chili');
    });

    test('and on another one too, brought back by a third that knew only one '
        'of them: it stays', () {
      onTablet((it) => it.delete(_recipe, 'r'));
      third.readAt(start + day, [phone.data]);
      third.write(start + day, (it) => it.bringBack(_recipe, 'r'));
      meet(start + day);
      expect(phone.nameOf(_recipe, 'r'), 'Chili');
    });

    test('and brought back there: another edit stays the used one', () {
      onPhone((it) => it.bringBack(_recipe, 'r'), at: 9 * minute);
      onTablet((it) => it.put(_recipe, 'r', recipe('Changed')), at: minute);
      meet(start + day);
      expect(phone.nameOf(_recipe, 'r'), 'Changed');
      expect(phone.olderNames(_recipe, 'r'), isEmpty);
    });
  });

  test('a device that was away for 6 months brings nothing back', () {
    onPhone((it) {
      it.put(_recipe, 'r', recipe('Chili', [ofFood('f')]));
      it.put(SyncKind.food, 'f', food('Skyr'));
      it.put(SyncKind.unitWeight, 'w', weightOf('f', 20));
      it.put(SyncKind.folder, 'folder', named('Folder'));
      it.put(SyncKind.product, 'product:1', named('Oats'));
      it.put(SyncKind.pot, 'pot', pot(4));
      it.eat('pot', 1, entry: 'e', change: 'c', at: dayTimeOf(start));
      it.put(SyncKind.target, 't', named('Target'));
      it.put(SyncKind.bodyData, bodyId, named('Body'));
      it.put(SyncKind.device, 'phone', named('Phone'));
    });
    meet(start);
    final everything = [
      for (final area in phone.data.areas.values) ...area.things.keys,
    ];
    expect({for (final (kind, _) in everything) kind}, {...SyncKind.values});
    onPhone((it) {
      for (final (kind, id) in everything) {
        it.delete(kind, id);
      }
    });
    phone.readAt(start + 100 * day, const []);
    meet(start + 183 * day);
    for (final (kind, id) in everything) {
      expect(tablet.view.isGone(kind, id), isTrue, reason: '$kind');
      expect(tablet.data.thing(kind, id)!.content, isNull, reason: '$kind');
    }
  });

  test('two filled devices joined for the first time lose nothing', () {
    void fill(SharedDevice device, String own) => device.write(start, (it) {
      for (final kind in SyncKind.values) {
        if (kind == SyncKind.potChange) continue;
        if (kind != SyncKind.bodyData) {
          it.put(kind, '$own ${kind.name}', named('$own ${kind.name}'));
        }
        // One that both have, as from a file, but not the same any more.
        it.put(
          kind,
          kind == SyncKind.bodyData ? bodyId : 'both',
          named('$own both'),
        );
      }
      // One that is the same on both, as from a file.
      it.put(_recipe, 'same', recipe('Same'));
    });
    fill(phone, 'phone');
    fill(tablet, 'tablet');
    onTablet((it) => it.delete(_recipe, 'same'));

    meet(start + day, [phone, tablet]);

    for (final kind in SyncKind.values) {
      if (kind == SyncKind.potChange) continue;
      if (kind != SyncKind.bodyData) {
        for (final own in ['phone', 'tablet']) {
          final name = '$own ${kind.name}';
          expect(phone.nameOf(kind, name), name);
        }
      }
      final both = kind == SyncKind.bodyData ? bodyId : 'both';
      expect(phone.nameOf(kind, both), 'tablet both');
      expect(phone.olderNames(kind, both), ['phone both'], reason: '$kind');
    }
    // Deleted on one of them, which did not know the other's.
    expect(tablet.nameOf(_recipe, 'same'), 'Same');
    expect(tablet.olderNames(_recipe, 'same'), isEmpty);
  });

  group('a new phone filled from an old file', () {
    setUp(() {
      onPhone((it) {
        it.put(SyncKind.folder, 'f1', named('F1'));
        it.put(SyncKind.folder, 'f2', named('F2'));
        it.put(_recipe, 'r', recipe('January'));
        it.move('r', 'f1');
        it.put(SyncKind.bodyData, bodyId, named('January'));
      });
    });

    void fill(SharedDevice device, int at, {String name = 'January'}) =>
        device.write(start + at, (it) {
          for (final (kind, id, content, folder) in [
            (SyncKind.folder, 'f1', named('F1'), null),
            (_recipe, 'r', recipe(name), 'f1'),
            (SyncKind.bodyData, bodyId, named(name), null),
          ]) {
            it.takeFromFile(
              kind,
              id,
              content,
              savedAt: start + (name == 'January' ? minute : day),
              folderId: folder,
            );
          }
        });

    test('edits and moves that the file did not know win, whatever the clocks '
        'say, and what the file had is in the bin', () {
      onPhone((it) {
        it.put(_recipe, 'r', recipe('February'));
        it.move('r', 'f2');
        it.put(SyncKind.bodyData, bodyId, named('February'));
      }, at: -year);
      fill(tablet, 60 * day);
      expect(tablet.nameOf(_recipe, 'r'), 'January');
      expect(tablet.view.folderOf('r'), 'f1');
      meet(start + 60 * day);
      for (final kind in [_recipe, SyncKind.bodyData]) {
        final id = kind == _recipe ? 'r' : bodyId;
        expect(third.nameOf(kind, id), 'February');
        expect(third.olderNames(kind, id), ['January']);
      }
      expect(third.view.folderOf('r'), 'f2');
    });

    test('what was deleted stays deleted, but lies in the bin for four weeks, '
        'also if it was erased', () {
      onPhone((it) => it.delete(_recipe, 'r'), at: 1);
      phone.readAt(start + 60 * day, const []);
      expect(phone.view.isGone(_recipe, 'r'), isTrue);
      fill(tablet, 60 * day);
      meet(start + 60 * day);
      expect(tablet.view.inUse(_recipe), isEmpty);
      expect(tablet.nameOf(SyncKind.bodyData, bodyId), 'January');
      meet(start + 87 * day);
      expect(third.view.inBin(_recipe), {'r'});
      expect(third.view.content(_recipe, 'r')!['name'], 'January');
      meet(start + 89 * day);
      expect(third.view.isGone(_recipe, 'r'), isTrue);
    });

    test('what somebody does with it there counts like anything else', () {
      onPhone((it) => it.delete(_recipe, 'r'), at: 1);
      fill(tablet, 60 * day);
      onTablet((it) => it.move('r', null), at: 60 * day);
      fill(third, 60 * day);
      meet(start + 60 * day);
      expect(phone.nameOf(_recipe, 'r'), 'January');
      expect(phone.view.folderOf('r'), isNull);
    });

    test(
      'of two files the one saved later counts, whichever was read last',
      () {
        fill(tablet, 61 * day, name: 'March');
        fill(third, 62 * day);
        meet(start + 62 * day, [tablet, third]);
        expect(third.nameOf(_recipe, 'r'), 'March');
        expect(third.olderNames(_recipe, 'r'), ['January']);
      },
    );

    test('a device takes from it only what it does not know', () {
      onPhone((it) => it.delete(_recipe, 'r'));
      fill(phone, day);
      expect(phone.view.inBin(_recipe), {'r'});
    });

    test('a portion in it does not bring a deleted pot back', () {
      final (change, entry) = eaten(
        'pot',
        1,
        entry: 'e',
        change: 'c',
        at: dayTimeOf(start),
      );
      onPhone((it) {
        it.put(SyncKind.pot, 'pot', pot(9));
        it.put(SyncKind.potChange, 'c', change);
        it.put(SyncKind.dayEntry, 'e', entry);
      });
      onPhone((it) => it.delete(SyncKind.pot, 'pot'));
      onTablet((it) {
        for (final (kind, id, content) in [
          (SyncKind.pot, 'pot', pot(9)),
          (SyncKind.potChange, 'c', change),
          (SyncKind.dayEntry, 'e', entry),
        ]) {
          it.takeFromFile(kind, id, content, savedAt: start);
        }
      }, at: 60 * day);
      meet(start + 60 * day);
      expect(third.view.isInBin(SyncKind.pot, 'pot'), isTrue);
      expect(third.view.isInUse(SyncKind.dayEntry, 'e'), isTrue);
    });
  });

  test(
    'an older version of anything can be used again, and the one used so far '
    'lies in the bin then',
    () {
      for (final kind in SyncKind.values) {
        if (kind == SyncKind.potChange || kind == SyncKind.pot) continue;
        onPhone((it) => it.put(kind, 'x', named('Phone')));
        onTablet((it) => it.put(kind, 'x', named('Tablet')), at: 1);
      }
      meet(start);
      for (final kind in SyncKind.values) {
        if (kind == SyncKind.potChange || kind == SyncKind.pot) continue;
        final older = third.view.older(kind, 'x').single;
        expect(older.content['name'], 'Phone');
        third.write(start - day, (it) => it.useOlder(kind, 'x', older.id));
        meet(start + day);
        expect(phone.nameOf(kind, 'x'), 'Phone', reason: '$kind');
        expect(phone.olderNames(kind, 'x'), ['Tablet'], reason: '$kind');
      }
      meet(start + 40 * day);
      expect(phone.olderNames(SyncKind.food, 'x'), isEmpty);
    },
  );

  test('a move that knew the last one counts as later, also against a third '
      'device', () {
    onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
    meet(start);
    onPhone((it) => it.move('r', 'a'), at: year);
    tablet.readAt(start, [phone.data]);
    onTablet((it) => it.move('r', 'b'), at: minute);
    third.write(start + 2 * minute, (it) => it.move('r', 'c'));
    meet(start + day);
    expect(phone.data.thing(_recipe, 'r')!.folderId, 'b');
  });

  test('moved on one device and changed on the other: both are kept', () {
    onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
    onPhone((it) => it.put(SyncKind.folder, 'f', named('Folder')));
    meet(start);
    onPhone((it) => it.move('r', 'f'), at: minute);
    onTablet((it) => it.put(_recipe, 'r', recipe('Hot chili')), at: day);
    meet(start + day);
    expect(third.nameOf(_recipe, 'r'), 'Hot chili');
    expect(third.view.folderOf('r'), 'f');
    expect(third.olderNames(_recipe, 'r'), isEmpty);

    // A deleted folder deletes no recipe, and has it again afterwards.
    onPhone((it) => it.delete(SyncKind.folder, 'f'), at: day);
    meet(start + day);
    expect(third.view.folderOf('r'), isNull);
    expect(third.nameOf(_recipe, 'r'), 'Hot chili');
    onPhone((it) => it.bringBack(SyncKind.folder, 'f'), at: day);
    meet(start + day);
    expect(third.view.folderOf('r'), 'f');
  });

  test('moved on two devices: the last move decides', () {
    onPhone((it) {
      it.put(_recipe, 'r', recipe('Chili'));
      for (final id in ['a', 'b', 'c']) {
        it.put(SyncKind.folder, id, named(id));
      }
    });
    meet(start);
    onPhone((it) => it.move('r', 'a'), at: 5 * minute);
    onTablet((it) => it.move('r', 'b'), at: 9 * minute);
    third.write(start + minute, (it) => it.move('r', 'c'));
    meet(start + day);
    expect(phone.view.folderOf('r'), 'b');
    expect(third.view.folderOf('r'), 'b');
    // Out of it, on a device whose clock is behind.
    onPhone((it) => it.move('r', null), at: -year);
    meet(start + day);
    expect(tablet.view.folderOf('r'), isNull);
    // Changed since, the move does not keep the old words anywhere.
    onTablet((it) => it.put(_recipe, 'r', recipe('New')), at: day);
    meet(start + day);
    expect(
      [
        for (final it in phone.data.thing(_recipe, 'r')!.moves.values)
          it.content,
      ],
      [null],
    );
  });

  test(
    'changes that were begun before another device changed the recipe do not '
    'wipe that out',
    () {
      onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
      meet(start);
      final from = phone.data.thing(_recipe, 'r')!.used!.id;
      onTablet((it) => it.put(_recipe, 'r', recipe('Tablet')), at: minute);
      meet(start + minute);
      onPhone(
        (it) => it.put(_recipe, 'r', recipe('Phone'), from: from),
        at: 2 * minute,
      );
      meet(start + day);
      expect(third.nameOf(_recipe, 'r'), 'Phone');
      expect(third.olderNames(_recipe, 'r'), ['Tablet']);
    },
  );

  group('own foods', () {
    setUp(() {
      onPhone((it) {
        it.put(SyncKind.product, 'product:1', named('Oats'));
        it.put(SyncKind.food, 'f', food('Skyr'));
        it.put(SyncKind.unitWeight, 'w', weightOf('f', 20));
        it.put(_recipe, 'r', recipe('Bowl', [ofFood('f', name: 'Skyr')]));
      });
      meet(start);
    });

    Object? inBowl(SharedDevice device, [String column = 'food_name']) =>
        device.view.content(_recipe, 'r')!.parts.single[column];

    test('a changed food changes its recipes, and that is no edit of them', () {
      onPhone((it) => it.put(SyncKind.food, 'f', food('Quark')), at: day);
      onTablet(
        (it) => it.put(
          _recipe,
          'r',
          recipe('Large bowl', [ofFood('f', name: 'Skyr', grams: 300)]),
        ),
      );
      meet(start + day);
      expect(third.nameOf(_recipe, 'r'), 'Large bowl');
      expect(third.olderNames(_recipe, 'r'), isEmpty);
      expect(inBowl(third), 'Quark');
      expect(inBowl(third, 'nutrients'), '{"of":"Quark"}');
    });

    test('an erased food is still what its recipes say, until these are gone '
        'too', () {
      onPhone((it) => it.put(SyncKind.food, 'f', food('Quark')), at: day);
      onPhone((it) => it.delete(SyncKind.food, 'f'), at: day);
      meet(start + 40 * day);
      expect(third.view.isGone(SyncKind.food, 'f'), isTrue);
      expect(third.view.inBin(SyncKind.food), isEmpty);
      expect(inBowl(third), 'Quark');
      expect(third.data.thing(SyncKind.unitWeight, 'w')!.content, isNull);
      onPhone((it) => it.delete(_recipe, 'r'), at: 41 * day);
      meet(start + 80 * day);
      expect(third.data.thing(SyncKind.food, 'f')!.content, isNull);
    });

    test('erased here and changed there, it has its weights again', () {
      onPhone((it) => it.delete(SyncKind.food, 'f'));
      phone.readAt(start + 40 * day, const []);
      expect(phone.view.inUse(SyncKind.unitWeight), isEmpty);
      onTablet((it) => it.put(SyncKind.food, 'f', food('Quark')), at: minute);
      meet(start + 40 * day);
      expect(phone.nameOf(SyncKind.food, 'f'), 'Quark');
      expect(phone.view.inUse(SyncKind.unitWeight), {'w'});
    });

    test('a corrected package takes its place in the recipes, but does not '
        'undo an edit elsewhere', () {
      final oats = [ofFood('product:1', source: 'product', name: 'Oats')];
      onPhone((it) {
        it.put(_recipe, 'r', recipe('Bowl', oats));
        it.put(_recipe, 'r2', recipe('Porridge', oats));
      });
      meet(start);
      onPhone((it) {
        it.put(SyncKind.food, 'o', food('My oats', product: 'product:1'));
        it.useOwnFood('product', 'product:1', 'o');
      }, at: day);
      onTablet((it) => it.put(_recipe, 'r', recipe('New', oats)), at: minute);
      meet(start + day);
      expect(third.nameOf(_recipe, 'r'), 'New');
      expect(third.olderNames(_recipe, 'r'), isEmpty);
      final part = third.view.content(_recipe, 'r2')!.parts.single;
      expect((part['food_source'], part['food_name']), ('own', 'My oats'));

      onPhone((it) => it.delete(SyncKind.food, 'o'), at: day);
      meet(start + 40 * day);
      final after = third.view.content(_recipe, 'r2')!.parts.single;
      expect(after['food_source'], 'product');
      expect(after['food_key'], 'product:1');
      expect(after['food_name'], 'My oats');
    });
  });

  group('the bin', () {
    setUp(() {
      onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
      meet(start);
    });

    test('something set again has only the new content', () {
      onPhone((it) => it.delete(_recipe, 'r'));
      onPhone((it) => it.put(_recipe, 'r', recipe('New')));
      meet(start);
      expect(tablet.nameOf(_recipe, 'r'), 'New');
      expect(tablet.olderNames(_recipe, 'r'), isEmpty);
    });

    test('deleted, brought back and deleted again: four weeks from then', () {
      onPhone((it) => it.delete(_recipe, 'r'));
      onPhone((it) => it.bringBack(_recipe, 'r'), at: 20 * day);
      onPhone((it) => it.delete(_recipe, 'r'), at: 25 * day);
      meet(start + 40 * day);
      expect(tablet.view.inBin(_recipe), {'r'});
      meet(start + 54 * day);
      expect(tablet.view.inBin(_recipe), isEmpty);
    });

    test('a date that a wrong clock set ahead does not come back after one '
        'device has put it right', () {
      phone.write(
        start,
        (it) => it.delete(_recipe, 'r'),
        binDate: start + 10 * year,
      );
      meet(start);
      phone.data = phone.data.redated(limit: start + 29 * day, to: start);
      meet(start + day);
      expect(tablet.data.thing(_recipe, 'r')!.deletedAt, start);
    });

    test('emptied: all in it is gone, older versions too', () {
      onPhone((it) => it.put(_recipe, 'r', recipe('A')));
      onTablet((it) => it.put(_recipe, 'r', recipe('B')), at: minute);
      onPhone((it) => it.put(_recipe, 'r2', recipe('Other')));
      onPhone((it) => it.delete(_recipe, 'r2'));
      meet(start);
      phone.data = phone.data.tidied(now: start, isOver: (_) => true);
      meet(start);
      expect(tablet.view.inUse(_recipe), {'r'});
      expect(tablet.view.inBin(_recipe), isEmpty);
      expect(tablet.olderNames(_recipe, 'r'), isEmpty);
    });
  });

  test('something missing that a device claims to know is not deleted', () {
    onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
    meet(start);
    final damaged = SharedData({
      SyncArea.kitchen: AreaData(
        knowledge: tablet.data[SyncArea.kitchen].knowledge,
      ),
    });
    phone.readAt(start, [damaged]);
    expect(phone.nameOf(_recipe, 'r'), 'Chili');
  });

  test('of areas that are not shared nothing is taken for known', () {
    onPhone((it) {
      it.put(_recipe, 'r', recipe('Chili'));
      it.put(SyncKind.dayEntry, 'e', named('Eaten'));
      it.put(SyncKind.bodyData, bodyId, named('Body'));
    });
    tablet.readAt(start, [
      phone.data.only({SyncArea.kitchen}),
    ]);
    expect(tablet.view.inUse(_recipe), {'r'});
    expect(tablet.data.areas.keys, [SyncArea.kitchen]);
    // Switched on later.
    onPhone((it) => it.put(_recipe, 'r', recipe('New')));
    tablet.readAt(start, [phone.data]);
    expect(tablet.data, phone.data);
  });

  test('a copied phone is another device, also after both went on', () {
    onPhone((it) => it.put(_recipe, 'r', recipe('Chili')));
    final copy = SharedDevice('copy', data: phone.data);
    onPhone((it) => it.put(_recipe, 'r', recipe('Old phone')), at: minute);
    copy.write(
      start + 2 * minute,
      (it) => it.put(_recipe, 'r', recipe('New phone')),
    );
    meet(start + day, [phone, copy]);
    expect(phone.nameOf(_recipe, 'r'), 'New phone');
    expect(phone.olderNames(_recipe, 'r'), ['Old phone']);
  });

  test('a device goes on with its numbers after it was started again', () {
    onPhone((it) => it.put(_recipe, 'r', recipe('One')));
    meet(start);
    phone = SharedDevice('phone', data: phone.data);
    onPhone((it) => it.put(_recipe, 'r', recipe('Two')));
    meet(start);
    expect(tablet.nameOf(_recipe, 'r'), 'Two');
  });
}
