// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/nutrition/energy_shares.dart';
import '../l10n/generated/app_texts.dart';
import 'app_text.dart';

/// Carbohydrates, fat and protein are told apart by their pattern too, not
/// only by colour: plain, dotted, striped.
enum _Macro {
  carbs,
  fat,
  protein;

  Color color(AppColors colors, {required bool onHero}) => switch (this) {
    carbs => onHero ? colors.heroCarbs : colors.carbs,
    fat => onHero ? colors.heroFat : colors.fat,
    protein => onHero ? colors.heroProtein : colors.protein,
  };
}

/// The app's own mark: a snake that shows how the calories split between
/// carbohydrates, fat and protein, from tail to head.
///
/// It is the same grey snake if a share is unknown and if there is nothing, or
/// only traces, to share. So **a page that shows it for [SharesUnknown] must
/// have the word "unknown" beside it**, as [MacroNumbers] with
/// `AppTexts.shownAmount` does.
class MealBar extends StatelessWidget {
  const MealBar(this.shares, {super.key, this.onHero = false});

  final EnergyShares shares;

  /// It stands in a hero box.
  final bool onHero;

  static const _size = Size(300, 40);

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    return Semantics(
      image: true,
      container: true,
      label: switch (shares) {
        KnownShares(:final carbs, :final fat, :final protein, :final traces) =>
          texts.mealBar(
            _spoken(texts, carbs, isTraces: traces.carbs),
            _spoken(texts, fat, isTraces: traces.fat),
            _spoken(texts, protein, isTraces: traces.protein),
          ),
        NothingToShare() => texts.mealBarNothing,
        OnlyTracesToShare() => texts.mealBarTraces,
        SharesUnknown() => texts.mealBarUnknown,
      },
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: CustomPaint(
          size: _size,
          painter: _SnakePainter(
            parts: switch (shares) {
              KnownShares(:final carbs, :final fat, :final protein) => [
                (_Macro.carbs, carbs),
                (_Macro.fat, fat),
                (_Macro.protein, protein),
              ],
              NothingToShare() ||
              OnlyTracesToShare() ||
              SharesUnknown() => const [],
            },
            colors: colors,
            onHero: onHero,
          ),
        ),
      ),
    );
  }

  /// Never 0 % for something that is in there.
  static String _spoken(
    AppTexts texts,
    double share, {
    required bool isTraces,
  }) {
    final percent = (share * 100).round();
    return percent == 0 && (share > 0 || isTraces)
        ? texts.lessThan(texts.percent('1'))
        : texts.percent('$percent');
  }
}

/// The three amounts with their names, in the order of the snake. The texts
/// come from `AppTexts.shownAmount`.
class MacroNumbers extends StatelessWidget {
  const MacroNumbers({
    super.key,
    required this.carbs,
    required this.fat,
    required this.protein,
    this.onHero = false,
  });

  final String carbs;
  final String fat;
  final String protein;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final nameStyle = AppTextStyle.macroName.style;
    final nameHeight =
        MediaQuery.textScalerOf(context).scale(nameStyle.fontSize!) *
        nameStyle.height!;
    final parts = [
      for (final (macro, name, amount) in [
        (_Macro.carbs, texts.carbs, carbs),
        (_Macro.fat, texts.fat, fat),
        (_Macro.protein, texts.protein, protein),
      ])
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CustomPaint(
                    size: const Size.square(_dot),
                    painter: _DotPainter(macro, colors, onHero: onHero),
                  ),
                  const SizedBox(width: _dotGap),
                  Expanded(
                    // As high as a name in full size, so that the numbers
                    // stand on one line.
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: nameHeight),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        heightFactor: 1,
                        child: AppText(
                          name,
                          AppTextStyle.macroName,
                          color: onHero ? colors.onHero : colors.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              AppText(
                amount,
                AppTextStyle.macroNumber,
                color: onHero ? colors.onHero : colors.ink,
              ),
            ],
          ),
        ),
    ];
    // Each gets the width it needs, because the names differ much in length:
    // Kohlenhydrate, Fett. Does not fit: one below the other.
    double needed(String text, AppTextStyle style) => AppText.widestWord(
      context,
      text,
      style.style,
      MediaQuery.textScalerOf(context),
    );
    final widths = [
      for (final (name, amount) in [
        (texts.carbs, carbs),
        (texts.fat, fat),
        (texts.protein, protein),
      ])
        math.max(
          _dot + _dotGap + needed(name, AppTextStyle.macroName),
          // In one line: "less than 1 g" in three is hard to read.
          needed(amount.replaceAll(' ', '\u00a0'), AppTextStyle.macroNumber),
        ),
    ];
    final whole =
        widths.reduce((a, b) => a + b) + AppSizes.smallGap * (parts.length - 1);
    return LayoutBuilder(
      builder: (context, place) => whole * 0.9 > place.maxWidth
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSizes.smallGap,
              children: parts,
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: AppSizes.smallGap,
              children: [
                for (final (index, part) in parts.indexed)
                  Expanded(flex: widths[index].ceil(), child: part),
              ],
            ),
    );
  }

  static const _dot = 14.0;
  static const _dotGap = 6.0;
}

