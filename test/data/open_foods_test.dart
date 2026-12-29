// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/basic_foods.dart';

/// In a file of its own, because the app keeps the foods once they are open.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('after a failure the foods can be opened again', () async {
    String? file;
    var loads = 0;
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      _,
    ) async {
      loads++;
      final text = file;
      return text == null ? null : ByteData.sublistView(utf8.encode(text));
    });

    // Not there: both callers hear of it, and it was tried once.
    final both = [openBasicFoods(), openBasicFoods()];
    for (final opening in both) {
      await expectLater(opening, throwsA(isA<FlutterError>()));
    }
    expect(loads, 1);

    // There, but cut off.
    const start = 'macromamba-foods\t1\t2\tExample source\ncode\tname:de\n';
    file = '${start}X000001\tButter\n';
    await expectLater(openBasicFoods(), throwsFormatException);

    file = '${start}X000001\tButter\nX000002\tÖl\n';
    final foods = await openBasicFoods();
    expect(foods['X000002']!.originalName, 'Öl');
    expect(await openBasicFoods(), same(foods));
    expect(loads, 3);
  });
}
