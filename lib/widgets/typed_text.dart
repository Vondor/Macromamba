// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/typed_number.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';

/// What stands in a field, for a page that takes the field away and brings it
/// back as it was, also if that is no number. A field for a weight shows and
/// takes it in the chosen unit, but says it to the page in grams, so that no
/// page has to convert anything (D-052).
final class TypedText {
  /// Null as long as nobody has typed.
  String? text;

  /// What the app itself has last put there, and the exact value of it: 160 g
  /// stand there as 5.6 oz, and stay 160 g as long as nobody types.
  String? _written;
  double? _writtenValue;

  /// The value of [text], in grams if it is a weight. Null if it has none.
  double? _value;

  /// In which the [text] is, null if it is no weight.
  WeightUnit? _unit;

  /// Puts [text] there for the user.
  void write(String text) {
    this.text = _written = text;
    _writtenValue = null;
  }

  /// Puts a weight there for the user, in the unit that the field has then.
  void putGrams(double grams) {
    text = '';
    _value = grams;
    _unit = null;
  }

  /// Takes away what was typed.
  void forget() => text = null;

  /// What a field for a number has to show, which begins with [initial].
  String show(double? initial, String Function(double value) format) =>
      text ?? _begin(initial, format);

  /// The same for a weight in [unit]. What was typed in another one is
  /// converted; what can't be read stays as it is.
  String showWeight(AppTexts texts, WeightUnit unit, double? initialGrams) {
    String format(double grams) => texts.fieldNumber(unit.inField(grams));
    final isSame = _unit == unit;
    _unit = unit;
    final typed = text;
    if (typed == null) return _begin(initialGrams, format);
    if (isSame || _value == null) return typed;
    return text = _begin(_value, format);
  }

  String _begin(double? value, String Function(double value) format) {
    _writtenValue = _value = value;
    return _written = value == null ? '' : format(value);
  }

  /// After a button of the field: [text] stands for [value].
  void writeValue(String text, double value) {
    this.text = _written = text;
    _writtenValue = value;
  }

  /// What the user has made of it.
  void type(String text, TypedNumber read) {
    this.text = text;
    _value = switch (read) {
      NumberTyped(:final value) => value,
      _ => null,
    };
  }

  /// Reads [now], which may still be what the app has put there.
  TypedNumber read(
    String now,
    TypedNumber Function(String text, String? written) as,
  ) {
    final typed = as(now, _written);
    final value = _writtenValue;
    return value != null && now == _written
        ? typed.converted((_) => value)
        : typed;
  }

  /// The same for a weight in [unit]: the grams.
  TypedNumber readWeight(
    String now,
    WeightUnit unit, {
    required String sign,
    double most = double.infinity,
  }) => read(
    now,
    (text, written) => TypedNumber.read(
      text,
      unit: sign,
      written: written,
    ).converted(unit.gramsOf).upTo(most),
  );
}
