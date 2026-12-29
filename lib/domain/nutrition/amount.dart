// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// How much of one nutrient there is, and how much of that is known.
///
/// There is no way to read a plain number without looking at the case first,
/// so a missing value cannot turn into a 0 by accident (AGENTS.md §3.1, 12).
/// The unit belongs to the nutrient, not to the amount.
///
/// A number that cannot be an amount (negative, NaN, infinite) becomes
/// [UnknownAmount]: it is a broken value, not a 0, and must not crash a meal.
sealed class Amount {
  const Amount();

  /// The exact value, also a true 0.
  factory Amount.known(double value) =>
      _isAmount(value) ? KnownAmount._(value + 0.0) : const UnknownAmount();

  /// At least [value]; how much is missing is not known. Sums get this when a
  /// part is unknown, and some foods have it from their source
  /// (docs/FOOD_DATA.md, "Totals that hide a gap").
  factory Amount.atLeast(double value) =>
      _isAmount(value) ? AtLeastAmount._(value + 0.0) : const UnknownAmount();

  /// More than zero, but too little to measure.
  const factory Amount.traces() = TracesAmount;

  /// No value.
  const factory Amount.unknown() = UnknownAmount;

  /// Adds up [parts].
  ///
  /// - All unknown: unknown. The sum of nothing is unknown too, because no
  ///   part has a value; an empty meal therefore shows no silent 0.
  /// - Some unknown or "at least": at least the known part. That part can be
  ///   0, for example a food with a true 0 beside an unknown one.
  /// - Traces add nothing. They stay visible only while the rest is 0.
  static Amount sum(Iterable<Amount> parts) {
    var known = 0.0;
    var hasValue = false;
    var hasGap = false;
    var hasTraces = false;
    for (final part in parts) {
      switch (part) {
        case KnownAmount(:final value):
          known += value;
          hasValue = true;
        case AtLeastAmount(:final value):
          known += value;
          hasValue = true;
          hasGap = true;
        case TracesAmount():
          hasTraces = true;
          hasValue = true;
        case UnknownAmount():
          hasGap = true;
      }
    }
    if (!hasValue) return const UnknownAmount();
    if (hasGap) return Amount.atLeast(known);
    if (hasTraces && known == 0) return const TracesAmount();
    return Amount.known(known);
  }

  /// This amount times [numerator] / [denominator].
  ///
  /// Only the number changes, never the case: 0 g of a food with an unknown
  /// value stays unknown, which is careful but never wrong. If the fraction
  /// has no meaning (a denominator of 0, anything negative or not finite), the
  /// result is unknown.
  Amount scaled(num numerator, [num denominator = 1]) {
    final n = numerator.toDouble();
    final d = denominator.toDouble();
    if (!_isAmount(n) || !_isAmount(d) || d == 0) return const UnknownAmount();
    return switch (this) {
      // Multiplied first: 500 g of 2.4 per 100 g is exactly 12 this way.
      KnownAmount(:final value) => Amount.known(value * n / d),
      AtLeastAmount(:final value) => Amount.atLeast(value * n / d),
      TracesAmount() || UnknownAmount() => this,
    };
  }

  static bool _isAmount(double value) => value.isFinite && value >= 0;
}

final class KnownAmount extends Amount {
  const KnownAmount._(this.value);

  final double value;

  @override
  bool operator ==(Object other) =>
      other is KnownAmount && other.value == value;

  @override
  int get hashCode => Object.hash(KnownAmount, value);

  @override
  String toString() => 'known($value)';
}

final class AtLeastAmount extends Amount {
  const AtLeastAmount._(this.value);

  /// The known part, not rounded.
  final double value;

  @override
  bool operator ==(Object other) =>
      other is AtLeastAmount && other.value == value;

  @override
  int get hashCode => Object.hash(AtLeastAmount, value);

  @override
  String toString() => 'atLeast($value)';
}

final class TracesAmount extends Amount {
  const TracesAmount();

  @override
  bool operator ==(Object other) => other is TracesAmount;

  @override
  int get hashCode => (TracesAmount).hashCode;

  @override
  String toString() => 'traces';
}

final class UnknownAmount extends Amount {
  const UnknownAmount();

  @override
  bool operator ==(Object other) => other is UnknownAmount;

  @override
  int get hashCode => (UnknownAmount).hashCode;

  @override
  String toString() => 'unknown';
}
