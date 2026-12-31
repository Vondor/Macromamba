// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';

/// The app's own icons, drawn for this project on a grid of 24 x 24 as lines
/// with round ends. Flutter's icon font is not in the app
/// (docs/THIRD_PARTY.md), so nothing may use `Icon` or `Icons`.
enum AppIcons {
  pot(
    'M4 10h16v7a3 3 0 01-3 3H7a3 3 0 01-3-3zM2 10h20M9 6.500c0-1.500 1-'
    '1.500 1-3M14 6.500c0-1.500 1-1.500 1-3',
  ),
  book('M5 4h12a2 2 0 012 2v14H7a2 2 0 01-2-2zM5 18a2 2 0 012-2h12M9 8h6'),
  day('M4 6h16v14H4zM4 10h16M8 3.500V7M16 3.500V7'),
  barcode(
    'M4 8V4h4M16 4h4v4M20 16v4h-4M8 20H4v-4M8 8.500v7M11 8.500v7M14 8.5'
    '00v7M16.500 8.500v7',
  ),
  edit('M4 20l1-4L16 5l3 3L8 19z'),
  copy('M8 8h11v12H8zM5 16V4h11'),
  people(
    'M5.8 8a3.2 3.2 0 106.4 0a3.2 3.2 0 10-6.4 0zM3 19c0-4 2.500-6 6-6s'
    '6 2 6 6M16 5.200a3.200 3.200 0 010 5.800M17.500 13.500c2.300.700 3'
    '.500 2.600 3.500 5.500',
  ),
  goal(
    'M3.5 12a8.5 8.5 0 1017 0a8.5 8.5 0 10-17 0zM8 12a4 4 0 108 0a4 4 0'
    ' 10-8 0zM12 12h.01',
  ),
  back('M15 5l-7 7 7 7'),
  next('M9 5l7 7-7 7'),
  close('M6 6l12 12M18 6L6 18'),
  more('M5 12h.01M12 12h.01M19 12h.01', strokeWidth: 3.4),
  plus('M12 5v14M5 12h14'),
  minus('M5 12h14'),
  check('M5 13l5 5 9-11'),
  folder('M3 6.5h6l2 2.5h10v10.5H3z'),
  packedMeal('M4 9v10.5h16V9M3 4.5h18V9H3zM10 13h4'),
  bin('M4 7h16M9 7V4h6v3M6.500 7l1 13h9l1-13'),
  train('M3 9.500v5M6.500 7v10M17.500 7v10M21 9.500v5M6.500 12h11'),
  body(
    'M9.7 4.8a2.3 2.3 0 104.6 0a2.3 2.3 0 10-4.6 0zM5 9.500h14M9.500 9.'
    '500V21M14.500 9.500V21M9.500 15h5',
  ),
  chart('M4 4v16h16M8 15l4-4 3 2 5-6'),
  bars('M5 20v-6M12 20V4M19 20v-10', strokeWidth: 3.6),
  menu('M4 7h16M4 12h16M4 17h16'),
  chat('M4 5h16v11H11l-5 4v-4H4z'),
  cloud(
    'M7 18.500a4 4 0 010-8 5.500 5.500 0 0110.500-1A4.500 4.500 0 0117.'
    '500 18.500z',
  ),
  gear(
    'M8.8 12a3.2 3.2 0 106.4 0a3.2 3.2 0 10-6.4 0zM12 3v3M12 18v3M3 12h'
    '3M18 12h3M5.600 5.600l2.100 2.100M16.300 16.300l2.100 2.100M5.600 '
    '18.400l2.100-2.100M16.300 7.700l2.100-2.100',
  ),
  scale('M4 4h16v16H4zM8 9.500a5.500 5.500 0 018 0l-2.500 2.500h-3z'),
  watch('M7 7h10v10H7zM9 7l.500-4h5L15 7M9 17l.500 4h5l.500-4'),
  wifi(
    'M3 9.500a13 13 0 0118 0M6.500 13a8 8 0 0111 0M10 16.500a3 3 0 014 '
    '0',
  ),
  apple(
    'M12 7c-3-2-8-.500-8 5 0 4 3 8 5.500 8 1 0 1.500-.500 2.500-.500s1.'
    '500.500 2.500.500c2.500 0 5.500-4 5.500-8 0-5.500-5-7-8-5zM12 7c0-'
    '2 1-3.500 3-4',
  ),
  search('M4.5 11a6.5 6.5 0 1013 0a6.5 6.5 0 10-13 0zM16 16l5 5'),
  warning('M12 4l9 16H3zM12 10v5M12 17.500h.01'),
  bell('M6 17V11a6 6 0 0112 0v6l1.500 1.500h-15zM10 21h4'),
  share('M12 15V3.500M8 7l4-3.500L16 7M5 12v8h14v-8'),
  run(
    'M13 4.5a2 2 0 104 0a2 2 0 10-4 0zM6 9l4-2 4 2-3 5 4 3v5M11 14l-2 4'
    'H4M14 9l2 3h3',
  ),
  lock('M5 11h14v9.500H5zM8 11V8a4 4 0 018 0v3'),
  info('M3 12a9 9 0 1018 0a9 9 0 10-18 0zM12 11v5.500M12 7.500h.01');

