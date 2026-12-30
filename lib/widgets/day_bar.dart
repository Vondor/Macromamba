// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/nutrition/daily_amount.dart';

/// How much of a day an amount is; the full width is one day. The words
/// beside it say the same, so the screen reader leaves it out.
class DayBar extends StatelessWidget {
  const DayBar(this.comparison, {super.key, this.height = 10});

  final DayComparison comparison;
  final double height;

  /// Grey for a limit, for what is only a size to compare with, and for what may
  /// be too much, so that a full bar is no praise.
  static Color fillColor(AppColors colors, DayComparison comparison) =>
      comparison.isAboveUpperLevel
      ? colors.warning
      : comparison.day.kind == DailyKind.goal &&
            !comparison.isMaybeAboveUpperLevel
      ? colors.accent
      : colors.muted;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LayoutBuilder(
      builder: (context, place) => CustomPaint(
        size: Size(place.maxWidth, height),
        painter: DayBarPainter(
          share: comparison.share,
          isWholeDay: comparison.isWholeDay,
          isAtLeast: comparison.isAtLeast,
          fill: fillColor(context.colors, comparison),
          frame: context.colors.muted,
        ),
      ),
    ),
  );
}

@visibleForTesting
class DayBarPainter extends CustomPainter {
  const DayBarPainter({
    required this.share,
    required this.isWholeDay,
    required this.isAtLeast,
    required this.fill,
    required this.frame,
  });

  final double share;

  /// Only then the bar is full.
  final bool isWholeDay;

  /// Stripes follow the part that is known: there may be more.
  final bool isAtLeast;
  final Color fill;
  final Color frame;

  @override
  void paint(Canvas canvas, Size size) {
    final outline = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    // A little is still to be seen, and 99 % does not look like all.
    final most = isWholeDay ? size.width : size.width - size.height;
    final known = share == 0
        ? 0.0
        : math.min(most, math.max(4.0, share * size.width));
    final paint = Paint()..color = fill;
    canvas
      ..save()
      ..clipRRect(outline)
      ..drawRect(Rect.fromLTWH(0, 0, known, size.height), paint);
    if (isAtLeast && known < size.width) {
      // Always the same part of the bar, however narrow it is: nobody knows how
      // much is missing, so the length says nothing and must not look like it.
      final end = math.min(size.width, known + size.width / 8);
      canvas.clipRect(Rect.fromLTRB(known, 0, end, size.height));
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      for (var x = known + 2; x < end + size.height; x += 6) {
        canvas.drawLine(
          Offset(x - 4, size.height + 2),
          Offset(x + 4, -2),
          paint,
        );
      }
    }
    canvas
      ..restore()
      ..drawRRect(
        outline.deflate(0.5),
        Paint()
          ..color = frame
          ..style = PaintingStyle.stroke,
      );
  }

  @override
  bool shouldRepaint(DayBarPainter old) =>
      old.share != share ||
      old.isWholeDay != isWholeDay ||
      old.isAtLeast != isAtLeast ||
      old.fill != fill ||
      old.frame != frame;
}
