// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import 'app_buttons.dart';
import 'app_text.dart';

/// How a bar looks. No two of them differ by colour alone.
enum BarLook {
  full,

  /// What is known, and stripes: there may be more.
  striped,

  /// Only an outline: it is not over.
  open,

  /// No bar. A dash says that this is no 0.
  none,
}

/// One bar. [value] is what is known, null if nothing is.
typedef CalorieBar = ({double? value, BarLook look});

/// The end of the scale, the same for most weeks so that they can be compared:
/// 3,000 kcal, or the next full thousand.
double topOf(Iterable<double?> values) {
  final most = values.fold(0.0, (most, it) => math.max(most, it ?? 0));
  return math.max(3000, (most / 1000).ceil() * 1000);
}

/// A day of [WeekColumns] or [WeekRows].
typedef BarDay = ({
  String weekday,
  String date,

  /// What stands above the bar, and what beside it, where there is room for
  /// words.
  String value,
  String words,
  CalorieBar bar,

  /// What a screen reader says for all of it.
  String spoken,
  bool isToday,

  /// Null for a day to come.
  VoidCallback? onTap,
});

/// Seven days side by side, each in its place whether there is something or not.
class WeekColumns extends StatelessWidget {
  const WeekColumns(this.days, {super.key});

  final List<BarDay> days;