Color _surface(AppColors colors, {required bool onHero}) =>
    onHero ? colors.hero : colors.background;

class _DotPainter extends CustomPainter {
  const _DotPainter(this.macro, this.colors, {required this.onHero});

  final _Macro macro;
  final AppColors colors;
  final bool onHero;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas.clipPath(ui.Path()..addOval(whole));
    canvas.drawRect(
      whole,
      Paint()..color = macro.color(colors, onHero: onHero),
    );
    final mark = Paint()..color = _surface(colors, onHero: onHero);
    switch (macro) {
      case _Macro.carbs:
        break;
      case _Macro.fat:
        canvas.drawCircle(whole.center, 2.4, mark);
      case _Macro.protein:
        for (final x in [0.33, 0.67]) {
          canvas.drawRect(
            Rect.fromLTWH(size.width * x - 1, 0, 2, size.height),
            mark,
          );
        }
    }
  }

  @override
  bool shouldRepaint(_DotPainter old) =>
      old.macro != macro || old.colors != colors || old.onHero != onHero;
}

class _SnakePainter extends CustomPainter {
  const _SnakePainter({
    required this.parts,
    required this.colors,
    required this.onHero,
  });

  /// From the tail to the head. Empty: a snake without colours.
  final List<(_Macro, double)> parts;
  final AppColors colors;
  final bool onHero;

  static const _thickness = 15.0;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.height / 2;
    Offset at(double part) => Offset(
      14 + part * (size.width - 52),
      middle + math.sin(part * math.pi * 4) * (middle - 13),
    );
    final body = ui.Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i <= 60; i++) {
      body.lineTo(at(i / 60).dx, at(i / 60).dy);
    }
    final line = body.computeMetrics().single;
    final surface = Paint()..color = _surface(colors, onHero: onHero);
    final visible = parts.where((part) => part.$2 > 0).toList();

    void draw(double from, double to, Color color) => canvas.drawPath(
      line.extractPath(from, to),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = _thickness,
    );

    final empty = onHero ? colors.onHero : colors.muted;
    var headColor = empty;
    if (visible.isEmpty) draw(0, line.length, empty);
    var from = 0.0;
    for (final (macro, share) in visible) {
      final to = from + share * line.length;
      headColor = macro.color(colors, onHero: onHero);
      draw(from, to, headColor);
      _drawPattern(canvas, line, macro, from, to, surface);
      // A narrow gap to the next part.
      if (macro != visible.last.$1) draw(to - 1, to + 1, surface.color);
      from = to;
    }

    // The head. Its colour is that of the last part.
    final head = at(1);
    canvas.drawOval(
      Rect.fromCenter(center: head + const Offset(9, 0), width: 30, height: 22),
      Paint()..color = headColor,
    );
    canvas.drawCircle(head + const Offset(13, -3), 2.6, surface);
    final tongue = head + const Offset(24, 2);
    final fork = tongue + const Offset(7, 0);
    final thin = Paint()
      ..color = headColor
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawLine(tongue, fork, thin)
      ..drawLine(fork, fork + const Offset(4, -3), thin)
      ..drawLine(fork, fork + const Offset(4, 3), thin);
  }

  void _drawPattern(
    Canvas canvas,
    ui.PathMetric line,
    _Macro macro,
    double from,
    double to,
    Paint paint,
  ) {
    if (macro == _Macro.carbs) return;
    const step = 10.0;
    for (var place = from + step / 2; place < to - 2; place += step) {
      final tangent = line.getTangentForOffset(place)!;
      if (macro == _Macro.fat) {
        canvas.drawCircle(tangent.position, 2.2, paint);
      } else {
        final across = Offset(-tangent.vector.dy, tangent.vector.dx);
        canvas.drawLine(
          tangent.position - across * (_thickness / 2 + 1),
          tangent.position + across * (_thickness / 2 + 1),
          Paint()
            ..color = paint.color
            ..strokeWidth = 2,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SnakePainter old) =>
      old.colors != colors ||
      old.onHero != onHero ||
      old.parts.length != parts.length ||
      [for (final (i, part) in parts.indexed) part != old.parts[i]]
          .contains(true);
}
