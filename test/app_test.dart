// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final brightness in Brightness.values) {
    testWidgets('starts and follows the ${brightness.name} look of the phone', (
      tester,
    ) async {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

      await tester.pumpWidget(const MacromambaApp());

      final name = find.text('Macromamba');
      expect(name, findsOneWidget);
      final theme = Theme.of(tester.element(name));
      expect(theme.brightness, brightness);
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Figtree');
    });
  }
}