  static const _plot = 120.0;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final top = topOf(days.map((it) => it.bar.value));
    final style = AppTextStyle.tag.style;
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    Widget text(String text, {required bool isStrong, required bool isPale}) =>
        SizedBox(
          height: line,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: AppText(
              text,
              isStrong ? AppTextStyle.selectedTab : AppTextStyle.tab,
              color: isPale ? colors.muted : null,
            ),
          ),
        );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final it in days)
          Expanded(
            child: _day(
              it,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _plot + BarPainter.stripes + line + 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        text(it.value, isStrong: false, isPale: false),
                        const SizedBox(height: 2),
                        CustomPaint(
                          size: Size.fromHeight(
                            BarPainter.lengthOf(it.bar, top: top, most: _plot),
                          ),
                          painter: BarPainter(
                            it.bar,
                            top: top,
                            color: colors.bar,
                            most: _plot,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SizedBox(
                    height: AppSizes.line,
                    child: ColoredBox(color: colors.muted),
                  ),
                  const SizedBox(height: 4),
                  text(
                    it.weekday,
                    isStrong: it.isToday,
                    isPale: it.onTap == null,
                  ),
                  text(it.date, isStrong: false, isPale: true),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static Widget _day(BarDay day, Widget child) => switch (day.onTap) {
    final onTap? => Tappable(
      onTap: onTap,
      label: day.spoken,
      radius: AppSizes.tagRadius,
      child: child,
    ),
    // Nothing is known of it and nothing can be done.
    null => ExcludeSemantics(child: child),
  };
}

/// The same days one below the other, for large text and narrow phones.
class WeekRows extends StatelessWidget {
  const WeekRows(this.days, {super.key});

  final List<BarDay> days;

  @override
  Widget build(BuildContext context) {
    final top = topOf(days.map((it) => it.bar.value));
    final shown = [
      for (final it in days)
        if (it.onTap != null) it,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final it in shown)
          Tappable(
            onTap: it.onTap!,
            label: it.spoken,
            child: LinedRow(
              isLast: it == shown.last,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  BarHead(
                    '${it.weekday}, ${it.date}',
                    it.words,
                    isNumber: it.bar.look != BarLook.none,
                  ),
                  if (it.bar.look != BarLook.none) FlatBar(it.bar, top: top),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// A row of bars, with a line below it.
class LinedRow extends StatelessWidget {
  const LinedRow({super.key, required this.isLast, required this.child});

  final bool isLast;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: AppSizes.touch),
    padding: const EdgeInsets.symmetric(vertical: AppSizes.smallGap),
    decoration: BoxDecoration(
      border: isLast
          ? null
          : Border(
              bottom: BorderSide(
                color: context.colors.line,
                width: AppSizes.line,
              ),
            ),
    ),
    child: child,
  );
}

/// Above a [FlatBar]: what it is of, and how much. One below the other if there
/// is no room.
class BarHead extends StatelessWidget {
  const BarHead(this.name, this.amount, {super.key, this.isNumber = true});

  final String name;
  final String amount;
  final bool isNumber;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: AppSizes.gap,
    children: [
      AppText(name, AppTextStyle.rowTitle),
      AppText(
        amount,
        isNumber ? AppTextStyle.label : AppTextStyle.note,
        color: isNumber ? null : context.colors.muted,
      ),
    ],
  );
}

/// A small bar for a legend.
class BarSample extends StatelessWidget {
  const BarSample(this.look, {super.key});

  final BarLook look;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 24,
    height: 20,
    child: look == BarLook.none
        ? Center(
            child: SizedBox(
              width: 9,
              height: 2,
              child: ColoredBox(color: context.colors.ink),
            ),
          )
        : Align(
            alignment: Alignment.bottomCenter,
            child: CustomPaint(
              size: const Size(24, 18),
              painter: BarPainter(
                (value: look == BarLook.open ? 1 : 0.2, look: look),
                top: 1,
                color: context.colors.bar,
                most: 18,
              ),
            ),
          ),
  );
}

/// A bar that lies.
class FlatBar extends StatelessWidget {
  const FlatBar(this.bar, {super.key, required this.top});

  final CalorieBar bar;
  final double top;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, place) => CustomPaint(
      size: Size(place.maxWidth, 10),
      painter: BarPainter(
        bar,
        top: top,
        color: context.colors.bar,
        most: place.maxWidth - BarPainter.stripes,
        isFlat: true,
      ),
    ),
  );
}

/// Draws a bar from 0 on, upwards or to the right. Half the length is half the
/// number, always.
class BarPainter extends CustomPainter {
  const BarPainter(
    this.bar, {
    required this.top,
    required this.color,
    required this.most,
    this.isFlat = false,
  });

  final CalorieBar bar;
  final double top;
  final Color color;

  /// How long [top] is.
  final double most;
  final bool isFlat;

  /// How long the striped end is. It says nothing about how much is missing,
  /// which nobody knows, so it is always the same.
  static const stripes = 14.0;
  static const _thickness = 24.0;

  static double _solid(CalorieBar bar, double top, double most) =>
      switch (bar.value) {
        // A little is still to be seen, a true 0 is not.
        final value? when value > 0 => math.max(2, value / top * most),
        _ => 0,
      };

  /// With the striped end, and at least so long that an outline can be seen.
  static double lengthOf(
    CalorieBar bar, {
    required double top,
    required double most,
  }) {
    final solid = _solid(bar, top, most);
    return switch (bar.look) {
      BarLook.none => 0,
      BarLook.full => solid,
      BarLook.striped => solid + stripes,
      BarLook.open => math.max(solid, bar.value == null ? stripes : 4),
    };
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (isFlat) {
      // Turned, so that both are drawn by the same lines.
      canvas
        ..translate(most, 0)
        ..rotate(math.pi / 2);
    }
    final length = lengthOf(bar, top: top, most: most);
    if (length == 0) return;
    final solid = _solid(bar, top, most);
    // Along the bar from its foot at `foot` to smaller numbers.
    final foot = isFlat ? most : size.height;
    final across = isFlat ? size.height : math.min(_thickness, size.width - 8);
    final left = isFlat ? 0.0 : (size.width - across) / 2;
    final whole = RRect.fromRectAndCorners(
      Rect.fromLTRB(left, foot - length, left + across, foot),
      topLeft: Radius.circular(math.min(4, length)),
      topRight: Radius.circular(math.min(4, length)),
    );
    final fill = Paint()..color = color;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    switch (bar.look) {
      case BarLook.none:
        return;
      case BarLook.full:
        canvas.drawRRect(whole, fill);
      case BarLook.striped:
        canvas
          ..save()
          ..clipRRect(whole)
          ..drawRect(
            Rect.fromLTRB(left, foot - solid, left + across, foot),
            fill,
          )
          ..clipRect(
            Rect.fromLTRB(left, foot - length, left + across, foot - solid - 2),
          );
        for (var y = foot - length; y < foot - solid + across; y += 6) {
          canvas.drawLine(
            Offset(left, y + 2),
            Offset(left + across, y + 2 - across),
            stroke,
          );
        }
        canvas.restore();
      case BarLook.open:
        final path = Path()..addRRect(whole.deflate(1));
        for (final line in path.computeMetrics()) {
          for (var at = 0.0; at < line.length; at += 8) {
            canvas.drawPath(line.extractPath(at, at + 5), stroke);
          }
        }
    }
  }

  @override
  bool shouldRepaint(BarPainter old) =>
      old.bar != bar ||
      old.top != top ||
      old.color != color ||
      old.most != most ||
      old.isFlat != isFlat;
}
