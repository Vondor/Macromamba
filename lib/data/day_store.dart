// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/eaten_before.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/eaten.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/pot.dart';
import '../domain/recipe_names.dart';
import 'app_database.dart';
import 'nutrients.dart';
import 'open_meal.dart';
import 'pot_store.dart';
import 'product_store.dart';
import 'tables.dart';

export 'pot_store.dart' show DayTime, dayTimeOf;

/// Where something eaten came from. The names are the words in `day_entry.kind`.
enum DayEntryKind {
  basic,
  own,
  product,
  recipe,
  pot,
  number;

  /// Whether it is a single food.
  bool get isFood => switch (this) {
    basic || own || product => true,
    recipe || pot || number => false,
  };
}

/// What somebody ate and how much of it, with a copy of the whole that it is a
/// part of (docs/DATA_FORMAT.md, "A day entry"). Another amount is worked out
/// from that whole, never from what a page shows.
final class Eaten {
  const Eaten._({
    required this.kind,
    this.sourceKey,
    required this.name,
    this.amount,
    required this.unit,
    this.grams,
    required this._whole,
    this.wholePortions,
    this.wholeGrams,
    this.lastTime,
  });

  /// [grams] of a single food, or as they were [entered]. [source] and [key]
  /// say which one it is.
  factory Eaten.food({
    required String source,
    required String key,
    required String name,
    required Nutrients per100Grams,
    required double grams,
    Entered? entered,
  }) => Eaten._(
    kind: DayEntryKind.values.byName(source),
    sourceKey: key,
    name: name,
    amount: entered == null ? grams : entered.count.number,
    unit: entered?.unit.name ?? gramUnit,
    grams: grams,
    whole: encodeAmounts(per100Grams),
    wholeGrams: 100,
  );

  /// One portion of a recipe.
  factory Eaten.recipe(String name, OpenMeal meal) => Eaten._(
    kind: DayEntryKind.recipe,
    sourceKey: meal.id,
    name: name,
    amount: 1,
    unit: PotStore.portionUnit,
    whole: encodeAmounts(meal.total),
    wholePortions: meal.portions,
    wholeGrams: meal.finishedGrams,
  );

  /// The same amount of the recipe as it is now, with its [name] and [meal].
  ///
  /// Something weighed also needs the weight of the finished meal. If the recipe
  /// has none, the one that was typed for this plate counts as long as the same
  /// is in the meal; after that nobody knows it, and [asksForWeight].
  Eaten _ofRecipeNow(String name, OpenMeal meal) {
    final now = Eaten.recipe(name, meal);
    final grams = this.grams;
    if (grams == null) {
      return now.inPortions(amount ?? 1, lastTime: lastTime);
    }
    return now._with(
      lastTime: lastTime,
      amount: grams,
      unit: gramUnit,
      grams: grams,
      wholeGrams:
          meal.finishedGrams ??
          (whole.isSameAs(meal.total) ? wholeGrams : null),
    );
  }

  /// Something of which only the calories are known, and those by a guess.
  factory Eaten.number(String name, double calories) => Eaten._(
    kind: DayEntryKind.number,
    name: name,
    amount: calories,
    unit: calorieUnit,
    whole: encodeAmounts(
      Nutrients({Nutrient.calories: Amount.known(calories)}),
    ),
  );

  Eaten._of(Map<String, Object?> row)
    : this._(
        kind: DayEntryKind.values.byName(row['kind']! as String),
        sourceKey: row['source_key'] as String?,
        name: row['name']! as String,
        amount: row['amount'] as num?,
        unit: row['unit']! as String,
        grams: (row['grams'] as num?)?.toDouble(),
        whole: row['nutrients']! as String,
        wholePortions: row['whole_portions'] as num?,
        wholeGrams: (row['whole_grams'] as num?)?.toDouble(),
        lastTime: row['time'] as String?,
      );

  /// The word for grams in `day_entry.unit`.
  static const gramUnit = 'g';

  /// The word there for something that has only calories.
  static const calorieUnit = 'kcal';

  final DayEntryKind kind;

