// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'grams.dart';
import 'kitchen_unit.dart';

/// In which units somebody reads and types amounts of food (D-052). What is
/// stored is always metric: only what is shown and typed goes through here.
/// The names are what is stored (docs/DATA_FORMAT.md), so they stay.
enum Units {
  metric,

  /// Those of the USA, never the British ones: a cup, a spoon or a fluid ounce
  /// has another size there.
  us;

  /// What counts without a choice. The language of the phone changes nothing.
  static const standard = metric;

  /// In which fields take a weight, unless somebody chooses pounds.
  WeightUnit get weight => this == us ? WeightUnit.ounce : WeightUnit.gram;

  /// The weight of a body in kilograms or pounds. A typed number comes back.
  double bodyWeight(double kilograms) =>
      this == us ? poundsOfKilograms(kilograms) : kilograms;

  /// The other way round, for the store.
  double kilogramsOf(double bodyWeight) =>
      this == us ? kilogramsOfPounds(bodyWeight) : bodyWeight;

  /// [kilograms] that somebody typed beside [todayKg], today's weight. What a
  /// page shows for today is today's: 70.3 kg show as 155 lb, which are 70.307
  /// kg, and nobody can see that this would be more. These 70.307 kg still
  /// count as today's after a change to kilograms, where nothing is rounded.
  double orToday(double kilograms, double todayKg) {
    final shown = bodyWeight(todayKg);
    return bodyWeight(kilograms) == shown ||
            kilograms > todayKg && kilograms <= kilogramsOf(shown) ||
            todayKg.isFinite &&
                kilograms == us.kilogramsOf(us.bodyWeight(todayKg))
        ? todayKg
        : kilograms;
  }

  /// The least whole number that is no less than [kilograms]. Rounded to the
  /// nearest, a limit would often be refused itself.
  int bodyWeightFrom(double kilograms) {
    final least = (_exactBodyWeight(kilograms) - _tiny).ceil();
    return kilogramsOf(least.toDouble()) < kilograms - _tiny
        ? least + 1
        : least;
  }

  /// The largest whole number that is no more than [kilograms].
  int bodyWeightUpTo(double kilograms) {
    final most = (_exactBodyWeight(kilograms) + _tiny).floor();
    return kilogramsOf(most.toDouble()) > kilograms + _tiny ? most - 1 : most;
  }

  double _exactBodyWeight(double kilograms) =>
      this == us ? kilograms * 1000 / WeightUnit.pound._grams : kilograms;

  static const _tiny = 1e-9;

  /// How many of the app's own cups or spoons one of a [unit] is.
  double _size(KitchenUnit unit) => this == metric
      ? 1
      : switch (unit) {
          KitchenUnit.cup => _millilitresOfUsCup / 250,
          KitchenUnit.tablespoon => _millilitresOfUsCup / 16 / 15,
          KitchenUnit.teaspoon => _millilitresOfUsCup / 48 / 5,
          _ => 1,
        };

  /// Whether one of a [unit] is as large as in the store.
  bool hasSameSize(KitchenUnit unit) => _size(unit) == 1;

  /// What one of a [unit] weighs if the store says [metricGrams].
  double gramsOfOne(KitchenUnit unit, double metricGrams) => hasSameSize(unit)
      ? metricGrams
      : _toThousandths(metricGrams * _size(unit));

  /// The other way round, for the store.
  double metricGramsOfOne(KitchenUnit unit, double grams) =>
      hasSameSize(unit) ? grams : _toThousandths(grams / _size(unit));

  /// The number for the store of [count] of a [unit]: a US cup is 0.946 of the
  /// app's. The grams beside it are worked out from the exact size, not from
  /// this rounded number, and only they are calculated with.
  KitchenCount storedCount(KitchenUnit unit, KitchenCount count) =>
      hasSameSize(unit) ? count : _count(count.thousandths * _size(unit));

  /// How many of a [unit] the [stored] number is. Of all that would be stored
  /// like this, the plainest: 0.946 is 1 US cup.
  KitchenCount shownCount(KitchenUnit unit, KitchenCount stored) {
    if (hasSameSize(unit)) return stored;
    final exact = stored.thousandths / _size(unit);
    for (final near in _plain(exact)) {
      if (storedCount(unit, near) == stored) return near;
    }
    return _count(exact);
  }

