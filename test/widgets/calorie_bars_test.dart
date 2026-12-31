// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/widgets/calorie_bars.dart';

/// Step M5.10 of docs/BUILD_PLAN.md: bars from 0 on a true scale, which are to
/// be told apart without colour.
void main() {
  const color = Color(0xFF0F5C63);

  double length(double? value, {BarLook look = BarLook.full, num top = 3000}) =>
      BarPainter.lengthOf(
        (value: value, look: look),
        top: top.toDouble(),
        most: 120,
      );

  test('half the number is half the bar, from 0 on', () {
    expect(length(3000), 120);
    expect(length(1500), 60);
    expect(length(750), 30);
    expect(length(0), 0);
    // What little there is can still be seen.
    expect(length(1), 2);
  });

  test('the scale is the same for most weeks', () {
    expect(topOf([1905, null, 2960]), 3000);
    expect(topOf([3000]), 3000);
    expect(topOf([3001]), 4000);
    expect(topOf([12345]), 13000);
    expect(topOf(const []), 3000);
  });

  test('a gap has no bar, and a day without any value only stripes', () {
    expect(length(null, look: BarLook.none), 0);
    expect(length(null, look: BarLook.striped), BarPainter.stripes);
    expect(length(1500, look: BarLook.striped), 60 + BarPainter.stripes);
    // Today with something unknown has an outline without a height that means
    // something, and with a number the height of it.
    expect(length(null, look: BarLook.open), BarPainter.stripes);
    expect(length(1500, look: BarLook.open), 60);
  });

  /// How many of the pixels in each row of a bar of 1,500 kcal are drawn, from
  /// its foot on.
  Future<List<int>> drawn(
    WidgetTester tester,
    BarLook look, {
    bool isFlat = false,
  }) async {
    final bar = (value: 1500.0, look: look);
    final size = isFlat
        ? const Size(140, 24)
        : Size(32, BarPainter.lengthOf(bar, top: 3000, most: 120));
    final recorder = PictureRecorder();
    BarPainter(
      bar,
      top: 3000,
      color: color,
      most: 120,
      isFlat: isFlat,
    ).paint(Canvas(recorder), size);
    final image = recorder.endRecording().toImageSync(
      size.width.ceil(),
      size.height.ceil(),
    );
    final bytes = (await tester.runAsync(image.toByteData))!;
    image.dispose();
    final width = size.width.ceil(), height = size.height.ceil();
    bool isDrawn(int x, int y) => bytes.getUint8((y * width + x) * 4 + 3) > 127;
    return [
      if (isFlat)
        for (var x = 0; x < width; x++)
          [for (var y = 0; y < height; y++) isDrawn(x, y)]
              .where((it) => it)
              .length
      else
        for (var y = height - 1; y >= 0; y--)
          [for (var x = 0; x < width; x++) isDrawn(x, y)]
              .where((it) => it)
              .length,
    ];
  }

  testWidgets('the three looks differ in shape, standing and lying', (
    tester,
  ) async {
    for (final isFlat in [false, true]) {
      final full = await drawn(tester, BarLook.full, isFlat: isFlat);
      expect(full.take(55), everyElement(24), reason: 'flat: $isFlat');
      expect(full.skip(60), everyElement(0));

      final striped = await drawn(tester, BarLook.striped, isFlat: isFlat);
      expect(striped.take(59), everyElement(24));
      final end = striped.skip(62).take(9).toList();
      expect(end, everyElement(inExclusiveRange(2, 22)));
      expect(striped.skip(75), everyElement(0));

      final open = await drawn(tester, BarLook.open, isFlat: isFlat);
      expect(open.skip(4).take(50), everyElement(lessThan(6)));
      expect(open.take(60).reduce((a, b) => a + b), greaterThan(100));
      expect(open.skip(60), everyElement(0));
    }
  });
}
