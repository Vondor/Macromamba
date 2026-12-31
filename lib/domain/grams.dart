// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;

/// The smallest amount an ingredient can have. Less, and 0 in particular, is
/// not taken: the meal would look complete with something in it that isn't.
const leastGrams = 0.001;

/// One step up from [grams], for a button. The steps grow with the amount, and
/// each ends on a round number.
double moreGrams(double grams) {
  final step = _step(grams);
  return ((grams / step).floorToDouble() + 1) * step;
}

/// One step down from [grams], never to 0.
double lessGrams(double grams) {
  // At 100 the step is that of the amounts below.
  final step = _step(grams, isDown: true);
  final less = ((grams / step).ceilToDouble() - 1) * step;
  return less > 0 ? less : grams;
}

double _step(double grams, {bool isDown = false}) {
  for (final (below, step) in const [
    (20.0, 1.0),
    (100.0, 5.0),
    (500.0, 10.0),
    (2000.0, 50.0),
  ]) {
    if (grams < below || (isDown && grams == below)) return step;
  }
  return 100;
}

/// [grams] for [to] portions if they were for [from]. In thousandths of a gram,
/// and never less than the least that an ingredient can have. A third of 100 g
/// is stored as 33.333 g; three times that is 100 g again.
double scaledGrams(double grams, {required int from, required int to}) {
  if (from == to) return grams;
  final (above, below) = fractionOf((grams * 1000).round());
  return math.max(leastGrams, _tidy(above * to / (below * from)));
}

/// What so many [thousandths] stand for: a number with three decimals is most
/// likely a rounded fraction, 0.333 a third and 0.143 a seventh. Of all that
/// are rounded to it, the one with the smallest number below the line. Any other
/// number is exactly what it is.
(int above, int below) fractionOf(int thousandths) {
  if (thousandths % 10 != 0) {
    for (var below = 2; below < 1000; below++) {
      final above = (thousandths * below * 2 + 1000) ~/ 2000;
      if (above > 0 && (above * 2000 + below) ~/ (below * 2) == thousandths) {
        return (above, below);
      }
    }
  }
  return (thousandths, 1000);
}

/// [parts] together, without the noise that adding decimals leaves behind, such
/// as 0.30000000000000004.
double sumOfGrams(Iterable<double> parts) =>
    _tidy(parts.fold(0, (sum, part) => sum + part));

/// How much heavier than its ingredients a finished meal is. Negative if it is
/// lighter, 0 only if both weigh the same.
double gainedGrams({required double finished, required double ingredients}) =>
    _tidy(finished - ingredients);

/// To thousandths of a gram, the least that an ingredient can have.
double _tidy(double grams) => (grams * 1000).roundToDouble() / 1000;
