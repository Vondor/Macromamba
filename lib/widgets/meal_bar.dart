// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/nutrition/energy_shares.dart';
import '../l10n/generated/app_texts.dart';
import 'app_text.dart';

/// What the parts of a chart stand for. They are told apart by their pattern
/// too, not only by colour: plain, dotted, striped, and crosses for what is
/// neither of the three.
enum Macro {
  carbs,
  fat,
  protein,

  /// The rest if nearly all of it is alcohol.
  alcohol,

  /// Any other rest.
  other;

  /// Those that every meal has numbers for.
  static const three = [carbs, fat, protein];

  Color color(AppColors colors, {required bool onHero}) => switch (this) {
    carbs => onHero ? colors.heroCarbs : colors.carbs,
    fat => onHero ? colors.heroFat : colors.fat,
    protein => onHero ? colors.heroProtein : colors.protein,
    alcohol || other => onHero ? colors.heroRest : colors.muted,
  };

  String name(AppTexts texts) => switch (this) {
    carbs => texts.carbs,
    fat => texts.fat,
    protein => texts.protein,
    alcohol => texts.alcohol,
    other => texts.otherCalories,
  };
}

/// What a chart draws: each share that is more than zero, in the order of
/// [Macro], together 1. Empty if there is nothing to draw.
///
/// One below [_leastDrawn] is drawn as large as that, or nobody would see it,
/// and the largest gives what it takes.
List<(Macro, double)> visibleShares(EnergyShares shares) {
  if (shares is! KnownShares) return const [];
  final parts = {
    Macro.carbs: shares.carbs,
    Macro.fat: shares.fat,
    Macro.protein: shares.protein,
    if (shares.isRestAlcohol)
      Macro.alcohol: shares.rest
    else
      Macro.other: shares.rest,
  }..removeWhere((_, share) => share == 0);
  final largest = parts.keys.reduce((a, b) => parts[a]! >= parts[b]! ? a : b);
  for (final MapEntry(key: macro, value: share) in parts.entries.toList()) {
    if (share >= _leastDrawn) continue;
    parts[macro] = _leastDrawn;
    parts[largest] = parts[largest]! - (_leastDrawn - share);
  }
  return [for (final MapEntry(:key, :value) in parts.entries) (key, value)];
}

const _leastDrawn = 0.01;

/// A mark of the pattern of [Macro.alcohol] and [Macro.other].
void drawCross(Canvas canvas, Offset middle, double reach, Color color) {
  final line = Paint()
    ..color = color
    ..strokeWidth = 1.6;
  for (final side in [-1.0, 1.0]) {
    final end = Offset(reach * side, reach);
    canvas.drawLine(middle - end, middle + end, line);
  }
}

/// A snake whose body shows how the calories split between carbohydrates, fat,
/// protein and the rest, from the tail on. The head shows nothing, so it has
/// no part's colour: it would make the last part look larger.
///
/// It is the same grey snake if a share is unknown and if there is nothing, or
/// only traces, to share, and it says nothing to a screen reader. The words for
/// all of that come from [MealChartView].
class MealSnake extends StatelessWidget {
  const MealSnake(this.shares, {super.key, this.onHero = false});

  final EnergyShares shares;

  /// It stands in a hero box.
  final bool onHero;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: AlignmentDirectional.centerStart,
    child: CustomPaint(
      size: const Size(300, 40),
      painter: _SnakePainter(
        parts: visibleShares(shares),
        colors: context.colors,
        onHero: onHero,
      ),
    ),
  );
}

/// The app's sign: the snake beside the name. It shows no meal, so its parts
/// are always the same, and a screen reader does not stop at it.
class AppSign extends StatelessWidget {
  const AppSign({super.key});