  /// The key of the food, or the id of the recipe or pot. Whatever it was may
  /// be gone.
  final String? sourceKey;
  final String name;

  /// As entered, in [unit]; for portions that is `PotStore.portionUnit`.
  final num? amount;
  final String unit;
  final double? grams;
  final num? wholePortions;

  /// What the whole weighs: 100 for a single food, and for a meal null if nobody
  /// weighed the pot.
  final double? wholeGrams;

  /// The time of day at which it was eaten, if it was read from an entry. It
  /// belongs to the entry and not to this, so it is not stored with it.
  final String? lastTime;

  /// As it is stored, so that a copy also has what this version can't read.
  final String _whole;

  Nutrients get whole => decodeAmounts(_whole);

  /// What was eaten, not the whole that it is a part of.
  Nutrients get nutrients => kind == DayEntryKind.number
      ? whole
      : eatenOf(
          whole,
          grams: grams,
          wholeGrams: wholeGrams,
          portions: amount,
          wholePortions: wholePortions,
        );

  /// How a food was entered, or null if that was in grams.
  Entered? get entered => Entered.ofStored(amount, unit);

  /// Whether it is a weighed plate of a meal that nobody has weighed. What it has
  /// is unknown until somebody says what the whole weighs.
  bool get asksForWeight =>
      kind == DayEntryKind.recipe && !isInPortions && wholeGrams == null;

  /// Whether it is a number of portions.
  bool get isInPortions => unit == PotStore.portionUnit;

  /// The same dish or food, but so many portions of it.
  Eaten inPortions(num portions, {String? lastTime}) => _with(
    lastTime: lastTime,
    amount: portions,
    unit: PotStore.portionUnit,
    grams: null,
    wholeGrams: wholeGrams,
  );

  /// The same, but weighed on the plate. [wholeGrams] says what the finished pot
  /// weighed.
  Eaten weighed(double grams, {required double wholeGrams}) => _with(
    amount: grams,
    unit: gramUnit,
    grams: grams,
    wholeGrams: wholeGrams,
  );

  /// The same food, but [grams] of it.
  Eaten inGrams(double grams, {Entered? entered}) => _with(
    amount: entered == null ? grams : entered.count.number,
    unit: entered?.unit.name ?? gramUnit,
    grams: grams,
    wholeGrams: wholeGrams,
  );

  Eaten _with({
    required num? amount,
    required String unit,
    required double? grams,
    required double? wholeGrams,
    String? lastTime,
  }) => Eaten._(
    lastTime: lastTime ?? this.lastTime,
    kind: kind,
    sourceKey: sourceKey,
    name: name,
    amount: amount,
    unit: unit,
    grams: grams,
    whole: _whole,
    wholePortions: wholePortions,
    wholeGrams: wholeGrams,
  );

  /// Whether both would be stored in the same way.
  bool isSameAs(Eaten other) {
    final mine = _columns, others = other._columns;
    return mine.keys.every((it) => mine[it] == others[it]);
  }

  Map<String, Object?> get _columns => {
    'kind': kind.name,
    'source_key': sourceKey,
    'name': name,
    'amount': amount,
    'unit': unit,
    'grams': grams,
    'nutrients': _whole,
    'whole_portions': wholePortions,
    'whole_grams': wholeGrams,
  };
}

/// Something eaten, a row of `day_entry` (docs/DATA_FORMAT.md). It is a copy:
/// whatever happens to the recipe, food or pot, it stays as it is.
final class DayEntry {
  DayEntry._(Map<String, Object?> row)
    : id = row['id']! as String,
      at = (day: row['day']! as String, time: row['time']! as String),
      potChangeId = row['pot_change_id'] as String?,
      eaten = Eaten._of(row);

  final String id;

  /// The user's own, when it was logged or as they set it.
  final DayTime at;

  /// The portion that was taken out of a pot for it.
  final String? potChangeId;
  final Eaten eaten;

  String get time => at.time;
  DayEntryKind get kind => eaten.kind;
  String get name => eaten.name;
  num? get amount => eaten.amount;
  String get unit => eaten.unit;

