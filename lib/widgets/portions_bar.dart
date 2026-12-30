// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/pot.dart';

/// A pot as a bar with one piece for each portion, filled as far as something
/// is left. [label] is what the screen reader says.
class PortionsBar extends StatelessWidget {
  const PortionsBar({
    super.key,
    required this.left,
    required this.all,
    required this.label,
  });

  final Portions left;
  final Portions all;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    image: true,
    label: label,
    child: LayoutBuilder(
      builder: (context, place) => CustomPaint(
        size: Size(place.maxWidth, 14),
        painter: PortionsBarPainter(
          left: left,
          all: all,
          fill: context.colors.accent,
          frame: context.colors.muted,
        ),
      ),
    ),
  );
}

@visibleForTesting
class PortionsBarPainter extends CustomPainter {
  const PortionsBarPainter({
    required this.left,
    required this.all,
    required this.fill,
    required this.frame,
  });

  final Portions left;
  final Portions all;
  final Color fill;
  final Color frame;

  static const _gap = 3.0;

  /// Narrower pieces would be only a pattern.
  static const _least = 7.0;

  @override
  void paint(Canvas canvas, Size size) {
    // Somebody may have counted more than were cooked.
    final whole = math.max(left.thousandths, all.thousandths);
    final count = (whole / 1000).ceil();
    final hasPieces = (size.width + _gap) / count - _gap >= _least;
    final pieces = hasPieces ? count : 1;
    final width = (size.width + _gap) / pieces - _gap;
    final paint = Paint();
    for (var i = 0; i < pieces; i++) {
      final piece = RRect.fromRectAndRadius(
        Rect.fromLTWH(i * (width + _gap), 0, width, size.height),
        const Radius.circular(3),
      );
      final share = hasPieces
          ? (left.thousandths / 1000 - i).clamp(0.0, 1.0)
          : left.thousandths / whole;
      canvas
        ..save()
        ..clipRRect(piece)
        ..drawRect(
          Rect.fromLTWH(piece.left, 0, width * share, size.height),
          paint
            ..style = PaintingStyle.fill
            ..color = fill,
        )
        ..restore()
        ..drawRRect(
          piece.deflate(0.5),
          paint
            ..style = PaintingStyle.stroke
            ..color = share == 1 ? fill : frame,
        );
    }
  }

  @override
  bool shouldRepaint(PortionsBarPainter old) =>
      old.left != left ||
      old.all != all ||
      old.fill != fill ||
      old.frame != frame;
}