  /// So much can one of a [unit] weigh in a field, so that the store takes it.
  double mostGramsOfOne(KitchenUnit unit) => gramsOfOne(unit, mostUnitGrams);

  /// How many of a [unit] somebody most likely put in, if not of the app's own
  /// ones that are [stored]: 7.571 are 8 US cups. Null if it is no plain number
  /// of these, or one of the others.
  KitchenCount? _putIn(KitchenUnit unit, KitchenCount stored) {
    if (hasSameSize(unit) || stored.thousandths % 250 == 0) return null;
    final count = shownCount(unit, stored);
    final part = count.thousandths % 1000;
    final isPlain =
        part % 250 == 0 || part % 100 == 0 || part == 333 || part == 667;
    return isPlain ? count : null;
  }

  /// [stored] for the store, for [to] portions if it is for [from]. 8 US cups
  /// are 16 for twice as many, which the rounded numbers in the store don't
  /// say. Null if that is more than can be entered.
  KitchenCount? scaledCount(
    KitchenUnit unit,
    KitchenCount stored, {
    required int from,
    required int to,
  }) => switch (_putIn(unit, stored)) {
    null => stored.scaled(from: from, to: to),
    final count => switch (count.scaled(from: from, to: to)) {
      final many? => storedCount(unit, many),
      null => null,
    },
  };

  /// Whether [grams] are [stored] of a [unit] of which one weighs [ofOne] in
  /// the store, put in as US ones.
  static bool isUsAmount(
    KitchenUnit unit,
    KitchenCount stored,
    double grams, {
    required double ofOne,
  }) =>
      !us.hasSameSize(unit) &&
      gramsOfCount(us.shownCount(unit, stored), us.gramsOfOne(unit, ofOne)) ==
          grams;

  static Iterable<KitchenCount> _plain(double thousandths) sync* {
    for (final step in const [250, 100, 10]) {
      final near = (thousandths / step).round() * step;
      if (near > 0) yield _count(near.toDouble());
      if (step != 250) continue;
      for (final third in const [333, 667]) {
        final near = ((thousandths - third) / 1000).round() * 1000 + third;
        if (near > 0) yield _count(near.toDouble());
      }
    }
  }

  static KitchenCount _count(double thousandths) => KitchenCount.of(
    thousandths.round().clamp(1, KitchenCount.most * 1000) / 1000,
  )!;
}

/// A US cup is 8 US fluid ounces of 29.5735295625 ml each (exact: a gallon is
/// 231 cubic inches of 16.387064 ml; NIST SP 811, B.8), 16 tablespoons or 48
/// teaspoons.
const _millilitresOfUsCup = 236.5882365;

/// In what a weight stands in a field. The factors are the exact ones of NIST
/// SP 811, B.8 (pound and ounce, avoirdupois).
enum WeightUnit {
  gram(1),
  ounce(28.349523125),
  pound(453.59237);

  const WeightUnit(this._grams);

  final double _grams;

  /// [value] of them for the store, to a thousandth of a gram.
  double gramsOf(double value) =>
      this == gram ? value : _toThousandths(value * _grams);

  /// How many of them [grams] are. If somebody has typed a number with up to
  /// three decimals, exactly that number again.
  double of(double grams) => _typed(grams) ?? grams / _grams;

  double? _typed(double grams) {
    if (this == gram) return grams;
    for (final ten in const [1, 10, 100, 1000]) {
      final value = (grams / _grams * ten).round() / ten;
      if (value > 0 && gramsOf(value) == _toThousandths(grams)) return value;
    }
    return null;
  }

  /// The same for a field: what is not a typed number is rounded there, only
  /// for the eye, and never to 0.
  double inField(double grams) {
    if (_typed(grams) case final typed?) return typed;
    final value = grams / _grams;
    final rounded = _rounded(value, this == pound || value < 1 ? 100 : 10);
    return rounded > 0 || value == 0
        ? rounded
        : double.parse(value.toStringAsPrecision(1));
  }

