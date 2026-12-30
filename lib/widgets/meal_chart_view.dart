// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../app/meal_chart.dart';
import '../app/theme.dart';
import '../domain/nutrition/energy_shares.dart';
import '../l10n/generated/app_texts.dart';
import 'app_text.dart';
import 'meal_bar.dart';

/// Where the calories of a meal come from, as the [chart] the user has chosen,
/// with the amounts of carbohydrates, fat and protein. For a hero box.
///
/// The parts are shares of the calories while the numbers are grams, so the
/// line above says what is shown. A rest that counts is a fourth part: alcohol
/// with its grams, or "Other" without any, because grams of fibre and acids
/// together say nothing. Without shares there are words instead: a missing
/// value never looks like a meal with nothing in it.
///
/// A screen reader reads one sentence about the shares, then each name with
/// its amount. The drawing itself says nothing.
class MealChartView extends StatelessWidget {
  const MealChartView(
    this.chart, {
    super.key,
    required this.shares,
    required this.carbs,
    required this.fat,
    required this.protein,
    this.alcohol,
  });

  final MealChart chart;
  final EnergyShares shares;

  /// The amounts, from `AppTexts.shownAmount`.
  final String carbs;
  final String fat;
  final String protein;

  /// Shown only if it has a part.
  final String? alcohol;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.onHero;
    final parts = visibleShares(shares);
    final amounts = {
      Macro.carbs: carbs,
      Macro.fat: fat,
      Macro.protein: protein,
      for (final (macro, _) in parts)
        if (!Macro.three.contains(macro))
          macro: macro == Macro.alcohol ? alcohol : null,
    };
    // Without parts the line would begin a sentence that never ends.
    final line = shares is KnownShares ? texts.caloriesFrom : null;
    final instead = switch (shares) {
      KnownShares() => null,
      SharesUnknown() => texts.sharesUnknown,
      NothingToShare() => texts.mealBarNothing,
      OnlyTracesToShare() => texts.mealBarTraces,
    };
    // Whichever comes first is read as the whole sentence.
    Widget spoken(Widget child, {required bool isFirst}) => isFirst
        ? Semantics(
            container: true,
            label: _sentence(texts, shares),
            excludeSemantics: true,
            child: child,
          )
        : ExcludeSemantics(child: child);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        if (line != null)
          spoken(AppText(line, AppTextStyle.note, color: color), isFirst: true),
        if (instead != null)
          spoken(
            chart == MealChart.bar
                ? _EmptyBar(instead)
                : AppText(instead, AppTextStyle.label, color: color),
            isFirst: line == null,
          ),
        ...switch (chart) {
          MealChart.bar => [_Bar(parts, amounts)],
          MealChart.plate => [_Plate(parts, amounts)],
          MealChart.bowl => [_Bowl(parts, amounts)],
          MealChart.snake => [
            MealSnake(shares, onHero: true),
            MacroNumbers(
              carbs: carbs,
              fat: fat,
              protein: protein,
              rest: [
                for (final MapEntry(:key, :value) in amounts.entries)
                  if (!Macro.three.contains(key)) (key, value),
              ].firstOrNull,
              onHero: true,
            ),
          ],
        },
      ],
    );
  }

  static String _sentence(AppTexts texts, EnergyShares shares) {
    switch (shares) {
      case KnownShares(
        :final carbs,
        :final fat,
        :final protein,
        :final rest,
        :final traces,
      ):
        // Never 0 % for something that is in there.
        String percent(double share, {required bool isTraces}) {
          final percent = (share * 100).round();
          return percent == 0 && (share > 0 || isTraces)
              ? texts.lessThan(texts.percent('1'))
              : texts.percent('$percent');
        }
        final c = percent(carbs, isTraces: traces.carbs);
        final f = percent(fat, isTraces: traces.fat);
        final p = percent(protein, isTraces: traces.protein);
        if (rest == 0) return texts.mealBar(c, f, p);
        final r = percent(rest, isTraces: false);
        return shares.isRestAlcohol
            ? texts.mealBarAlcohol(c, f, p, r)
            : texts.mealBarOther(c, f, p, r);
      case NothingToShare():
        return texts.mealBarNothing;
      case OnlyTracesToShare():
        return texts.mealBarTraces;
      case SharesUnknown():
        return texts.sharesUnknown;
    }
  }
}