  /// Read at once, so that a row that can't be read is no entry.
  late final Nutrients nutrients = eaten.nutrients;
}

/// The pot that lost a portion together with an entry of the day, and whether
/// that was taken out after its last count.
typedef RemovedFromPot = ({String potId, bool isAfterCount});

/// What was eaten on one calendar day.
final class Day {
  Day(this.entries, {required this.hasOthers});

  /// In the order of their times.
  final List<DayEntry> entries;

  /// Whether something was eaten on any other day.
  final bool hasOthers;

  /// Those with calories only. They are missing in every other sum.
  late final List<DayEntry> numbers = [
    for (final it in entries)
      if (it.kind == DayEntryKind.number) it,
  ];

  /// The sum without [numbers]: all of it belongs together, so that it can say
  /// where its calories come from.
  late final Nutrients withoutNumbers = Nutrients.sum([
    for (final it in entries)
      if (it.kind != DayEntryKind.number) it.nutrients,
  ]);

  /// The calories of everything, and the rest of everything but the [numbers],
  /// which the page has to say. Unknown for a day without entries, and at least
  /// what is known if a value is missing in one of the others. Never a silent 0.
  late final Nutrients total = Nutrients({
    for (final it in withoutNumbers.nutrients) it: withoutNumbers[it],
    Nutrient.calories: Nutrients.sum(
      entries.map((it) => it.nutrients),
    )[Nutrient.calories],
  });

  /// All of the day that there was of [nutrient]. [total] leaves the [numbers]
  /// out where the page says so; here there may be more because of them.
  Amount wholeOf(Nutrient nutrient) => switch (total[nutrient]) {
    KnownAmount(:final value)
        when nutrient != Nutrient.calories && numbers.isNotEmpty =>
      Amount.atLeast(value),
    TracesAmount() when nutrient != Nutrient.calories && numbers.isNotEmpty =>
      const Amount.unknown(),
    final amount => amount,
  };
}

/// Reads what was eaten and writes it, apart from new portions of a pot, which
/// come from `PotStore`.
final class DayStore {
  const DayStore(this._store);

  final AppDatabase _store;

  static const _entry = '''
SELECT id, day, time, kind, source_key, pot_change_id, name, amount, unit,
    grams, nutrients, whole_portions, whole_grams
  FROM day_entry''';

  /// The [day] as `storedDay` writes it. It is compared as it was written, so an
  /// entry stays on its day wherever the phone is now. Throws if anything of it
  /// can't be read: a day without one of its meals would look like a true one.
  Future<Day> read(String day) async {
    final rows = await _store.select(
      '''
$_entry WHERE day = ? AND deleted_at IS NULL
  ORDER BY time, changed_at, change_no, id''',
      [day],
    );
    final others = await _store.select(
      '''
SELECT EXISTS (
  SELECT 1 FROM day_entry WHERE day <> ? AND deleted_at IS NULL
) AS has_others''',
      [day],
    );
    return Day([
      for (final row in rows) DayEntry._(row)..nutrients,
    ], hasOthers: others.single['has_others'] == 1);
  }

  /// The first day up to [today] on which something was logged, or null.
  Future<String?> readFirst(String today) async =>
      (await _store.select(
            '''
SELECT MIN(day) AS first FROM day_entry
  WHERE day <= ? AND deleted_at IS NULL''',
            [today],
          )).single['first']
          as String?;

  /// The days after [today] on which something is logged, the next one first.
  /// There are some only if the phone's clock was ahead.
  Future<List<String>> readToCome(String today) async => [
    for (final row in await _store.select(
      '''
SELECT DISTINCT day FROM day_entry
  WHERE day > ? AND deleted_at IS NULL ORDER BY day''',
      [today],
    ))
      row['day']! as String,
  ];

