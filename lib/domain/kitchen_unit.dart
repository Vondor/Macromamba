// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'grams.dart';
import 'typed_number.dart';
import 'units.dart';

/// How somebody measures without scales. The names stand in the database, in
/// the list of kitchen weights and in the file to take along
/// (docs/DATA_FORMAT.md): never rename one. The app shows them in this order.
enum KitchenUnit {
  piece,
  slice,
  clove,
  teaspoon,
  tablespoon,
  cup,
  can,
  pack;

  /// Null for a word that is none of these, such as `g`.
  static KitchenUnit? named(String word) => values.asNameMap()[word];

  /// The one that a cook most likely means who has not said it yet, for a food
  /// that can be entered in [units]; null if there are none. A food that also
  /// comes by the teaspoon, such as oil or flour, goes into a pot by the
  /// tablespoon, but rice, milk or lentils by the cup.
  static KitchenUnit? likeliest(Iterable<KitchenUnit> units) => [
    piece, can, slice, clove, //
    if (!units.contains(teaspoon)) cup,
    tablespoon, teaspoon, cup, pack,
  ].where(units.contains).firstOrNull;
}

/// What one of a unit is, where its name leaves that open: a "piece" of melon is
/// a whole one, without its peel. The names stand in the list of kitchen
/// weights (docs/FOOD_DATA.md).
enum SizeNote {
  whole,
  stalk,
  leaf,
  scoop,
  square,
  forOneBurger,
  likeFrozen,
  eighth,
  likePita,
  largeLoaf,
  noPeel(isOfFood: true),
  noShell(isOfFood: true),
  noStone(isOfFood: true),
  noBones(isOfFood: true),
  noCob(isOfFood: true);

  const SizeNote({this.isOfFood = false});

  /// Whether it says what is weighed, so that it holds for the user's own
  /// weight too. The others describe the size that we have in mind.
  final bool isOfFood;
}

/// Whether [count] of a [unit], [grams] together, are more than a kitchen
/// takes, so that somebody most likely typed grams: 20 spoons or cloves, or 20
/// of anything else that weigh more than 2 kg. The limit is our own choice.
bool isMeantAsGrams(KitchenUnit unit, KitchenCount count, double grams) =>
    count.thousandths >= 20 * 1000 &&
    (switch (unit) {
          KitchenUnit.teaspoon ||
          KitchenUnit.tablespoon ||
          KitchenUnit.clove => true,
          _ => false,
        } ||
        grams > 2000);

/// The same for a number that takes the place of [before], which belongs to a
/// meal for so many [portions]. A recipe for 21 has 21 spoons of oil, and nobody
/// who makes 22 of them means grams. Not if there were a lot for a single
/// portion too, nor for more than twice as many.
bool isNewlyMeantAsGrams(
  KitchenUnit unit,
  KitchenCount count,
  double grams, {
  required KitchenCount before,
  required double gramsBefore,
  required int portions,
}) {
  if (!isMeantAsGrams(unit, count, grams)) return false;
  final isUsual =
      isMeantAsGrams(unit, before, gramsBefore) &&
      !isMeantAsGrams(
        unit,
        before.scaled(from: portions, to: 1)!,
        gramsBefore / portions,
      );
  return !isUsual || count.thousandths > before.thousandths * 2;
}

/// How many pieces or spoons, to a thousandth. Counted in whole thousandths, so
/// that half an onion is exactly half of one.
extension type const KitchenCount._(int thousandths) {
  const KitchenCount.whole(int count) : thousandths = count * 1000;

  static const one = KitchenCount._(1000);
  static const half = KitchenCount._(500);
  static const quarter = KitchenCount._(250);

  /// So many can be entered. More is a slip of the finger.
  static const most = 99999;

  /// A stored or typed number, or null if it is none that can be entered.
  static KitchenCount? of(num count) {
    if (!(count > 0 && count <= most)) return null;
    final it = KitchenCount._((count * 1000).round());
    return it.thousandths > 0 ? it : null;
  }

  /// What somebody typed, with "½", "¼" and "¾" as the app writes them, and
  /// "1/2" or "1 1/2" as a keyboard does. As a [TypedNumber], so that the field
  /// can say what is wrong with it. For [written] see there.
  static TypedNumber read(String text, {String? written}) {
    final typed = text.trim();
    final (whole, part) = switch ((
      _withSign.firstMatch(typed),
      _withSlash.firstMatch(typed),
    )) {
      (final it?, _) => (it[1]!, const {'¼': 250, '½': 500, '¾': 750}[it[2]]!),
      (_, final it?) => (
        it[1] ?? '',
        (int.parse(it[2]!) * 1000 / int.parse(it[3]!)).round(),
      ),
      _ => (null, 0),
    };
    if (whole == null) {
      return TypedNumber.read(text, written: written).upTo(most);
    }
    if (whole.length > 5) return const NumberTooLong();
    final all = (int.tryParse(whole) ?? 0) * 1000 + part;
    // The fourth decimal keeps it from looking like thousands.
    final decimals = '${all % 1000}'.padLeft(3, '0');
    return TypedNumber.read('${all ~/ 1000}.${decimals}0').upTo(most);
  }

  static final _withSign = RegExp(r'^([0-9]*)\s*([¼½¾])$');

  /// Not "11/2", which could be 1½ with a forgotten space.
  static final _withSlash = RegExp(
    r'^(?:([0-9]+)\s+)?([1-9])\s*[/\u2044]\s*([1-9][0-9]?)$',
  );

  bool get isWhole => thousandths % 1000 == 0;