  /// [grams] of a [whole], or all of it if that is what stands there: 4,000 g
  /// show as 141.1 oz, and whoever types that means no tenth of a gram more.
  double partOf(double whole, double grams) {
    if (this == gram || inField(grams) != inField(whole)) return grams;
    bool isTyped(double it) => _typed(it) != null;
    return isTyped(grams) || grams > whole && isTyped(whole) ? whole : grams;
  }

  /// One step up from what stands there for [grams], for a button. In ounces by tenths below 1, by
  /// halves below 1 lb and then by whole ones, in pounds by quarters. Each step
  /// ends on such a number.
  double more(double grams) {
    if (this == gram) return moreGrams(grams);
    final hundredths = inField(grams) * 100;
    final step = _step(hundredths + _noise);
    return gramsOf(((hundredths / step + _noise).floor() + 1) * step / 100);
  }

  /// One step down from [grams], never to 0.
  double less(double grams) {
    if (this == gram) return lessGrams(grams);
    final hundredths = inField(grams) * 100;
    final step = _step(hundredths - _noise);
    final less = ((hundredths / step - _noise).ceil() - 1) * step;
    return less > 0 ? gramsOf(less / 100) : grams;
  }

  /// [grams] and [value] more of them, without drift.
  double plus(double grams, double value) =>
      this == gram ? sumOfGrams([grams, value]) : gramsOf(of(grams) + value);

  /// In hundredths.
  int _step(double hundredths) => this == pound
      ? 25
      : hundredths < 100
      ? 10
      : hundredths < 1600
      ? 50
      : 100;

  static const _noise = 1e-9;
}

/// [grams] as they stand in a text: "1 lb 4 oz". Ounces with two decimals below
/// 1 and one from there on; from 1 lb on the pounds stand before them. Both are
/// 0 if it is less than a hundredth of an ounce.
({int pounds, double ounces}) poundsAndOunces(double grams) {
  final all = WeightUnit.ounce.of(grams);
  final small = _rounded(all, 100);
  if (small < 1) return (pounds: 0, ounces: small);
  final tenths = (all * 10).round();
  return (pounds: tenths ~/ 160, ounces: tenths % 160 / 10);
}

/// The weight of a body, stored in kilograms, to a gram. A typed number of
/// pounds with up to two decimals comes back the same with
/// [poundsOfKilograms].
double kilogramsOfPounds(double pounds) =>
    WeightUnit.pound.gramsOf(pounds).round() / 1000;

/// To a tenth, unless it was typed with two decimals. A page that only shows it
/// rounds it further.
double poundsOfKilograms(double kilograms) {
  final pounds = kilograms * 1000 / WeightUnit.pound._grams;
  for (final ten in const [1, 10, 100]) {
    final near = _rounded(pounds, ten);
    if (kilogramsOfPounds(near) == _toThousandths(kilograms)) return near;
  }
  return _rounded(pounds, 10);
}

/// The height of a body, stored in centimetres. 1 inch is 2.54 cm, a foot 12
/// inches, both exact (NIST SP 811, B.8).
double centimetresOfFeet(int feet, double inches) =>
    _toThousandths((feet * 12 + inches) * 2.54);

/// To a whole inch, unless a number with one decimal was typed. Never
/// "5 ft 12 in".
({int feet, double inches}) feetOfCentimetres(double centimetres) {
  final exact = centimetres / 2.54;
  final all = const [2, 10]
      .map((parts) => _rounded(exact, parts))
      .firstWhere(
        (it) => _toThousandths(it * 2.54) == _toThousandths(centimetres),
        orElse: exact.roundToDouble,
      );
  final feet = all ~/ 12;
  return (feet: feet, inches: _rounded(all - feet * 12, 10));
}

/// The least height in whole inches that is no less than [centimetres], for a
/// limit.
double heightFrom(double centimetres) =>
    (centimetres / 2.54 - 1e-9).ceil() * 2.54;

/// The largest one that is no more.
double heightUpTo(double centimetres) =>
    (centimetres / 2.54 + 1e-9).floor() * 2.54;

double _rounded(double value, int parts) => (value * parts).round() / parts;

double _toThousandths(double value) => _rounded(value, 1000);
