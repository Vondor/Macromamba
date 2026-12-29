// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';

/// Every text of the app. If a single word is wider than the place it has,
/// which happens with large text and long German or Polish words, this one
/// text gets smaller until the word fits, instead of being cut off or broken
/// in the middle.
///
/// It measures its place, so it cannot stand in an `IntrinsicHeight` or
/// `IntrinsicWidth`, and in a `Row` it needs an `Expanded` or `Flexible`.
class AppText extends StatelessWidget {
  const AppText(this.text, this.style, {super.key, this.color, this.align});

  final String text;
  final AppTextStyle style;

  /// [AppColors.ink] if not given.
  final Color? color;
  final TextAlign? align;

  @override
  Widget build(BuildContext context) {
    var shown = style.style.copyWith(color: color ?? context.colors.ink);
    if (MediaQuery.boldTextOf(context)) {
      shown = shown.copyWith(fontWeight: FontWeight.w700);
    }
    return LayoutBuilder(
      builder: (context, place) {
        return Text(
          text,
          textAlign: align,
          style: shown,
          textScaler: fitting(context, text, shown, place.maxWidth),
        );
      },
    );
  }

  /// The user's text size, or a smaller one if the longest word of [text] is
  /// wider than [width].
  static TextScaler fitting(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    final scaler = MediaQuery.textScalerOf(context);
    final widest = widestWord(context, text, style, scaler);
    return widest > width ? _Smaller(scaler, width / widest) : scaler;
  }

  /// The width of the longest word, which is the least width without a break
  /// inside a word.
  static double widestWord(
    BuildContext context,
    String text,
    TextStyle style,
    TextScaler scaler,
  ) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      locale: Localizations.maybeLocaleOf(context),
    )..layout();
    // One more, because the layout itself rounds.
    final width = painter.minIntrinsicWidth + 1;
    painter.dispose();
    return width;
  }
}

class _Smaller extends TextScaler {
  const _Smaller(this.whole, this.factor);

  final TextScaler whole;
  final double factor;

  @override
  double scale(double fontSize) => whole.scale(fontSize) * factor;

  @override
  // Still asked for by the framework in places.
  // ignore: deprecated_member_use
  double get textScaleFactor => whole.textScaleFactor * factor;

  @override
  bool operator ==(Object other) =>
      other is _Smaller && other.whole == whole && other.factor == factor;

  @override
  int get hashCode => Object.hash(whole, factor);
}
