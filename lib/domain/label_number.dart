// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'typed_number.dart';

const kilojoulesPerCalorie = 4.184;

/// What somebody typed or pasted from a package into the field of a nutrient.
/// Packages also write "<0.5 g" and "1427 kJ / 341 kcal".
sealed class LabelNumber {
  const LabelNumber();

  /// Of the two numbers for the energy the one in kcal counts.
  factory LabelNumber.read(String text, {bool isEnergy = false}) {
    final typed = text.trim();
    if (typed.startsWith('<')) {
      return switch (LabelNumber.read(typed.substring(1), isEnergy: isEnergy)) {
        UsualNumber(typed: NumberTyped(:final value)) when value > 0 =>
          LessThanNumber(value),
        _ => UsualNumber(TypedNumber.read(typed)),
      };
    }
    if (!isEnergy) return UsualNumber(TypedNumber.read(typed, unit: 'g'));
    if (_twoEnergies.firstMatch(typed) case final both?) {
      return UsualNumber(
        TypedNumber.read(both[1] ?? both[2]!),
        saysCalories: true,
      );
    }
    if (_onlyKilojoules.firstMatch(typed) case final match?) {
      return switch (TypedNumber.read(match[1]!)) {
        NumberTyped(:final value) => KilojoulesTyped(
          value / kilojoulesPerCalorie,
        ),
        final other => UsualNumber(other),
      };
    }
    return UsualNumber(
      TypedNumber.read(typed, unit: 'kcal'),
      saysCalories: typed.toLowerCase().endsWith('kcal'),
    );
  }

  static const _digits = '([0-9][0-9.,\u0020\u00a0\u202f]*)';

  /// "1427 kJ / 341 kcal", the other way round, and with brackets.
  static final _twoEnergies = RegExp(
    '^(?:[0-9][^a-z]*kj[^a-z0-9]*${_digits}kcal[).]*'
    '|${_digits}kcal[^a-z0-9]*[0-9][^a-z]*kj[).]*)\$',
    caseSensitive: false,
  );
  static final _onlyKilojoules = RegExp(
    '^${_digits}kj\\.?\$',
    caseSensitive: false,
  );
}

/// A number as in any other field, or none.
final class UsualNumber extends LabelNumber {
  const UsualNumber(this.typed, {this.saysCalories = false});

  final TypedNumber typed;

  /// "kcal" stands behind it.
  final bool saysCalories;
}

/// "<0.5": how much there is nobody knows, so the user decides.
final class LessThanNumber extends LabelNumber {
  const LessThanNumber(this.limit);

  final double limit;
}

/// Only the number in kJ, which is [calories] in kcal.
final class KilojoulesTyped extends LabelNumber {
  const KilojoulesTyped(this.calories);

  final double calories;
}