typedef _Parts = List<(Macro, double)>;

/// Null: there is no number that says anything.
typedef _Amounts = Map<Macro, String?>;

/// How wide [text] is on one line, and how high that line is.
Size _lineSize(BuildContext context, String text, AppTextStyle style) {
  final scaler = MediaQuery.textScalerOf(context);
  final shown = MediaQuery.boldTextOf(context)
      ? style.style.copyWith(fontWeight: FontWeight.w700)
      : style.style;
  return Size(
    AppText.widestWord(context, text.replaceAll(' ', '\u00a0'), shown, scaler),
    // The layout rounds each line up.
    (scaler.scale(style.size) * shown.height!).ceilToDouble(),
  );
}

/// The names with their amounts below each other: name and amount on one line,
/// or for all of them the amount below the name if one line is too narrow.
class _MacroList extends StatelessWidget {
  const _MacroList(
    this.amounts, {
    required this.isOneLine,
    this.rowHeight,
    this.withoutDot = const {},
  });

  final _Amounts amounts;
  final bool isOneLine;

  /// If given, the rows follow each other without a gap.
  final double? rowHeight;

  /// Those that a line leads to.
  final Set<Macro> withoutDot;

  static const _nameStyle = AppTextStyle.macroName;
  static const _amountStyle = AppTextStyle.boxTitle;
  static const _gap = AppSizes.smallGap;

