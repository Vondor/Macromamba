// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_zxing/core.dart';
import 'package:macromamba/domain/barcode.dart';

/// Draws barcodes and reads them with the same engine as the phone, built for
/// this computer. It shows which formats come back in which form; it does not
/// show that a camera reads a crumpled package.
void main() {
  for (final (name, format, digits, stored) in const [
    ('EAN-13', BarcodeFormat.ean13, '2900000000018', '2900000000018'),
    ('EAN-8', BarcodeFormat.ean8, '20000004', '20000004'),
    ('UPC-A', BarcodeFormat.upcA, '200000000004', '0200000000004'),
  ]) {
    test('$name is read from a picture', () async {
      final picture = await BarcodeWriter(format).toPng(digits);
      final read = await const BarcodeReader(
        formats: {BarcodeFormat.ean13, BarcodeFormat.ean8, BarcodeFormat.upcA},
      ).read(picture);
      expect(read?.text, digits);
      final barcode = TypedBarcode.read(read!.text);
      expect((barcode as RightBarcode).barcode, stored);
    });
  }
}
