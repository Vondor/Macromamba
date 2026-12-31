// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// What somebody typed as the number below a barcode.
sealed class TypedBarcode {
  const TypedBarcode();

  /// Packages print the number in groups, so spaces and hyphens between the
  /// digits don't count.
  factory TypedBarcode.read(String text) {
    final digits = text.replaceAll(RegExp(r'[\s\u00a0\u2009\u202f-]'), '');
    if (digits.isEmpty) return const NoBarcode();
    if (!RegExp(r'^[0-9]+$').hasMatch(digits)) return const NotOnlyDigits();
    if (!_lengths.contains(digits.length)) {
      return OtherLength(digits.length);
    }
    return hasRightCheckDigit(digits)
        ? RightBarcode(digits.length == 12 ? '0$digits' : digits)
        : const WrongCheckDigit();
  }
}

final class RightBarcode extends TypedBarcode {
  const RightBarcode(this.barcode);

  /// In the one form in which it is stored: 12 digits get a 0 before them
  /// (docs/DATA_FORMAT.md).
  final String barcode;
}

final class NoBarcode extends TypedBarcode {
  const NoBarcode();
}

final class NotOnlyDigits extends TypedBarcode {
  const NotOnlyDigits();
}

final class OtherLength extends TypedBarcode {
  const OtherLength(this.length);

  final int length;
}

/// At least one digit is wrong.
final class WrongCheckDigit extends TypedBarcode {
  const WrongCheckDigit();
}

/// EAN-13, UPC-A and EAN-8: what is on food in shops.
const _lengths = {13, 12, 8};

/// Whether the last digit is the one that the others make: from the right they
/// count three times and once in turn, and together with it they make a
/// multiple of ten (the rule of GS1, which gives out the numbers).
bool hasRightCheckDigit(String digits) {
  var sum = 0;
  for (var i = 0; i < digits.length; i++) {
    final digit = digits.codeUnitAt(digits.length - 1 - i) - 0x30;
    sum += i.isOdd ? digit * 3 : digit;
  }
  return sum % 10 == 0;
}
