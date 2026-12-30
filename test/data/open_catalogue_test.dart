// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_catalogue.dart';

/// The real way to the foods, with files that are made up. In a file of its
/// own, because what is open stays open.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  test('after a failure the next call opens the names again', () async {
    var hasNames = false;
    binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (
      message,
    ) async {
      final path = utf8.decode(Uint8List.sublistView(message!));
      final text = path.contains('basic-foods')
          ? 'macromamba-foods\t1\t1\tExample source\n'
                'code\tname:de\nX000001\tButter\n'
          : path.contains('kitchen-weights')
          ? 'macromamba-kitchen-weights\t1\t1\tExample source\n'
                'code\tunit\tgrams\torigin\nX000001\tslice\t10\town\n'
          : path.contains('polish-names')
          ? 'macromamba-polish-names\t1\t1\ncode\tpl\nX000001\tMasło\n'
          : hasNames
          ? 'macromamba-everyday-names\t1\t1\n'
                'code\tde\ten\tpl\nX000001\tButter\tbutter\tmasło\n'
          : null;
      return text == null ? null : ByteData.sublistView(utf8.encode(text));
    });

    await expectLater(
      Future.value(openFoodCatalogue('pl')),
      throwsA(isA<FlutterError>()),
    );
    hasNames = true;
    final foods = await openFoodCatalogue('pl');
    expect(foods.nameOf(foods.find('masło').foods.single), 'Masło');
    expect(foods.kitchenWeights.codes, ['X000001']);
    expect(openFoodCatalogue('pl'), same(foods));
  });
}