  /// The days from [first] to [last] on which something was logged, each the same
  /// as [read] gives it. Null stands for one that can't be read.
  Future<Map<String, Day?>> readDays(String first, String last) async {
    final rows = <String, List<Map<String, Object?>>>{};
    for (final row in await _store.select(
      '''
$_entry WHERE day BETWEEN ? AND ? AND deleted_at IS NULL
  ORDER BY day, time, changed_at, change_no, id''',
      [first, last],
    )) {
      (rows[row['day']! as String] ??= []).add(row);
    }
    return {
      for (final MapEntry(key: day, value: its) in rows.entries)
        day: _dayOf(its),
    };
  }

  static Day? _dayOf(List<Map<String, Object?>> rows) {
    try {
      return Day([
        for (final row in rows) DayEntry._(row)..nutrients,
      ], hasOthers: true);
    } catch (_) {
      return null;
    }
  }

  /// Those of the days from [first] to [last] on which something was logged.
  Future<Set<String>> readLogged(String first, String last) async => {
    for (final row in await _store.select(
      '''
SELECT DISTINCT day FROM day_entry
  WHERE day BETWEEN ? AND ? AND deleted_at IS NULL''',
      [first, last],
    ))
      row['day']! as String,
  };

  /// So many things are offered again. Nobody looks through more.
  static const _mostAgain = 200;

  /// What was eaten on any day, each thing once and with its last amount, in the
  /// order in which somebody most likely eats it again on [today]. It is read
  /// from the entries, so it needs no food or recipe that is still there. An own
  /// food or a recipe that is there comes with the name and values it has now:
  /// the user may have corrected them. A product that they have corrected is the
  /// own food that came of it, as everywhere else. If they have deleted that one,
  /// it is the product again, also what was logged with the correction.
  ///
  /// A dish counts as one, whether it came from its recipe or from a pot, and is
  /// offered as a portion of the recipe: a pot has its own count. Two recipes are
  /// two dishes, also with the same name. A number is another thing with other
  /// calories.
  Future<List<Eaten>> readAgain(String today) async {
    final rows = await _store.select('''
SELECT e.id, e.day, e.kind, e.source_key, e.name, p.recipe_id,
    CASE WHEN e.kind = 'number' THEN e.nutrients END AS number
  FROM day_entry e LEFT JOIN pot p ON e.kind = 'pot' AND p.id = e.source_key
  WHERE e.deleted_at IS NULL
  ORDER BY e.day, e.time, e.changed_at, e.change_no, e.id''');
    final now = _dayNumber(today);
    String? recipeOf(Map<String, Object?> row) => switch (row['kind']) {
      'recipe' => row['source_key'] as String?,
      'pot' => row['recipe_id'] as String?,
      _ => null,
    };
    // What came from a pot that was erased since is told by its name.
    final byName = <String, String>{
      for (final row in rows) row['name']! as String: ?recipeOf(row),
    };
    String? dishOf(Map<String, Object?> row) =>
        recipeOf(row) ?? byName[row['name']];
    final behind = await _behindDeleted();
    String? productOf(Map<String, Object?> row) => switch (row['kind']) {
      'product' => row['source_key'] as String?,
      'own' => behind[row['source_key']]?.key,
      _ => null,
    };
    final corrected = await _corrected({
      for (final row in rows) ?productOf(row),
    });
    final recipeIds = <String, String?>{};
    final uses = <Object, EatenUse<String>>{};
    for (final (i, row) in rows.indexed) {
      final kind = DayEntryKind.values.byName(row['kind']! as String);
      final name = row['name']! as String;
      final product = productOf(row);
      final thing = switch (kind) {
        DayEntryKind.recipe ||
        DayEntryKind.pot => ('dish', dishOf(row) ?? name),
        DayEntryKind.number => (row['number'], name),
        _ when corrected.containsKey(product) => (
          DayEntryKind.own,
          corrected[product]!.id,
        ),
        _ when product != null => (DayEntryKind.product, product),
        _ => (kind, row['source_key'] ?? name),
      };
      if (thing case ('dish', _)) {
        recipeIds[row['id']! as String] = dishOf(row);
      }
      uses[thing] = (
        what: row['id']! as String,
        daysAgo: [
          ...?uses[thing]?.daysAgo,
          now - _dayNumber(row['day']! as String),
        ],
        last: i,
      );
    }
    final ids = likeliestAgain(uses.values).take(_mostAgain).toList();
    if (ids.isEmpty) return const [];
    final recipes = await _recipesNow({for (final id in ids) ?recipeIds[id]});
    final found = {
      for (final row in await _store.select('''
SELECT e.*, f.name AS food_name, f.nutrients AS food_nutrients
  FROM day_entry e LEFT JOIN food f
    ON e.kind = 'own' AND f.id = e.source_key AND f.deleted_at IS NULL
  WHERE e.id IN (${List.filled(ids.length, '?').join(', ')})''', ids))
        row['id']: Eaten._of({
          ...row,
          if (row['kind'] == DayEntryKind.pot.name) ...{
            'kind': DayEntryKind.recipe.name,
            'source_key': recipeIds[row['id']],
          },
          'name': row['food_name'] ?? row['name'],
          'nutrients': row['food_nutrients'] ?? row['nutrients'],
          if (corrected[productOf(row)] case final own?) ...{
            'kind': DayEntryKind.own.name,
            'source_key': own.id,
            'name': own.name,
            'nutrients': own.nutrients,
          } else if (row['kind'] == DayEntryKind.own.name)
            if (behind[row['source_key']] case final product?) ...{
              'kind': DayEntryKind.product.name,
              'source_key': product.key,
              'name': product.name,
              'nutrients': product.nutrients,
            },
        }),
    };
    return [
      for (final id in ids)
        if (found[id] case final it?)
          switch (recipes[recipeIds[id]]) {
            (:final name, :final meal) => it._ofRecipeNow(name, meal),
            null => it,
          },
    ];
  }

