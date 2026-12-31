// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'nutrients.dart';

/// What somebody has eaten of something that as a [whole] has these values. A
/// day entry stores the whole and its size, so that the amount can still be
/// corrected (docs/DATA_FORMAT.md, "A day entry").
///
/// With [grams] they count, as a part of [wholeGrams]; otherwise [portions], as
/// a part of [wholePortions]. Where the size of the whole or both amounts are
/// missing the result is unknown, never nothing.
Nutrients eatenOf(
  Nutrients whole, {
  num? grams,
  num? wholeGrams,
  num? portions,
  num? wholePortions,
}) => switch ((grams, portions)) {
  (final grams?, _) => whole.scaled(grams, wholeGrams ?? 0),
  (null, final portions?) => whole.scaled(portions, wholePortions ?? 0),
  (null, null) => whole.scaled(0, 0),
};