  const AppIcons(this.data, {this.strokeWidth = 2.1});

  /// The commands of an SVG path: M, L, H, V, C, S, A and Z.
  final String data;
  final double strokeWidth;

  static final _paths = <AppIcons, ui.Path>{};

  ui.Path get path => _paths[this] ??= _readPath(data);
}

/// An icon beside a text needs no [label]; one that stands alone does.
class AppIcon extends StatelessWidget {
  const AppIcon(this.icon, {super.key, this.size = 24, this.color, this.label});

  final AppIcons icon;
  final double size;
  final Color? color;
  final String? label;

  @override
  Widget build(BuildContext context) {
    // Keeps its size where a column stretches its parts.
    final picture = Align(
      alignment: AlignmentDirectional.centerStart,
      widthFactor: 1,
      heightFactor: 1,
      child: CustomPaint(
        size: Size.square(size),
        painter: _IconPainter(icon, color ?? context.colors.ink),
      ),
    );
    return label == null
        ? ExcludeSemantics(child: picture)
        : Semantics(image: true, label: label, child: picture);
  }
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);

  final AppIcons icon;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      icon.path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = icon.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}

final _command = RegExp('([MLHVCSAZmlhvcsaz])([^MLHVCSAZmlhvcsaz]*)');

/// The next number of the text. SVG lets "5.5.5-1" stand for 5.5, .5 and -1.
final _number = RegExp(r'[\s,]*(-?(?:[0-9]+\.?[0-9]*|\.[0-9]+))');

/// The two switches of an arc are one digit each: "0110" is 0, 1, 10.
final _flag = RegExp(r'[\s,]*([01])');

ui.Path _readPath(String data) {
  final path = ui.Path();
  // Where the pen is, for the commands that go to a place and not by a step.
  var x = 0.0, y = 0.0, startX = 0.0, startY = 0.0;
  // The last control point of a curve; S goes on smoothly from it
  // and so follows a curve.
  var bendX = 0.0, bendY = 0.0;
  for (final match in _command.allMatches(data)) {
    final arguments = match[2]!;
    var at = 0;
    String next(RegExp kind) {
      final found = kind.matchAsPrefix(arguments, at);
      if (found == null) throw FormatException('icon', data, match.start);
      at = found.end;
      return found[1]!;
    }

    double number() => double.parse(next(_number));
    final letter = match[1]!;
    final isStep = letter == letter.toLowerCase();
    double toX(double value) => isStep ? x + value : value;
    double toY(double value) => isStep ? y + value : value;

    if (letter == 'Z' || letter == 'z') {
      path.close();
      (x, y) = (startX, startY);
      continue;
    }
    var isFirst = true;
    do {
      switch (letter.toUpperCase()) {
        case 'M':
          (x, y) = (toX(number()), toY(number()));
          // More places after the first are lines.
          if (isFirst) {
            path.moveTo(x, y);
            (startX, startY) = (x, y);
          } else {
            path.lineTo(x, y);
          }
        case 'L':
          (x, y) = (toX(number()), toY(number()));
          path.lineTo(x, y);
        case 'H':
          x = toX(number());
          path.lineTo(x, y);
        case 'V':
          y = toY(number());
          path.lineTo(x, y);
        case final command && ('C' || 'S'):
          final (x1, y1) = command == 'C'
              ? (toX(number()), toY(number()))
              : (2 * x - bendX, 2 * y - bendY);
          (bendX, bendY) = (toX(number()), toY(number()));
          (x, y) = (toX(number()), toY(number()));
          path.cubicTo(x1, y1, bendX, bendY, x, y);
        case 'A':
          final radius = Radius.elliptical(number(), number());
          final rotation = number();
          final isLarge = next(_flag) == '1';
          final isClockwise = next(_flag) == '1';
          (x, y) = (toX(number()), toY(number()));
          path.arcToPoint(
            Offset(x, y),
            radius: radius,
            rotation: rotation,
            largeArc: isLarge,
            clockwise: isClockwise,
          );
      }
      isFirst = false;
    } while (arguments.substring(at).trim().isNotEmpty);
  }
  return path;
}
