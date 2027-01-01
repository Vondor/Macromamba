// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// What somebody typed into a number field.
///
/// Comma and point are both the decimal mark, in every language, because a
/// phone's keyboard often offers only one of them. **Neither is ever a mark for
/// thousands**; only spaces are, where all of them stand before three digits,
/// as in "1 900", because the app itself writes that in Polish. That leaves one trap: "1.000" is one thousand to a German and
/// one to an English reader, "1,000" the other way round. Reading either would
/// make some amounts wrong by a factor of 1000 without a word, so such a
/// number is [AmbiguousNumber], and the field asks. It is ambiguous if exactly
/// three digits follow the mark and a number from 1 to 999 stands before it,
/// also as in "01.000". "0.125", "1.5", "1.50" and "1234.567" can only be meant
/// one way.
sealed class TypedNumber {
  const TypedNumber();

  /// [unit], such as "g", may stand behind the number, as in a pasted "250 g",
  /// also as a capital. If the text is still what the app has [written] there
  /// with [typedForm], its mark is the decimal mark.
  factory TypedNumber.read(String text, {String? unit, String? written}) {
    var typed = text.trim();
    if (unit != null &&
        typed.length > unit.length &&
        typed.toLowerCase().endsWith(unit.toLowerCase())) {
      typed = typed.substring(0, typed.length - unit.length).trimRight();
    }
    if (typed.isEmpty) return const NothingTyped();
    if (_withSpaces.hasMatch(typed)) typed = typed.replaceAll(_space, '');
    final match = _number.firstMatch(typed);
    if (match == null) return const NotANumber();
    final whole = match[1]!;
    final decimals = match[2] ?? '';
    if (whole.isEmpty && decimals.isEmpty) return const NotANumber();
    final value = double.parse('0$whole.${decimals}0');
    // Beyond this a double no longer holds every whole number.
    if (value >= 1e15) return const NumberTooLong();
    if (typed != written && _couldBeThousands.hasMatch(typed)) {
      return AmbiguousNumber._(double.parse('$whole$decimals'), value);
    }
    return NumberTyped._(value);
  }

  /// Too long if it is more than [most], for a field that ends there.
  TypedNumber upTo(num most) => switch (this) {
    NumberTyped(:final value) when value > most => const NumberTooLong(),
    _ => this,
  };

  /// What a button has put there for the user.
  const factory TypedNumber.of(double value) = NumberTyped._;

  /// The same in another unit. What can't be read, or in two ways, stays.
  TypedNumber converted(double Function(double value) other) => switch (this) {
    NumberTyped(:final value) => NumberTyped._(other(value)),
    _ => this,
  };

  /// A normal, a no-break and a narrow no-break space.
  static final _space = RegExp('[ \u00a0\u202f]');
  static final _withSpaces = RegExp(
    '^[1-9][0-9]{0,2}(?:${_space.pattern}[0-9]{3})+(?:[.,][0-9]*)?\$',
  );
  static final _number = RegExp(r'^([0-9]*)(?:[.,]([0-9]*))?$');
  static final _couldBeThousands = RegExp(r'^0*[1-9][0-9]{0,2}[.,][0-9]{3}$');
}

/// The field is empty. Never the same as 0.
final class NothingTyped extends TypedNumber {
  const NothingTyped();
}

/// Never negative.
final class NumberTyped extends TypedNumber {
  const NumberTyped._(this.value);

  final double value;
}

/// The mark can be meant for thousands or for decimals.
final class AmbiguousNumber extends TypedNumber {
  const AmbiguousNumber._(this.ifThousands, this.ifDecimal);

  final double ifThousands;
  final double ifDecimal;
}

/// Digits only, but more than anything can weigh.
final class NumberTooLong extends TypedNumber {
  const NumberTooLong();
}

final class NotANumber extends TypedNumber {
  const NotANumber();
}

/// [value] as it can stand in a number field: without a mark for thousands or
/// zeros at the end. The field has to remember that the app has written it. In a
/// form [toType], [TypedNumber.read] understands it also from somebody else.
String typedForm(
  double value, {
  required String decimalMark,
  bool toType = false,
}) {
  if (!value.isFinite || value < 0) {
    throw ArgumentError('not a number for a field');
  }
  var text = value.toString();
  // Very small numbers are written as 1e-7.
  if (text.contains('e')) text = value.toStringAsFixed(20);
  if (text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  // 1.234 could be read as 1234, 1.2340 could not.
  if (toType && TypedNumber._couldBeThousands.hasMatch(text)) text = '${text}0';
  return text.replaceFirst('.', decimalMark);
}
