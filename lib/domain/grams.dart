// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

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
