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

    test('a count takes in what the same device wrote in the same minute, also '
        'if another one has that from a file', () {
      final at = dayTimeOf(start);
      // As a file writes them: the same ids, but numbers of another device.
      onPhone((it) => it.give('pot', 1, change: 'c1', at: at));
      onPhone((it) => it.count('pot', 8, change: 'c2', at: start));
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