  /// The products that count again because the own food in their place lies in
  /// the bin, by the id of that food. Once it is erased, nothing says any more
  /// which package it was.
  Future<Map<String, ({String key, String name, String nutrients})>>
  _behindDeleted() async => {
    for (final row in await _store.select('''
SELECT f.id, p.id AS key, p.name, p.nutrients
  FROM food f JOIN product p ON p.barcode = f.barcode
  WHERE f.deleted_at IS NOT NULL AND p.deleted_at IS NULL'''))
      row['id']! as String: (
        key: row['key']! as String,
        name: row['name']! as String,
        nutrients: row['nutrients']! as String,
      ),
  };

  /// The own foods that have taken the place of the [products], by the key of
  /// the product. If there are several for one package, it is the one that
  /// `OwnFoods.withBarcode` gives.
  Future<Map<String, ({String id, String name, String nutrients})>> _corrected(
    Set<String> products,
  ) async {
    if (products.isEmpty) return const {};
    final foods = [
      for (final row in await _store.select('''
SELECT id, name, barcode, nutrients FROM food
  WHERE barcode IS NOT NULL AND deleted_at IS NULL'''))
        (
          named: (
            plainName(row['name']! as String),
            row['name']! as String,
            row['id']! as String,
          ),
          product: Product.keyOf(row['barcode']! as String),
          nutrients: row['nutrients']! as String,
        ),
    ]..sort((a, b) => compareNamed(a.named, b.named));
    return {
      // Of two with the same key the last one stays.
      for (final (:named, :product, :nutrients) in foods.reversed)
        if (products.contains(product))
          product: (id: named.$3, name: named.$2, nutrients: nutrients),
    };
  }

  /// Those of the recipes with these [ids] that are saved and not in the bin.
  Future<Map<String, ({String name, OpenMeal meal})>> _recipesNow(
    Set<String> ids,
  ) async {
    if (ids.isEmpty) return const {};
    final names = {
      for (final row in await _store.select(
        '''
SELECT id, name FROM recipe
  WHERE kind = 'saved' AND deleted_at IS NULL
    AND id IN (${List.filled(ids.length, '?').join(', ')})''',
        [...ids],
      ))
        row['id']! as String: row['name'] as String? ?? '',
    };
    final meals = await readMeals(_store.select, [...names.keys]);
    return {
      for (final meal in meals) meal.id: (name: names[meal.id]!, meal: meal),
    };
  }