  static const _parts = [
    (Macro.carbs, 0.41),
    (Macro.fat, 0.35),
    (Macro.protein, 0.24),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.hero,
          borderRadius: const BorderRadius.all(AppSizes.buttonRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 110,
                child: FittedBox(
                  child: CustomPaint(
                    size: const Size(184, 40),
                    painter: _SnakePainter(
                      parts: _parts,
                      colors: colors,
                      onHero: true,
                      hasColouredHead: true,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSizes.smallGap),
              Flexible(
                // A name, so it is not translated.
                child: AppText(
                  'Macromamba',
                  AppTextStyle.switchTitle,
                  color: colors.onHero,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The three amounts with their names side by side, for the snake and where
/// there is no chart. The texts come from `AppTexts.shownAmount`.
class MacroNumbers extends StatelessWidget {
  const MacroNumbers({
    super.key,
    required this.carbs,
    required this.fat,
    required this.protein,
    this.rest,
    this.onHero = false,
  });

  final String carbs;
  final String fat;
  final String protein;

  /// A fourth one: [Macro.alcohol], or [Macro.other] without an amount.
  final (Macro, String?)? rest;
  final bool onHero;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final nameStyle = AppTextStyle.macroName.style;
    final nameHeight =
        MediaQuery.textScalerOf(context).scale(nameStyle.fontSize!) *
        nameStyle.height!;
    final all = [
      (Macro.carbs, carbs),
      (Macro.fat, fat),
      (Macro.protein, protein),
      ?rest,
    ];
    final parts = [
      for (final (macro, amount) in all)
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  MacroDot(macro, onHero: onHero),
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
                          macro.name(texts),
                          AppTextStyle.macroName,
                          color: onHero ? colors.onHero : colors.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              if (amount != null)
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
      for (final (macro, amount) in all)
        math.max(
          MacroDot.size +
              _dotGap +
              needed(macro.name(texts), AppTextStyle.macroName),
          // In one line: "less than 1 g" in three is hard to read.
          needed(
            (amount ?? '').replaceAll(' ', '\u00a0'),
            AppTextStyle.macroNumber,
          ),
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

  static const _dotGap = 6.0;
}

Color _surface(AppColors colors, {required bool onHero}) =>
    onHero ? colors.hero : colors.background;

/// The mark beside a name, in the colour and pattern of its part.
class MacroDot extends StatelessWidget {
  const MacroDot(this.macro, {super.key, this.onHero = false});

  final Macro macro;
  final bool onHero;

  static const size = 14.0;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size.square(size),
    painter: _DotPainter(macro, context.colors, onHero: onHero),
  );
}

class _DotPainter extends CustomPainter {
  const _DotPainter(this.macro, this.colors, {required this.onHero});

  final Macro macro;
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
      case Macro.carbs:
        break;
      case Macro.fat:
        canvas.drawCircle(whole.center, 2.4, mark);
      case Macro.protein:
        for (final x in [0.33, 0.67]) {
          canvas.drawRect(
            Rect.fromLTWH(size.width * x - 1, 0, 2, size.height),
            mark,
          );
        }
      case Macro.alcohol || Macro.other:
        drawCross(canvas, whole.center, 2.8, mark.color);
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
    this.hasColouredHead = false,
  });

  /// From the tail to the head. Empty: a snake without colours.
  final List<(Macro, double)> parts;
  final AppColors colors;
  final bool onHero;

  /// The head has the colour of the last part. Only for the sign, whose parts
  /// say nothing.
  final bool hasColouredHead;

  static const _thickness = 15.0;

  /// As much of the end of the body lies below the head.
  static const _belowHead = 5.0;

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
    // The parts share what the head leaves in sight.
    final whole = line.length - (hasColouredHead ? 0 : _belowHead);
    if (parts.isEmpty) draw(0, line.length, empty);
    var from = 0.0;
    for (final (macro, share) in parts) {
      final to = from + share * whole;
      final color = macro.color(colors, onHero: onHero);
      if (hasColouredHead) headColor = color;
      // A narrow gap to the next part, narrower still beside a small one.
      final gap = math.min(1.0, (to - from) / 5);
      draw(from == 0 ? 0 : from + gap, to - gap, color);
      _drawPattern(canvas, line, macro, from, to, surface);
      from = to;
    }
    if (parts.isNotEmpty) draw(whole, line.length, headColor);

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
    Macro macro,
    double from,
    double to,
    Paint paint,
  ) {
    if (macro == Macro.carbs) return;
    const step = 10.0;
    for (var place = from + step / 2; place < to - 2; place += step) {
      final tangent = line.getTangentForOffset(place)!;
      if (macro == Macro.fat) {
        canvas.drawCircle(tangent.position, 2.2, paint);
      } else if (macro != Macro.protein) {
        drawCross(canvas, tangent.position, 2.4, paint.color);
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
      old.hasColouredHead != hasColouredHead ||
      !listEquals(old.parts, parts);
}
