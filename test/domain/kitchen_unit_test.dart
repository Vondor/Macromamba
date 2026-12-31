// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/typed_number.dart';

KitchenCount count(num it) => KitchenCount.of(it)!;

void main() {
  test('the words that are stored are never renamed', () {
    expect(
      [for (final it in KitchenUnit.values) it.name],
      [
        'piece', 'slice', 'clove', 'teaspoon', 'tablespoon', 'cup', //
        'can', 'pack',
      ],
    );
    expect(KitchenUnit.named('g'), isNull);
  });

  test('a food nobody has used begins with what a cook would take one of', () {
    KitchenUnit? of(List<KitchenUnit> units) => KitchenUnit.likeliest(units);
    final (piece, slice, clove, teaspoon, tablespoon) = (
      KitchenUnit.piece,
      KitchenUnit.slice,
      KitchenUnit.clove,
      KitchenUnit.teaspoon,
      KitchenUnit.tablespoon,
    );
    final (cup, can, pack) = (
      KitchenUnit.cup,
      KitchenUnit.can,
      KitchenUnit.pack,
    );
    for (final (units, first) in [
      ([piece, cup], piece), // an onion
      ([teaspoon, tablespoon], tablespoon), // oil
      ([slice, teaspoon, tablespoon, pack], slice), // butter
      ([teaspoon, tablespoon, cup], tablespoon), // flour
      ([tablespoon, cup], cup), // rice, and milk
      ([tablespoon, cup, can], can), // beans
      ([clove, teaspoon], clove),
      ([teaspoon], teaspoon),
      ([cup, pack], cup),
    ]) {
      expect(of(units), first, reason: '$units');
    }
    for (final it in KitchenUnit.values) {
      expect(of([it]), it);
    }
  });

  test('a number that looks like grams is told from a large pot', () {
    bool of(KitchenUnit unit, num n, double one) =>
        isMeantAsGrams(unit, count(n), gramsOfCount(count(n), one));
    expect(of(KitchenUnit.piece, 160, 80), isTrue); // onions
    expect(of(KitchenUnit.tablespoon, 20, 13.5), isTrue);
    expect(of(KitchenUnit.clove, 20, 3), isTrue);
    expect(of(KitchenUnit.can, 400, 400), isTrue);
    for (final (unit, n, one) in [
      (KitchenUnit.piece, 20, 100.0), // potatoes for a party: just 2 kg
      (KitchenUnit.piece, 60, 5.0), // mussels
      (KitchenUnit.piece, 12, 910.0), // cabbages, but nobody types 12 g
      (KitchenUnit.slice, 40, 45.0),
      (KitchenUnit.tablespoon, 19, 13.5),
      (KitchenUnit.cup, 19, 250.0),
    ]) {
      expect(of(unit, n, one), isFalse, reason: '$n ${unit.name}');
    }
  });

  test('grams are exact to the thousandth, without the noise of decimals', () {
    for (final (of, one, all) in [
      (2, 13.5, 27.0),
      (0.5, 80.0, 40.0),
      (3, 0.1, 0.3), // 0.30000000000000004 in binary numbers
      (1.5, 4.5, 6.75),
      (0.333, 80.0, 26.64),
      (0.001, 0.4, 0.0), // less than anything can weigh
      (99999, 99999.0, 9999800001.0),
      // Halves of a thousandth go up, also those that lie below in binary.
      (0.5, 0.001, 0.001),
      (0.5, 0.009, 0.005),
      (1.005, 0.1, 0.101),
      (0.333, 0.5, 0.167),
      (0.333, 0.1, 0.033),
    ]) {
      expect(gramsOfCount(count(of), one), all, reason: '$of x $one');
    }
  });

  test('what one weighed leads to the same grams again', () {
    for (final (of, one) in [
      (2, 13.5),
      (0.5, 80.0),
      (3, 33.333),
      (7, 0.7),
      (0.25, 12.0),
      (12, 4.55),
      (1.5, 150.0),
    ]) {
      final all = gramsOfCount(count(of), one);
      expect(gramsOfOne(count(of), all), one, reason: '$of x $one');
    }
    // Grams that no weight of one leads to exactly.
    expect(gramsOfOne(count(3), 100), 33.333);
  });

  test(
    'the buttons go by whole ones, below one by halves, never to nothing',
    () {
      List<num> steps(num from, KitchenCount Function(KitchenCount) next) {
        final all = <num>[];
        var it = count(from);
        for (var i = 0; i < 5; i++) {
          it = next(it);
          all.add(it.number);
        }
        return all;
      }

      expect(steps(3, (it) => it.less), [2, 1, 0.5, 0.25, 0.25]);
      expect(steps(0.1, (it) => it.more), [0.25, 0.5, 1, 2, 3]);
      expect(steps(1.5, (it) => it.less).first, 1);
      expect(steps(1.5, (it) => it.more).first, 2);
      expect(count(99999).more, count(99999));
      expect(count(0.1).less, count(0.1));
    },
  );

  test('a number is read with a fraction, a comma or a point', () {
    for (final (text, value) in [
      ('½', 0.5),
      ('1½', 1.5),
      (' 2 ¼ ', 2.25),
      ('¾', 0.75),
      ('0,5', 0.5),
      ('.5', 0.5),
      ('2', 2.0),
      ('1/2', 0.5),
      ('1 / 2', 0.5),
      ('1 1/2', 1.5),
      ('12 3/4', 12.75),
      ('1⁄4', 0.25),
      ('3/2', 1.5),
      ('1/3', 0.333),
    ]) {
      expect(
        KitchenCount.read(text),
        isA<NumberTyped>().having((it) => it.value, 'value', value),
        reason: text,
      );
    }
    expect(KitchenCount.read(''), isA<NothingTyped>());
    expect(KitchenCount.read('½½'), isA<NotANumber>());
    expect(KitchenCount.read('-1'), isA<NotANumber>());
    // Nobody can tell 1 1/2 from 11 halves, and the others are nothing.
    for (final text in ['11/2', '1/0', '1/', '/2', '1/2/3', '1,5 1/2']) {
      expect(KitchenCount.read(text), isNot(isA<NumberTyped>()), reason: text);
    }
    expect(KitchenCount.read('1.500'), isA<AmbiguousNumber>());
    expect(KitchenCount.read('100000'), isA<NumberTooLong>());
    expect(KitchenCount.of(0), isNull);
    expect(KitchenCount.of(0.0001), isNull);
    expect(KitchenCount.of(double.nan), isNull);
  });

  test(
    'what is stored is read again, and anything strange counts as grams',
    () {
      for (final it in [
        Entered(KitchenUnit.tablespoon, count(2)),
        Entered(KitchenUnit.piece, count(0.5)),
      ]) {
        final columns = amountColumns(27, it);
        expect(columns['grams'], 27);
        expect(
          Entered.ofStored(
            columns['amount'] as num?,
            columns['unit']! as String,
          ),
          it,
        );
      }
      expect(amountColumns(27, null), {
        'amount': 27.0,
        'unit': 'g',
        'grams': 27,
      });
      expect(Entered.ofStored(27, 'g'), isNull);
      expect(Entered.ofStored(1, 'barrel'), isNull);
      expect(Entered.ofStored(null, 'piece'), isNull);
      expect(Entered.ofStored(0, 'piece'), isNull);
    },
  );

  test('as many more pieces, to the thousandth of one', () {
    KitchenCount? scaled(num of, int from, int to) =>
        count(of).scaled(from: from, to: to);
    expect(scaled(0.5, 1, 21), count(10.5));
    expect(scaled(1, 1, 21), count(21));
    expect(scaled(1, 3, 1), count(0.333));
    expect(scaled(2, 3, 1), count(0.667));
    expect(scaled(2, 7, 7), count(2));
    // Never none of it.
    expect(scaled(0.001, 999, 1), count(0.001));
    // More than anybody can type is said in grams.
    expect(scaled(99999, 1, 1), count(99999));
    expect(scaled(200, 1, 999), isNull);
    expect(
      Entered(KitchenUnit.piece, count(200)).scaled(from: 1, to: 999),
      isNull,
    );
    expect(
      Entered(KitchenUnit.piece, count(2)).scaled(from: 1, to: 3),
      Entered(KitchenUnit.piece, count(6)),
    );
  });

  test('three thirds are a whole again, and only for another number of '
      'portions', () {
    for (final (of, from, to, now) in [
      (0.333, 1, 3, 1.0),
      (0.333, 1, 21, 7.0),
      (0.667, 1, 3, 2.0),
      (1.333, 1, 3, 4.0),
      (0.333, 1, 999, 333.0),
      (0.143, 1, 7, 1.0),
      (0.125, 1, 4, 0.5),
      // Typed like that, and no fraction.
      (0.33, 1, 3, 0.99),
      (0.333, 1, 1, 0.333),
      (0.999, 3, 3, 0.999),
    ]) {
      expect(
        count(of).scaled(from: from, to: to),
        count(now),
        reason: '$of',
      );
    }
  });

  test('what was meant as grams is told from what is a lot already', () {
    bool isMeant(num now, num before, int portions) => isNewlyMeantAsGrams(
      KitchenUnit.tablespoon,
      count(now),
      now * 13.5,
      before: count(before),
      gramsBefore: before * 13.5,
      portions: portions,
    );
    expect(isMeant(22, 21, 21), isFalse);
    expect(isMeant(42, 21, 21), isFalse);
    expect(isMeant(43, 21, 21), isTrue);
    expect(isMeant(100, 2, 2), isTrue);
    expect(isMeant(22, 21, 1), isTrue);
    expect(isMeant(19, 2, 2), isFalse);
  });

  test('one of a third of a pot weighs what one weighed, not the noise of the '
      'rounding', () {
    // Stored are 0.333 pieces with a third of 80 g.
    expect(gramsOfOne(count(0.333), 26.667), 80);
    expect(gramsOfOne(count(0.333), 17.316), 52);
    expect(gramsOfOne(count(0.333), 26.673), 80.1);
    expect(gramsOfOne(count(0.167), 8.667), 52);
    expect(gramsOfOne(count(0.143), 11.429), 80);
    expect(gramsOfOne(count(0.667), 9.005), 13.5);
  });
}
