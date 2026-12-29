// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

/// What is known about one nutrient. "Unknown" and "traces" are kinds of their
/// own and never a 0 (AGENTS.md hard rule 12, docs/FOOD_DATA.md).
enum NutrientKind { exact, atLeast, traces, unknown }

class NutrientValue {
  const NutrientValue.exact(double this.amount) : kind = NutrientKind.exact;

  /// Part of it is unknown, so the true value may be higher.
  const NutrientValue.atLeast(double this.amount) : kind = NutrientKind.atLeast;

  const NutrientValue._(this.kind) : amount = null;

  static const traces = NutrientValue._(NutrientKind.traces);
  static const unknown = NutrientValue._(NutrientKind.unknown);

  final NutrientKind kind;

  /// Null for [traces] and [unknown].
  final double? amount;

  @override
  bool operator ==(Object other) =>
      other is NutrientValue && other.kind == kind && other.amount == amount;

  @override
  int get hashCode => Object.hash(kind, amount);

  @override
  String toString() => amount == null ? kind.name : '${kind.name} $amount';
}

/// The text in every `nutrients` column (docs/DATA_FORMAT.md). The keys are the
/// nutrient codes of docs/FOOD_DATA.md. Any code is kept, so a new nutrient
/// needs no migration.
String encodeNutrients(Map<String, NutrientValue> values) =>
    jsonEncode(values.map((code, value) => MapEntry(code, _toJson(value))));

/// Throws a [FormatException] if [text] is not what [encodeNutrients] writes.
/// A code that is not in the result is unknown too.
Map<String, NutrientValue> decodeNutrients(String text) {
  final json = jsonDecode(text);
  if (json is! Map<String, Object?>) {
    throw const FormatException('nutrients are not an object');
  }
  return json.map((code, value) => MapEntry(code, _fromJson(value)));
}

const _traces = 'traces';
const _atLeast = 'at_least';

Object? _toJson(NutrientValue value) {
  final amount = value.amount;
  if (amount != null && !_isAmount(amount)) {
    throw ArgumentError.value(amount, 'amount', 'not an amount');
  }
  return switch (value.kind) {
    NutrientKind.exact => amount,
    NutrientKind.atLeast => {_atLeast: amount},
    NutrientKind.traces => _traces,
    NutrientKind.unknown => null,
  };
}

NutrientValue _fromJson(Object? json) => switch (json) {
  null => NutrientValue.unknown,
  _traces => NutrientValue.traces,
  final num amount when _isAmount(amount) => NutrientValue.exact(
    amount.toDouble(),
  ),
  {_atLeast: final num amount} when _isAmount(amount) => NutrientValue.atLeast(
    amount.toDouble(),
  ),
  _ => throw const FormatException('not a nutrient value'),
};

bool _isAmount(num amount) => amount.isFinite && amount >= 0;