  /// The width for one line, the width for two, and the heights of the name
  /// and of both.
  static ({
    double one,
    double two,
    double nameHigh,
    double oneHigh,
    double twoHigh,
  })
  measure(BuildContext context, _Amounts amounts, {bool hasDots = true}) {
    final texts = AppTexts.of(context);
    var one = 0.0, two = 0.0, nameHigh = 0.0, oneHigh = 0.0, twoHigh = 0.0;
    for (final MapEntry(key: macro, value: amount) in amounts.entries) {
      final name = _lineSize(context, macro.name(texts), _nameStyle);
      final number = _lineSize(context, amount ?? '', _amountStyle);
      one = math.max(one, name.width + _gap + number.width);
      two = math.max(two, math.max(name.width, number.width));
      nameHigh = name.height;
      oneHigh = math.max(name.height, number.height);
      twoHigh = name.height + number.height;
    }
    final dot = hasDots ? MacroDot.size + _gap : 0.0;
    return (
      one: one + dot,
      two: two + dot,
      nameHigh: nameHigh,
      oneHigh: oneHigh,
      twoHigh: twoHigh,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final color = context.colors.onHero;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: rowHeight == null ? _gap : 0,
      children: [
        for (final MapEntry(key: macro, value: amount) in amounts.entries)
          MergeSemantics(
            child: SizedBox(
              height: rowHeight,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (!withoutDot.contains(macro)) ...[
                        MacroDot(macro, onHero: true),
                        const SizedBox(width: _gap),
                      ],
                      Expanded(
                        child: AppText(
                          macro.name(texts),
                          _nameStyle,
                          color: color,
                        ),
                      ),
                      if (isOneLine && amount != null) ...[
                        const SizedBox(width: _gap),
                        SizedBox(
                          width: _lineSize(context, amount, _amountStyle).width,
                          child: AppText(
                            amount,
                            _amountStyle,
                            color: color,
                            align: TextAlign.end,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (!isOneLine && amount != null)
                    Padding(
                      padding: EdgeInsets.only(
                        left: withoutDot.contains(macro)
                            ? 0
                            : MacroDot.size + _gap,
                      ),
                      child: AppText(amount, _amountStyle, color: color),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// The list over the whole width, below a drawing.
class _ListBelow extends StatelessWidget {
  const _ListBelow(this.amounts);

  final _Amounts amounts;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, place) => _MacroList(
      amounts,
      isOneLine: _MacroList.measure(context, amounts).one <= place.maxWidth,
    ),
  );
}

/// Name and amount stand on each part. If one of them does not fit, all stand
/// below a bar without words.
class _Bar extends StatelessWidget {
  const _Bar(this.parts, this.amounts);

  final _Parts parts;
  final _Amounts amounts;

  static const _radius = Radius.circular(12);
  static const _gap = 3.0;
  static const _side = 10.0;
  static const _strip = 14.0;
  static const _nameStyle = AppTextStyle.label;
  static const _amountStyle = AppTextStyle.macroNumber;

  /// What the gaps leave is split by the shares.
  static List<double> widths(_Parts parts, double width) => [
    for (final (_, share) in parts) share * (width - _gap * (parts.length - 1)),
  ];

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, place) {
      if (parts.isEmpty) return _ListBelow(amounts);
      final texts = AppTexts.of(context);
      final colors = context.colors;
      final wide = widths(parts, place.maxWidth);
      // One that is not in there has no part that could name it.
      var fits = parts.length == amounts.length;
      var high = 0.0;
      for (final (index, (macro, _)) in parts.indexed) {
        final name = _lineSize(context, macro.name(texts), _nameStyle);
        final amount = _lineSize(context, amounts[macro] ?? '', _amountStyle);
        if (math.max(name.width, amount.width) + _side * 1.5 > wide[index]) {
          fits = false;
        }
        high = name.height + amount.height;
      }
      if (!fits) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.smallGap,
          children: [
            ClipRRect(
              borderRadius: const BorderRadius.all(_radius),
              child: CustomPaint(
                size: Size(place.maxWidth, 28),
                painter: _BarPainter(parts, colors),
              ),
            ),
            _ListBelow(amounts),
          ],
        );
      }
      return ClipRRect(
        borderRadius: const BorderRadius.all(_radius),
        child: SizedBox(
          height: high + 23,
          child: Row(
            spacing: _gap,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, (macro, _)) in parts.indexed)
                SizedBox(
                  key: ValueKey(macro),
                  width: wide[index],
                  child: ColoredBox(
                    color: macro.color(colors, onHero: true),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: MergeSemantics(
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: _side,
                                top: 5,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppText(
                                    macro.name(texts),
                                    _nameStyle,
                                    color: colors.onHeroPart,
                                  ),
                                  if (amounts[macro] case final amount?)
                                    AppText(
                                      amount,
                                      _amountStyle,
                                      color: colors.onHeroPart,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        CustomPaint(
                          size: Size(wide[index], _strip),
                          painter: _BarPainter([(macro, 1)], colors),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The frame of the bar with words instead of parts.
class _EmptyBar extends StatelessWidget {
  const _EmptyBar(this.words);

  final String words;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.heroPlate,
        border: Border.all(color: colors.onHero, width: AppSizes.border),
        borderRadius: const BorderRadius.all(_Bar._radius),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 12),
        child: Center(
          child: AppText(
            words,
            AppTextStyle.macroName,
            color: colors.onHero,
            align: TextAlign.center,
          ),
        ),
      ),
    );
  }
}

/// Fork, plate and knife, with the parts on the plate.
class _Plate extends StatelessWidget {
  const _Plate(this.parts, this.amounts);

  final _Parts parts;
  final _Amounts amounts;

  static const _size = Size(162, 132);

  @override
  Widget build(BuildContext context) {
    final picture = CustomPaint(
      size: _size,
      painter: _PlatePainter(parts, context.colors),
    );
    return LayoutBuilder(
      builder: (context, place) {
        final list = _MacroList.measure(context, amounts);
        final beside = place.maxWidth - _size.width - AppSizes.gap;
        return context.hasLargeText || list.two > beside
            ? _Below(picture: picture, amounts: amounts)
            : Row(
                children: [
                  picture,
                  const SizedBox(width: AppSizes.gap),
                  Expanded(
                    child: _MacroList(amounts, isOneLine: list.one <= beside),
                  ),
                ],
              );
      },
    );
  }
}

/// A picture with the list below it.
class _Below extends StatelessWidget {
  const _Below({required this.picture, required this.amounts});

  final Widget picture;
  final _Amounts amounts;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSizes.gap,
    children: [
      Align(alignment: AlignmentDirectional.centerStart, child: picture),
      _ListBelow(amounts),
    ],
  );
}

/// A bowl filled in layers, with a line from each to its name. A snake looks
/// over the rim; it has one colour, because it shows nothing.
class _Bowl extends StatelessWidget {
  const _Bowl(this.parts, this.amounts);

  final _Parts parts;
  final _Amounts amounts;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return LayoutBuilder(
      builder: (context, place) {
        final hasLines = parts.isNotEmpty;
        final list = _MacroList.measure(
          context,
          amounts,
          // One without a layer has a dot.
          hasDots: parts.length < amounts.length,
        );
        const start = _BowlPainter.linesEnd + 5;
        final beside = place.maxWidth - start;
        if (context.hasLargeText || list.two > beside) {
          return _Below(
            picture: CustomPaint(
              size: _BowlPainter.size,
              painter: _BowlPainter(parts, colors),
            ),
            amounts: amounts,
          );
        }
        final isOneLine = list.one <= beside;
        final rowHeight = math.max(
          34.0,
          isOneLine ? list.oneHigh : list.twoHigh + 5,
        );
        final height = math.max(
          _BowlPainter.size.height,
          rowHeight * amounts.length,
        );
        final top = height - rowHeight * amounts.length;
        // The middle of the name in its row.
        double toName(Macro macro) => isOneLine || amounts[macro] == null
            ? rowHeight / 2
            : (rowHeight - list.twoHigh + list.nameHigh) / 2;
        final size = Size(place.maxWidth, height);
        return CustomPaint(
          size: size,
          painter: _BowlPainter(
            parts,
            colors,
            lineTo: {
              if (hasLines)
                for (final (index, macro) in amounts.keys.indexed)
                  macro: top + rowHeight * index + toName(macro),
            },
          ),
          child: SizedBox.fromSize(
            size: size,
            child: Padding(
              padding: EdgeInsets.only(left: start, top: top),
              child: _MacroList(
                amounts,
                isOneLine: isOneLine,
                rowHeight: rowHeight,
                withoutDot: {for (final (macro, _) in parts) macro},
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Fills [shape] with the colour and the pattern of [macro].
void _fill(Canvas canvas, ui.Path shape, Macro macro, AppColors colors) {
  final place = shape.getBounds();
  final mark = Paint()..color = colors.hero;
  canvas
    ..drawPath(shape, Paint()..color = macro.color(colors, onHero: true))
    ..save()
    ..clipPath(shape);
  switch (macro) {
    case Macro.carbs:
      break;
    case Macro.fat:
      const step = 11.0;
      for (var y = place.top + step / 2; y < place.bottom + 3; y += step) {
        for (var x = place.left + step / 2; x < place.right + 3; x += step) {
          canvas.drawCircle(Offset(x, y), 2.2, mark);
        }
      }
    case Macro.protein:
      for (var x = place.left + 3.5; x < place.right; x += 9) {
        canvas.drawRect(Rect.fromLTWH(x, place.top, 2, place.height), mark);
      }
    case Macro.alcohol || Macro.other:
      const step = 11.0;
      for (var y = place.top + step / 2; y < place.bottom + 3; y += step) {
        for (var x = place.left + step / 2; x < place.right + 3; x += step) {
          drawCross(canvas, Offset(x, y), 2.4, mark.color);
        }
      }
  }
  canvas.restore();
}

/// Draws only [parts], in the colours of a hero box.
abstract class _PartsPainter extends CustomPainter {
  const _PartsPainter(this.parts, this.colors);

  final _Parts parts;
  final AppColors colors;

  Paint line(double width) => Paint()
    ..color = colors.onHero
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  bool shouldRepaint(covariant _PartsPainter old) =>
      old.colors != colors || !listEquals(old.parts, parts);
}

class _BarPainter extends _PartsPainter {
  const _BarPainter(super.parts, super.colors);

  @override
  void paint(Canvas canvas, Size size) {
    var left = 0.0;
    for (final (index, width) in _Bar.widths(parts, size.width).indexed) {
      final part = Rect.fromLTWH(left, 0, width, size.height);
      _fill(canvas, ui.Path()..addRect(part), parts[index].$1, colors);
      left += width + _Bar._gap;
    }
  }
}

class _PlatePainter extends _PartsPainter {
  const _PlatePainter(super.parts, super.colors);

  static const _middle = Offset(80, 66);
  static const _radius = 48.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..drawCircle(_middle, 64, Paint()..color = colors.heroPlate)
      ..drawCircle(_middle, 64, line(2.5));
    final whole = Rect.fromCircle(center: _middle, radius: _radius);
    if (parts.isEmpty) {
      canvas.drawCircle(
        _middle,
        _radius,
        line(2)..color = colors.onHero.withValues(alpha: 0.6),
      );
    } else if (parts.length == 1) {
      _fill(canvas, ui.Path()..addOval(whole), parts.single.$1, colors);
    } else {
      // Where each begins, and how much of the rim it has.
      final wedges = <(double, double)>[];
      var angle = -math.pi / 2;
      for (final (macro, share) in parts) {
        final sweep = share * 2 * math.pi;
        final part = ui.Path()
          ..moveTo(_middle.dx, _middle.dy)
          ..arcTo(whole, angle, sweep, false)
          ..close();
        _fill(canvas, part, macro, colors);
        wedges.add((angle, sweep * _radius));
        angle += sweep;
      }
      // Thinner beside a narrow part, so that it does not vanish below them.
      for (final (index, (edge, wide)) in wedges.indexed) {
        final (_, before) = wedges[index == 0 ? wedges.length - 1 : index - 1];
        canvas.drawLine(
          _middle,
          _middle + Offset.fromDirection(edge, _radius),
          line(math.min(2, math.min(wide, before) / 6))
            ..strokeCap = StrokeCap.butt
            ..color = colors.heroPlate,
        );
      }
    }
    final cutlery = line(2.6);
    canvas
      ..drawPath(
        ui.Path()
          ..moveTo(3, 30)
          ..lineTo(3, 44)
          ..arcToPoint(
            const Offset(13, 44),
            radius: const Radius.circular(5),
            clockwise: false,
          )
          ..lineTo(13, 30)
          ..moveTo(8, 30)
          ..lineTo(8, 104),
        cutlery,
      )
      ..drawPath(
        ui.Path()
          ..moveTo(152, 104)
          ..lineTo(152, 30)
          ..relativeCubicTo(6, 6, 7, 22, 5, 38)
          ..relativeLineTo(-5, 0),
        cutlery,
      );
  }
}

class _BowlPainter extends _PartsPainter {
  const _BowlPainter(super.parts, super.colors, {this.lineTo = const {}});

  /// How far down the name of each part stands.
  final Map<Macro, double> lineTo;

  static const size = Size(146, 128);
  static const linesEnd = 173.0;

  /// The inside of the bowl.
  static const _top = 34.0;
  static const _depth = 84.0;
  static const _middle = 73.0;
  static const _outline = 3.0;

  /// Half the width of the bowl at [depth] below its rim.
  static double _half(double depth) =>
      66 *
      (0.38 + 0.62 * math.sqrt(math.max(0, 1 - math.pow(depth / _depth, 2.6))));

  /// Down to where each part reaches. The bowl gets narrower, so a layer is
  /// higher the lower it lies: the area is the share, not the height. Counted
  /// is what the outline leaves in sight.
  static List<double> _depths(_Parts parts) {
    const steps = 840;
    const edge = _outline / 2;
    double at(int step) => (_depth - edge) * step / steps;
    var whole = 0.0;
    for (var i = 0; i < steps; i++) {
      whole += _half(at(i)) - edge;
    }
    final depths = <double>[];
    var wanted = 0.0, filled = 0.0, step = 0;
    for (final (_, share) in parts.take(math.max(0, parts.length - 1))) {
      wanted += share * whole;
      while (filled < wanted && step < steps) {
        filled += _half(at(step++)) - edge;
      }
      depths.add(at(step));
    }
    return [...depths, _depth];
  }

  static ui.Path _between(double from, double to, {bool isOpen = false}) {
    Offset at(int i, int side) {
      final depth = from + (to - from) * i / 40;
      return Offset(_middle + side * _half(depth), _top + depth);
    }

    return ui.Path()..addPolygon([
      for (var i = 0; i <= 40; i++) at(i, -1),
      for (var i = 40; i >= 0; i--) at(i, 1),
    ], !isOpen);
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // The rows beside it may be higher.
    final down = math.max(0.0, (size.height - _BowlPainter.size.height) / 2);
    canvas.translate(0, down);
    final steam = line(2.8)..color = colors.onHero.withValues(alpha: 0.75);
    for (final x in [47.0, 67.0]) {
      canvas.drawPath(
        ui.Path()
          ..moveTo(x, 24)
          ..relativeCubicTo(-5, -6, 5, -10, 0, -17),
        steam,
      );
    }
    _drawGuest(canvas);

    final whole = _between(0, _depth);
    if (parts.isEmpty) {
      canvas.drawPath(whole, Paint()..color = colors.heroPlate);
    }
    var from = 0.0;
    final leads = <Macro, Offset>{};
    for (final (index, to) in _depths(parts).indexed) {
      if (parts.isEmpty) break;
      final macro = parts[index].$1;
      // A narrow gap between two, narrower still if the layer is thin. Both
      // give half of it.
      final gap = math.min(0.6, (to - from) / 8);
      final shape = _between(
        index == 0 ? 0 : from + gap,
        index == parts.length - 1 ? _depth : to - gap,
      );
      _fill(canvas, shape, macro, colors);
      final middle = (from + to) / 2;
      leads[macro] = Offset(_middle + _half(middle) + 4, _top + middle);
      from = to;
    }
    canvas
      // The rim lies above the first layer, not on it.
      ..drawPath(_between(0, _depth, isOpen: true), line(_outline))
      ..drawLine(const Offset(3, 31.5), const Offset(143, 31.5), line(5))
      ..drawLine(
        const Offset(49, _top + _depth + 5),
        const Offset(97, _top + _depth + 5),
        line(6),
      );
    for (final MapEntry(key: macro, value: lead) in leads.entries) {
      if (lineTo[macro] case final y?) {
        canvas.drawPath(
          ui.Path()
            ..moveTo(lead.dx, lead.dy)
            ..lineTo(linesEnd - 10, y - down)
            ..lineTo(linesEnd, y - down),
          line(1.8),
        );
      }
    }
    canvas.restore();
  }

  void _drawGuest(Canvas canvas) {
    final skin = Paint()..color = colors.onHero;
    canvas
      ..drawPath(
        ui.Path()
          ..moveTo(99, 33)
          ..cubicTo(100, 14, 107, 9, 117, 12),
        line(10),
      )
      ..drawOval(
        Rect.fromCenter(center: const Offset(120, 13), width: 24, height: 17),
        skin,
      )
      ..drawCircle(const Offset(123, 10.5), 2.2, Paint()..color = colors.hero)
      ..drawPath(
        ui.Path()
          ..moveTo(131, 14)
          ..lineTo(137, 14)
          ..lineTo(141, 11)
          ..moveTo(137, 14)
          ..lineTo(141, 17),
        line(2),
      );
  }

  @override
  bool shouldRepaint(_BowlPainter old) =>
      super.shouldRepaint(old) || !mapEquals(old.lineTo, lineTo);
}