  static int _dayNumber(String day) {
    final it = DateTime.parse(day);
    return DateTime.utc(it.year, it.month, it.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
  }

  /// Returns the id of the entry.
  Future<String> add(Eaten eaten, DayTime at) {
    if (eaten.kind == DayEntryKind.pot) {
      throw ArgumentError('only PotStore takes something out of a pot');
    }
    return _store.write(
      (change) => change.insert(SyncedTable.dayEntry, {
        'day': at.day,
        'time': at.time,
        ...eaten._columns,
      }),
    );
  }

  /// Whether a pot of the user has less because of the portion of [entry].
  Future<bool> isFromPot(DayEntry entry) async => switch (await _potOf(
    _store.select,
    entry,
  )) {
    final id? => (await PotStore(_store).read(id)).takesOff(entry.potChangeId),
    null => false,
  };

  /// Corrects how much it was and when. A portion from a pot is counted anew
  /// there too: the old one is taken back and another one taken, as no change of
  /// a pot is ever written over. What somebody has counted since stays.
  Future<void> change(DayEntry entry, Eaten eaten, DayTime at) =>
      _store.write((change) async {
        final pot = await _potOf(change.select, entry, isInUse: false);
        String? taken;
        if (pot != null && eaten.isInPortions) {
          taken = await PotStore.takeAnew(
            change,
            pot,
            entry.potChangeId!,
            Portions.of(eaten.amount!),
            entryId: entry.id,
            before: entry.at,
            at: at,
          );
        }
        await change.update(SyncedTable.dayEntry, entry.id, {
          'day': at.day,
          'time': at.time,
          ...eaten._columns,
          'pot_change_id': ?taken,
        });
      });

  /// Takes [entry] off its day. With [backInPot] its portion is in the pot
  /// again, as if nobody had taken it. If somebody has counted the pot since,
  /// it stays at that number; the portion is no longer noted there either, so
  /// that day and pot agree if the count is undone. Returns what [putBack]
  /// needs.
  Future<RemovedFromPot?> remove(DayEntry entry, {bool backInPot = false}) =>
      _store.write((change) async {
        RemovedFromPot? removed;
        if (await _potOf(change.select, entry) case final id?) {
          final isAfterCount = (await PotStore.readIn(
            change,
            id,
          )).takesOff(entry.potChangeId);
          if (backInPot || !isAfterCount) {
            await change.delete(SyncedTable.potChange, entry.potChangeId!);
            removed = (potId: id, isAfterCount: isAfterCount);
          }
        }
        await change.delete(SyncedTable.dayEntry, entry.id);
        return removed;
      });

  /// The way back from [remove], with what that has returned.
  Future<void> putBack(DayEntry entry, RemovedFromPot? removed) =>
      _store.write((change) async {
        await change.restore(SyncedTable.dayEntry, entry.id);
        if (removed == null) return;
        final id = await PotStore.putBack(
          change,
          removed.potId,
          entry.potChangeId!,
          entryId: entry.id,
          isAfterCount: removed.isAfterCount,
        );
        if (id != entry.potChangeId) {
          await change.update(SyncedTable.dayEntry, entry.id, {
            'pot_change_id': id,
          });
        }
      });

  /// The way back from [add].
  Future<void> takeBack(String id) =>
      _store.write((change) => change.delete(SyncedTable.dayEntry, id));

  /// The pot that has fewer portions because of [entry], also one that is not
  /// [isInUse], or null.
  static Future<String?> _potOf(
    Select select,
    DayEntry entry, {
    bool isInUse = true,
  }) async {
    final id = entry.potChangeId;
    if (id == null) return null;
    final rows = await select(
      '''
SELECT c.pot_id FROM pot_change c LEFT JOIN pot p ON p.id = c.pot_id
  WHERE c.id = ? AND c.deleted_at IS NULL'''
      '${isInUse ? ' AND p.id IS NOT NULL AND p.deleted_at IS NULL' : ''}',
      [id],
    );
    return rows.firstOrNull?['pot_id'] as String?;
  }
}
