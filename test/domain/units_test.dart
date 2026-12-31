// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/units.dart';

/// Conversions of step M3.8. The expected numbers are worked out by hand from
/// the exact sizes of NIST SP 811, B.8.
void main() {
  const oz = WeightUnit.ounce;
  const lb = WeightUnit.pound;
  const us = Units.us;
  KitchenCount count(num it) => KitchenCount.of(it)!;

  group('ounces and pounds', () {
    test('are stored as grams, to a thousandth', () {
      expect(oz.gramsOf(8), 226.796);
      expect(lb.gramsOf(1), 453.592);
      expect(oz.gramsOf(16), lb.gramsOf(1));
      expect(oz.gramsOf(20), lb.gramsOf(1.25));
    });

    test('that were typed come back the same, up to three decimals', () {
      for (var i = 1; i <= 200000; i++) {
        final value = i / 1000;
        if (oz.of(oz.gramsOf(value)) != value ||
            oz.inField(oz.gramsOf(value)) != value ||
            lb.of(lb.gramsOf(value)) != value) {
          fail('$value');
        }
      }
      for (var i = 1; i <= 500000; i += 7) {
        expect(oz.inField(oz.gramsOf(i / 100)), i / 100);
      }
    });

    test('grams that were nobody’s ounces are only rounded for the eye', () {
      expect(oz.inField(160), 5.6);
      expect(oz.inField(400), 14.1);
      expect(oz.inField(12.75), 0.45);
      expect(lb.inField(1000), 2.2);
      // Never a 0 for what is more.
      expect(oz.inField(0.1), 0.004);
      expect(lb.inField(1), 0.002);
      expect(oz.inField(0), 0);
    });

    test('a text has pounds from 1 lb on', () {
      for (final (grams, pounds, ounces) in [
        (12.0, 0, 0.42),
        (28.0, 0, 0.99),
        // Not "1.00".
        (28.3, 0, 1.0),
        (160.0, 0, 5.6),
        (400.0, 0, 14.1),
        (452.0, 0, 15.9),
        // Not "16 oz".
        (453.0, 1, 0.0),
        (453.592, 1, 0.0),
        (566.990, 1, 4.0),
        (1000.0, 2, 3.3),
        // Not "1 lb 16 oz".
        (907.0, 2, 0.0),
        (0.1, 0, 0.0),
        (0.0, 0, 0.0),
      ]) {
        expect(poundsAndOunces(grams), (
          pounds: pounds,
          ounces: ounces,
        ), reason: '$grams g');
      }
    });
  });

  group('the buttons', () {
    /// All values from the first one up to [most].
    List<double> up(WeightUnit unit, double most) {
      final all = <double>[];
      var grams = unit.more(0);
      while (unit.of(grams) <= most) {
        all.add(unit.of(grams));
        final next = unit.more(grams);
        expect(next, greaterThan(grams));
        grams = next;
      }
      return all;
    }

    test('go in tenths, halves and whole ounces', () {
      final all = up(oz, 3600);
      expect(all, [
        for (var i = 1; i < 10; i++) i / 10,
        for (var i = 2; i < 32; i++) i / 2,
        for (var i = 16; i <= 3600; i++) i,
      ]);
    });

    test('go in quarters of a pound', () {
      expect(up(lb, 220), [for (var i = 1; i <= 880; i++) i / 4]);
    });

    test('go down the same way, without drift and never to 0', () {
      for (final (unit, most) in [(oz, 3600.0), (lb, 220.0)]) {
        final all = up(unit, most);
        var grams = unit.gramsOf(all.last);
        for (final value in all.reversed.skip(1)) {
          grams = unit.less(grams);
          expect(grams, unit.gramsOf(value));
          expect(unit.of(grams), value);
        }
        expect(unit.less(grams), grams);
      }
    });

    test('lead from any other number to the next round one', () {
      expect(oz.of(oz.more(160)), 6);
      expect(oz.of(oz.less(160)), 5.5);
      expect(oz.of(oz.less(oz.gramsOf(1))), 0.9);
      expect(oz.of(oz.less(oz.gramsOf(16))), 15.5);
      expect(oz.of(oz.more(oz.gramsOf(0.95))), 1);
      expect(oz.less(oz.gramsOf(0.05)), oz.gramsOf(0.05));
    });

    test('always change the number that stands there', () {
      for (final unit in [oz, lb]) {
        for (var i = 1; i <= 20000; i++) {
          final grams = i / 4;
          final now = unit.inField(grams);
          final more = unit.inField(unit.more(grams));
          final less = unit.less(grams);
          expect(more, greaterThan(now), reason: '$grams g');
          if (less != grams) {
            expect(unit.inField(less), lessThan(now), reason: '$grams g');
          }
        }
      }
      expect(oz.of(oz.more(170)), 6.5);
      expect(oz.of(oz.less(170)), 5.5);
    });

    test('for more at once add exactly that', () {
      var grams = 0.0;
      for (var i = 1; i <= 1000; i++) {
        grams = oz.plus(grams, 1);
        expect(oz.of(grams), i);
      }
      expect(lb.of(lb.plus(lb.gramsOf(1.5), 0.25)), 1.75);
      expect(oz.plus(160, 1), 188.35);
    });

    test('in grams are what they were', () {
      const gram = WeightUnit.gram;
      expect(gram.more(100), 110);
      expect(gram.less(100), 95);
      expect(gram.plus(0.1, 0.2), 0.3);
      expect(gram.gramsOf(33.3333), 33.3333);
      expect(gram.inField(33.3333), 33.3333);
    });
  });

  test('what stands there for the whole means the whole', () {
    expect(oz.partOf(4000, oz.gramsOf(141.1)), 4000);
    expect(oz.partOf(3998, oz.gramsOf(141)), 3998);
    expect(oz.partOf(4000, oz.gramsOf(141.2)), greaterThan(4000));
    expect(oz.partOf(4000, oz.gramsOf(141)), oz.gramsOf(141));
    // Typed in grams, before the units were switched.
    expect(oz.partOf(4000, 3999), 3999);
    // The plate is stored, and only the pot is typed again.
    expect(oz.partOf(oz.gramsOf(141), 3998), oz.gramsOf(141));
    expect(WeightUnit.gram.partOf(4000, 4000.1), 4000.1);
  });

  group('US cups and spoons', () {
    test('weigh no more than the store takes', () {
      for (final units in Units.values) {
        for (final unit in KitchenUnit.values) {
          final most = units.mostGramsOfOne(unit);
          expect(units.metricGramsOfOne(unit, most), mostUnitGrams);
        }
      }
    });

    test('weigh less than the app’s', () {
      expect(us.gramsOfOne(KitchenUnit.cup, 195), 184.539);
      expect(us.gramsOfOne(KitchenUnit.tablespoon, 13.5), 13.308);
      expect(us.gramsOfOne(KitchenUnit.teaspoon, 5), 4.929);
      expect(us.gramsOfOne(KitchenUnit.piece, 80), 80);
    });

    test('a weight that was typed for one comes back the same', () {
      for (final unit in KitchenUnit.values) {
        for (var i = 1; i <= 60000; i += 7) {
          final grams = i / 100;
          expect(us.gramsOfOne(unit, us.metricGramsOfOne(unit, grams)), grams);
        }
      }
    });

    test('are stored as a part of the app’s', () {
      expect(us.storedCount(KitchenUnit.cup, KitchenCount.one).number, 0.946);
      expect(
        us.storedCount(KitchenUnit.tablespoon, KitchenCount.one).number,
        0.986,
      );
      expect(us.storedCount(KitchenUnit.can, KitchenCount.one).number, 1);
      expect(us.shownCount(KitchenUnit.cup, count(2)).number, 2.113);
    });

    test('come back as they were typed, with quarters, thirds and up to two '
        'decimals', () {
      for (final unit in [
        KitchenUnit.cup,
        KitchenUnit.tablespoon,
        KitchenUnit.teaspoon,
      ]) {
        for (final it in [
          for (var i = 1; i <= 12000; i++) i / 100,
          for (var i = 0; i < 100; i++) ...[i + 0.333, i + 0.667],
          for (var i = 1000; i <= 90000; i += 13) i,
        ]) {
          final stored = us.storedCount(unit, count(it));
          expect(us.shownCount(unit, stored), count(it), reason: '$it $unit');
        }
      }
    });

    test('do not get past what a field takes', () {
      const most = KitchenCount.whole(KitchenCount.most);
      expect(us.shownCount(KitchenUnit.cup, most), most);
      expect(us.storedCount(KitchenUnit.cup, count(0.001)).number, 0.001);
    });

    test('stay whole ones when a recipe is scaled', () {
      for (final unit in [KitchenUnit.cup, KitchenUnit.tablespoon]) {
        for (final cups in [0.25, 0.333, 0.75, 1, 1.2, 1.5, 3, 8, 17]) {
          final one = Entered(unit, us.storedCount(unit, count(cups)));
          for (final to in [2, 3, 21]) {
            final many = one.scaled(from: 1, to: to, units: us)!;
            expect(
              us.shownCount(unit, many.count),
              count(cups).scaled(from: 1, to: to),
              reason: '$cups * $to',
            );
          }
        }
      }
    });

    test('the app’s own cups scale as before', () {
      for (final (cups, to, all) in [
        (0.333, 3, 1.0),
        (0.143, 7, 1.0),
        (1.667, 3, 5.0),
        (0.071, 14, 1.0),
        (2.125, 8, 17.0),
        (0.739, 23, 17.0),
      ]) {
        expect(
          Entered(
            KitchenUnit.cup,
            count(cups),
          ).scaled(from: 1, to: to)!.count.number,
          all,
        );
      }
    });

    test('are told from others by their grams', () {
      bool isUs(num stored, double grams) =>
          Units.isUsAmount(KitchenUnit.cup, count(stored), grams, ofOne: 195);
      expect(isUs(0.946, 184.539), isTrue);
      expect(isUs(1.893, 369.078), isTrue);
      expect(isUs(0.946, 184.47), isFalse);
      expect(isUs(1, 195), isFalse);
    });
  });

  test('metric units convert nothing', () {
    for (final unit in KitchenUnit.values) {
      expect(Units.metric.gramsOfOne(unit, 12.3456), 12.3456);
      expect(Units.metric.metricGramsOfOne(unit, 12.3456), 12.3456);
      expect(Units.metric.shownCount(unit, count(0.946)).number, 0.946);
      expect(Units.metric.storedCount(unit, count(0.946)).number, 0.946);
    }
    expect(Units.metric.weight, WeightUnit.gram);
    expect(Units.standard, Units.metric);
  });

  group('a body', () {
    test('143 lb are 64.9 kg, 5 ft 6 in are 167.6 cm', () {
      expect(kilogramsOfPounds(143), 64.864);
      expect(centimetresOfFeet(5, 6), 167.64);
    });

    test('pounds come back as they were typed', () {
      for (var i = 2000; i <= 100000; i++) {
        final pounds = i / 100;
        if (poundsOfKilograms(kilogramsOfPounds(pounds)) != pounds) {
          fail('$pounds');
        }
      }
      expect(poundsOfKilograms(70), 154.3);
    });

    test('feet and inches come back, also with half an inch', () {
      for (var half = 2 * 36; half < 2 * 100; half++) {
        final (feet, inches) = (half ~/ 24, half % 24 / 2);
        expect(feetOfCentimetres(centimetresOfFeet(feet, inches)), (
          feet: feet,
          inches: inches,
        ));
      }
    });

    test(
      'inches come back with one decimal, and no centimetre looks like it',
      () {
        for (var i = 36 * 10; i < 100 * 10; i++) {
          final (feet, inches) = (i ~/ 120, i % 120 / 10);
          expect(feetOfCentimetres(centimetresOfFeet(feet, inches)), (
            feet: feet,
            inches: inches,
          ));
        }
        for (var cm = 130; cm <= 230; cm++) {
          expect(feetOfCentimetres(cm.toDouble()).inches % 1, 0);
        }
      },
    );

    test('a limit is a whole number that is taken itself', () {
      for (var i = 300; i <= 3000; i++) {
        final kilograms = i / 10 + 0.0123;
        for (final units in Units.values) {
          final from = units.bodyWeightFrom(kilograms);
          final to = units.bodyWeightUpTo(kilograms);
          expect(
            units.kilogramsOf(from.toDouble()),
            greaterThanOrEqualTo(kilograms),
          );
          expect(
            units.kilogramsOf(to.toDouble()),
            lessThanOrEqualTo(kilograms),
          );
          expect(from - to, inInclusiveRange(1, 2));
        }
      }
      expect(us.bodyWeightFrom(30), 67);
      expect(us.bodyWeightUpTo(300), 661);
      expect(Units.metric.bodyWeightFrom(30), 30);
      expect(Units.metric.bodyWeightUpTo(300), 300);
      expect(feetOfCentimetres(heightFrom(130)), (feet: 4, inches: 4.0));
      expect(feetOfCentimetres(heightUpTo(230)), (feet: 7, inches: 6.0));
    });

    test('kilograms stay as they are', () {
      expect(Units.metric.bodyWeight(64.987), 64.987);
      expect(Units.metric.kilogramsOf(64.987), 64.987);
      expect(us.bodyWeight(us.kilogramsOf(143)), 143);
    });

    test('a height in centimetres shows whole inches, and never 12', () {
      expect(feetOfCentimetres(170), (feet: 5, inches: 7.0));
      expect(feetOfCentimetres(182.5), (feet: 6, inches: 0.0));
    });
  });
}