  /// For the store and for showing it, never to count with.
  num get number => isWhole ? thousandths ~/ 1000 : thousandths / 1000;

  /// As many for [to] portions if these are for [from], or null if that is more
  /// than can be entered.
  KitchenCount? scaled({required int from, required int to}) {
    if (from == to) return this;
    final (above, below) = fractionOf(thousandths);
    final (many, of) = (1000 * above * to, below * from);
    final it = (many * 2 + of) ~/ (of * 2);
    return it > most * 1000 ? null : KitchenCount._(it > 0 ? it : 1);
  }

  /// One step up, for a button: quarter, half, one, and on by whole ones.
  KitchenCount get more => thousandths < 250
      ? quarter
      : thousandths < 500
      ? half
      : thousandths < most * 1000
      ? KitchenCount.whole(thousandths ~/ 1000 + 1)
      : this;

  /// One step down, never to nothing.
  KitchenCount get less => thousandths > 1000
      ? KitchenCount.whole((thousandths - 1) ~/ 1000)
      : thousandths > 500
      ? half
      : thousandths > 250
      ? quarter
      : this;
}

/// What somebody entered instead of grams: "2 tablespoons". The grams stand
/// beside it wherever it is stored, and only they are calculated with.
final class Entered {
  const Entered(this.unit, this.count);

  final KitchenUnit unit;
  final KitchenCount count;

  /// What the columns `amount` and `unit` say, or null if they say grams or
  /// something that this version does not know. Then the grams beside them are
  /// shown.
  static Entered? ofStored(num? amount, String word) {
    final unit = KitchenUnit.named(word);
    final count = amount == null ? null : KitchenCount.of(amount);
    return unit == null || count == null ? null : Entered(unit, count);
  }

  /// Null if there would be more than can be entered; the grams say it then.
  /// For somebody who has other [units], a plain number of those stays one.
  Entered? scaled({
    required int from,
    required int to,
    Units units = Units.standard,
  }) => switch (units.scaledCount(unit, count, from: from, to: to)) {
    final count? => Entered(unit, count),
    null => null,
  };

  @override
  bool operator ==(Object other) =>
      other is Entered && other.unit == unit && other.count == count;

  @override
  int get hashCode => Object.hash(unit, count);

  /// The same for two only if they are the same.
  @override
  String toString() => '${count.number} ${unit.name}';
}

/// The columns `amount`, `unit` and `grams` of an ingredient.
Map<String, Object?> amountColumns(double grams, Entered? entered) => {
  'amount': entered == null ? grams : entered.count.number,
  'unit': entered?.unit.name ?? 'g',
  'grams': grams,
};

/// So much can one piece or spoon weigh, in grams.
const mostUnitGrams = 99999.0;

/// What [count] of something weigh of which one weighs [gramsOfOne]. Worked out
/// in whole thousandths of a gram, half of one rounded up. 0 if it is less than
/// that, which no meal takes.
double gramsOfCount(KitchenCount count, double gramsOfOne) =>
    (count.thousandths * _milligrams(gramsOfOne) + 500) ~/ 1000 / 1000;

/// How many of which one weighs [gramsOfOne] are [grams], to the next thousandth,
/// but never none, and no more than a field takes.
KitchenCount countOfGrams(double grams, double gramsOfOne) {
  final one = _milligrams(gramsOfOne);
  final thousandths = (_milligrams(grams) * 2000 + one) ~/ (one * 2);
  return KitchenCount.of(
    thousandths.clamp(1, KitchenCount.most * 1000) / 1000,
  )!;
}

/// What one weighed when [count] of them were put in with [grams]: the
/// shortest number that leads there again. A sixth of a piece is stored as 0.167
/// of one, and its grams are rounded too. For such a number it is enough that
/// the grams make as many again, and the shorter one counts of what the numbers
/// and what the fractions behind them lead to.
double gramsOfOne(KitchenCount count, double grams) {
  final all = _milligrams(grams);
  double rounded(int step) {
    final divisor = count.thousandths * step;
    return (all * 2000 + divisor) ~/ (divisor * 2) * step / 1000;
  }

  bool isExact(double one) =>
      one > 0 && _milligrams(gramsOfCount(count, one)) == all;
  bool makesAsMany(double one) {
    final each = _milligrams(one);
    return each > 0 && (all * 2000 + each) ~/ (each * 2) == count.thousandths;
  }

  final isRounded = count.thousandths % 10 != 0;
  var one = rounded(1);
  final [whole, tenths, hundredths] = [
    for (final step in const [1000, 100, 10]) rounded(step),
  ];
  for (final (it, isGood) in [
    (whole, isExact),
    (tenths, isExact),
    if (isRounded) ...[(whole, makesAsMany), (tenths, makesAsMany)],
    (hundredths, isExact),
    if (isRounded) (hundredths, makesAsMany),
  ]) {
    if (isGood(it)) {
      one = it;
      break;
    }
  }
  if (!isRounded || all == 0) return one;
  final (many, of) = fractionOf(count.thousandths);
  final (above, below) = fractionOf(all);
  final byFractions = (above * of * 1000 / (below * many)).round() / 1000;
  return byFractions > 0 && _decimals(byFractions) <= _decimals(one)
      ? byFractions
      : one;
}

int _decimals(double grams) => switch (_milligrams(grams)) {
  final it when it % 1000 == 0 => 0,
  final it when it % 100 == 0 => 1,
  final it when it % 10 == 0 => 2,
  _ => 3,
};

int _milligrams(double grams) => (grams * 1000).round();
