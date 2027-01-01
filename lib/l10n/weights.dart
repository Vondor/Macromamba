// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../domain/kitchen_unit.dart';
import '../domain/units.dart';
import 'generated/app_texts.dart';
import 'numbers.dart';

/// Gives every page the texts of its language together with the units that
/// somebody has chosen (D-052). So no page has to pass them on, and none can
/// forget to: whatever writes a weight asks [Weights.units].
class TextsInUnits extends LocalizationsDelegate<AppTexts> {
  const TextsInUnits(this.units);

  final Units units;

  @override
  bool isSupported(Locale locale) => AppTexts.delegate.isSupported(locale);

  @override
  Future<AppTexts> load(Locale locale) =>
      SynchronousFuture(textsIn(locale, units));

  @override
  bool shouldReload(TextsInUnits old) => old.units != units;
}

/// The texts of a language with [units], also without a page.
AppTexts textsIn(Locale locale, Units units) {
  final texts = lookupAppTexts(locale);
  _units[texts] = units;
  return texts;
}

final _units = Expando<Units>();

/// [text] as a screen reader has to say it, or null if it can read it as it is.
/// Also where there are no texts, as in some tests.
String? spokenIn(BuildContext context, String text) =>
    Localizations.of<AppTexts>(context, AppTexts)?.spoken(text);

/// Everything that is written otherwise in US units. Nutrients and "per 100 g"
/// stay as they are.
extension Weights on AppTexts {
  /// [Units.standard] for texts that nobody has given any.
  Units get units => _units[this] ?? Units.standard;

  bool get _isUs => units == Units.us;

  /// Such as "0.42 oz", "14.1 oz" or "1 lb 4 oz".
  String usWeight(double grams) {
    final (pounds: whole, ounces: rest) = poundsAndOunces(grams);
    if (whole == 0 && rest == 0 && grams > 0) {
      return lessThan(ounces(shortNumber(0.01)).replaceAll(' ', '\u00a0'));
    }
    return [
      if (whole > 0) pounds(number(whole)),
      if (whole == 0 || rest > 0) ounces(shortNumber(rest)),
    ].join(' ');
  }

  /// The [grams] of 1 piece, spoon or cup, as the store has them, for the size
  /// that these have in the chosen units.
  String weightOfOne(KitchenUnit unit, double grams) =>
      enteredGrams(units.gramsOfOne(unit, grams));

  /// Such as "143 lb": the weight of a body in US units.
  String usBodyWeight(double kilograms) =>
      pounds(shortNumber((poundsOfKilograms(kilograms) * 10).round() / 10));

  /// Such as "5 ft 6 in": a height in US units.
  String usHeight(double centimetres) {
    final it = feetOfCentimetres(centimetres);
    return feetAndInches(number(it.feet), shortNumber(it.inches));
  }

  /// [text] with "100 g (3.5 oz)" in it. Values stay for 100 g, as the source
  /// and packages have them, so that foods can be compared.
  String withOunces(String text) {
    // The last one: "100 g protein per 100 g".
    final at = _isUs ? text.lastIndexOf('100 g') : -1;
    return at < 0
        ? text
        : text.replaceFirst(
            '100 g',
            '100\u00a0g (${_joined(usWeight(100))})',
            at,
          );
  }

  static String _joined(String text) => text.replaceAll(' ', '\u00a0');

  /// What stands behind a number in a field.
  String weightSign(WeightUnit unit) => switch (unit) {
    WeightUnit.gram => 'g',
    WeightUnit.ounce => 'oz',
    WeightUnit.pound => 'lb',
  };

  /// What a button for [value] more says: "1 oz".
  String weightIn(WeightUnit unit, double value) => switch (unit) {
    WeightUnit.gram => grams(shortNumber(value)),
    WeightUnit.ounce => ounces(shortNumber(value)),
    WeightUnit.pound => pounds(shortNumber(value)),
  };

  /// [grams] as they stand in a field, in the chosen units.
  String fieldWeight(double grams) => fieldNumber(units.weight.inField(grams));

  /// Above a field.
  String inWeight(WeightUnit unit) => switch (unit) {
    WeightUnit.gram => inGrams,
    WeightUnit.ounce => inOunces,
    WeightUnit.pound => inPounds,
  };

  /// To choose it instead of pieces or spoons.
  String chooseWeight(WeightUnit unit) => switch (unit) {
    WeightUnit.gram => chooseGrams,
    WeightUnit.ounce => chooseOunces,
    WeightUnit.pound => choosePounds,
  };

  String get missingWeight => _isUs ? weightMissing : gramsMissing;
  String get tooLittleWeight => _isUs ? tooLittle : gramsTooLittle;
  String get unclearWeight => _isUs ? checkNumbers : gramsUnclear;
  String get finishedWeightField => _isUs ? weightInOunces : weightInGrams;
  String get potWeightField => _isUs ? potWeighsOunces : potWeighs;
  String get aboutUnitWeights => _isUs ? unitWeightsTextUs : unitWeightsText;
  String get aboutSpoons => _isUs ? usSpoonsAreLevel : spoonsAreLevel;
  String get unreadWeights => _isUs ? ownWeightsUnreadUs : ownWeightsUnread;
  String get aboutGym => _isUs ? gymTextUs : gymText;

  /// Above the field for what 1 of a [unit] weighs.
  String weightFieldOf(KitchenUnit unit) =>
      weightOfUnit(counted(KitchenCount.one, unit))
          .replaceFirst(RegExp(r'g$'), weightSign(units.weight));

  /// What a spoon or a cup is.
  String? kitchenSize(KitchenUnit unit) => switch ((unit, _isUs)) {
    (KitchenUnit.teaspoon, false) => levelSpoon('5'),
    (KitchenUnit.tablespoon, false) => levelSpoon('15'),
    (KitchenUnit.cup, false) => cupHolds('250'),
    (KitchenUnit.teaspoon, true) => levelUsTeaspoon(shortNumber(4.9)),
    (KitchenUnit.tablespoon, true) => levelUsTablespoon(shortNumber(14.8)),
    (KitchenUnit.cup, true) => usCupHolds('237'),
    _ => null,
  };

  /// What a screen reader says instead of [text]: it would spell "oz" and "lb",
  /// and read "in" as a word. Null if it can read it as it is.
  String? spoken(String text) {
    if (!_isUs) return null;
    final said = text
        .replaceAllMapped(_height, (it) {
          final (feet, inches) = (_read(it[1]!), _read(it[2]!));
          return '${spokenFeet(feet, it[1]!)} '
              '${spokenInches(inches, it[2]!)}';
        })
        .replaceAllMapped(_weight, (it) {
          final say = it[2] == 'oz' ? spokenOunces : spokenPounds;
          return say(_read(it[1]!), it[1]!);
        })
        // Behind the name of a field.
        .replaceAll(RegExp(r'\boz\b'), chooseOunces)
        .replaceAll(RegExp(r'\blb\b'), choosePounds);
    return said == text ? null : said;
  }

  static const _digits = r'(\d+(?:[.,\u00a0\u202f]\d+)*)[ \u00a0]';
  static final _height = RegExp('${_digits}ft[ \u00a0]${_digits}in\\b');
  static final _weight = RegExp('$_digits(oz|lb)\\b');

  num _read(String number) {
    final mark = shortNumber(0.5)[1];
    return num.parse(
      number.replaceAll(RegExp('[^0-9$mark]'), '').replaceFirst(mark, '.'),
    );
  }
}
