// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/pot.dart';
import '../domain/sync/content.dart';
import '../domain/sync/shared_view.dart';
import 'app_database.dart';
import 'device_id.dart';
import 'nutrients.dart';
import 'open_meal.dart';
import 'shared_rows.dart';
import 'store_exception.dart';
import 'tables.dart';

/// So many bytes can the ingredients of a pot have in its row, so that every
/// phone can read it back: Android gives an app 2 MB at a time. That is about
/// 1500 basic foods.
const mostPotBytes = 1000000;

/// The same for a pot out of a file. In a file a number or the key of a food can
/// be a little longer, and whatever the app has cooked has to fit in there.
const mostPotBytesInFile = 1250000;

/// How long the ingredients of a pot are in its row. The one measure for a pot
/// that is cooked and for one out of a file.
final class PotSize {
  final _lengths = <String, int>{};

  static int _written(Object? it) => utf8.encode(jsonEncode(it)).length;

  int _ofText(String text) => _lengths[text] ??= _written(text);

  /// Of one of the [ingredients], with the comma behind it. The long texts are
  /// measured once, however often they are there.
  int of(Map<String, Object?> ingredient) =>
      _written({...ingredient, 'food_name': 0, 'nutrients': 0}) -
      1 +
      _ofText(ingredient['food_name']! as String) +
      _ofText(ingredient['nutrients']! as String);

  /// The brackets around them count for the comma that is too much.
  bool isTooLong(Iterable<Map<String, Object?>> ingredients, int most) {
    var length = 1;
    return ingredients.any((it) => (length += of(it)) > most);
  }
}

/// A cooked pot, a row of `pot` with its changes (docs/DATA_FORMAT.md). It is a
/// copy: whatever happens to the recipe or its foods, it stays as it is.
final class Pot {
  Pot._({
    required this.id,
    required this.recipeId,
    required this.name,
    required this.cookedOn,
    required this.portions,
    required this.mealsPerDay,
    required this.finishedGrams,
    required this.changes,
    this._count,
    this._ingredients,
  });

  final String id;

  /// The recipe it was cooked from, which may be gone.
  final String? recipeId;
  final String name;

  /// The user's calendar day.
  final DateTime cookedOn;

  /// How many there were.
  final Portions portions;
  final int? mealsPerDay;
  final double? finishedGrams;

  /// Those in use, the last one first.
  final List<PotChange> changes;

  /// What the rules for several devices say: they alone know which portions a
  /// device had seen when it counted. Null if no other device was ever read.
  final ({Portions from, List<PotChange> taken})? _count;

  /// Null if they were not read, because nothing is left.
  final String? _ingredients;

  /// Computed, never stored. Not below nothing.
  late final Portions left = switch (_count) {
    (:final from, :final taken) => _notBelowNothing(
      leftWithoutCorrections(from, taken),
    ),
    null => _notBelowNothing(leftIn(portions, changes)),
  };

  static Portions _notBelowNothing(Portions it) =>
      it > Portions.none ? it : Portions.none;

  bool get isEmpty => left == Portions.none;

  /// Whether the pot has fewer portions because of the change with this [id].
  /// Not so if it is gone, or if somebody has counted the pot since.
  bool takesOff(String? id) => switch (_count) {
    (from: _, :final taken) => taken.any(
      (it) => it.id == id && it.kind != PotChangeKind.corrected,
    ),
    null => changes.any((it) => it.id == id && !_isInCount(it)),
  };

  /// The same for something new that was eaten [at] a time, or null for now.
  bool wouldTakeOff(DayTime? at) => switch (newestCorrection(changes)) {
    final count? when at != null => !_isBefore(at, count),
    _ => true,
  };

  bool _isInCount(PotChange change) => switch (newestCorrection(changes)) {
    final count? => isInCount(change, count),
    null => false,
  };

  /// Whether the user means a time before the [count]. It is compared as a
  /// moment, because the phone can have come into another time zone since. If the
  /// clock was wrong at the count, its own day and time say more.
  static bool _isBefore(DayTime at, PotChange count) {
    int minute(DateTime it) => it.millisecondsSinceEpoch ~/ 60000;
    final shown = minute(DateTime.parse('${count.day} ${count.time}'));
    final counted = count.countedAt! ~/ 60000;
    // No two time zones are further apart.
    final isRight = (counted - shown).abs() <= 26 * 60;
    return minute(DateTime.parse('${at.day} ${at.time}')) <
        (isRight ? counted : shown);
  }

  /// The day and time for a change of this pot, so that its place before or
  /// after the last count can be read from them alone. They are those of the
  /// meal, [at], unless a trip or a changed clock has put that on the wrong side.
  DayTime _placeOf(DayTime at, {required bool isAfterCount}) {
    final count = newestCorrection(changes);
    if (count == null) return at;
    final isBefore = isEarlier((at.day, at.time), (count.day, count.time));
    if (isBefore != isAfterCount) return at;
    if (isAfterCount) return (day: count.day, time: count.time);
    final before = DateTime.parse('${count.day} ${count.time}Z')
        .subtract(const Duration(minutes: 1));
    return (day: storedDay(before), time: storedTime(before));
  }

  /// How many whole days it lasts, or null if nobody said how many portions
  /// they eat a day.
  int? get daysLeft => switch (mealsPerDay) {
    final meals? => daysOf(left, perDay: meals),
    null => null,
  };

  /// What was in it and what a portion has. Null as long as it is not read
  /// ([PotStore.read]).
  late final OpenMeal? meal = switch (_ingredients) {
    final text? => _mealOf(this, text),
    null => null,
  };

  static OpenMeal _mealOf(Pot pot, String ingredients) => OpenMeal(
    id: pot.id,
    portions: shownPortions(pot.portions.number),
    mealsPerDay: pot.mealsPerDay,
    finishedGrams: pot.finishedGrams,
    ingredients: [
      for (final (i, it) in (jsonDecode(ingredients) as List).indexed)
        if (it case final Map<String, Object?> it)
          OpenIngredient(
            id: '${pot.id} $i',
            position: it['position']! as int,
            foodSource: it['food_source']! as String,
            foodKey: it['food_key']! as String,
            foodName: it['food_name']! as String,
            ingredient: Ingredient(
              per100Grams: decodeAmounts(it['nutrients']! as String),
              grams: (it['grams']! as num).toDouble(),
            ),
            entered: Entered.ofStored(
              it['amount'] as num?,
              it['unit']! as String,
            ),
          ),
    ],
  );
}

/// A pot to be cooked: [meal] as it is now, which need not be what the recipe
/// says.
typedef NewPot = ({
  String? recipeId,
  String name,
  OpenMeal meal,
  Division division,
  DateTime cookedOn,
});

/// Reads and writes the cooked pots. All of a change happens or nothing, and
/// all throw a StoreException.
///
/// Every portion taken is a row of its own, and none is ever rewritten. What is
/// eaten also becomes a `day_entry` in the same transaction, with its own copy
/// of everything: it must outlive the pot, and written later it could be missed
/// or counted twice.
final class PotStore {
  const PotStore(this._store, {this.now = DateTime.now});

  final AppDatabase _store;
  final DateTime Function() now;

  /// The word in `day_entry.unit` for something eaten from a pot.
  static const portionUnit = 'portion';

  static const _head =
      'SELECT id, recipe_id, name, cooked_on, portions, meals_per_day, '
      'finished_weight_g';

  /// All that are not in the bin, the one cooked first in front. What was in
  /// them is read only where something is left: those that are empty stay for
  /// years.
  Future<List<Pot>> readAll() async {
    final changes = <Object?, List<PotChange>>{};
    // The pots first: a change of one that is not known yet does no harm.
    final rows = await _store.select('''
$_head FROM pot WHERE deleted_at IS NULL
  ORDER BY cooked_on, changed_at, change_no, id''');
    for (final row in lastFirst(
      await _store.select('SELECT * FROM pot_change WHERE deleted_at IS NULL'),
    )) {
      (changes[row['pot_id']] ??= []).add(_changeOf(row));
    }
    final view = await readPots(_store.select);
    final pots = [
      for (final row in rows) _potOf(row, changes[row['id']] ?? const [], view),
    ];
    return [
      for (final (i, pot) in pots.indexed)
        pot.isEmpty
            ? pot
            : _potOf(
                // One by one, as Android hands over no more than 2 MB at once.
                {...rows[i], ...await _ingredientsOf(pot.id)},
                pot.changes,
                view,
              ),
    ];
  }

  Future<Map<String, Object?>> _ingredientsOf(String id) async {
    final rows = await _store.select(
      'SELECT ingredients FROM pot WHERE id = ? AND deleted_at IS NULL',
      [id],
    );
    if (rows.isEmpty) throw const StoreException(StoreProblem.other);
    return rows.single;
  }

  /// One pot with what was in it.
  Future<Pot> read(String id) => _read(_store.select, id);

  /// The same inside of a [change].
  static Future<Pot> readIn(Change change, String id) =>
      _read(change.select, id);

  /// Returns the id of the pot.
  Future<String> cook(NewPot pot) => _store.write((change) async {
    // What this version does not know about the foods comes along.
    final stored = {
      for (final row in await change.select(
        'SELECT * FROM recipe_ingredient WHERE recipe_id = ?',
        [pot.meal.id],
      ))
        row['id']: row,
    };
    return _insert(
      change,
      recipeId: pot.recipeId,
      name: pot.name,
      division: pot.division,
      finishedGrams: pot.meal.finishedGrams,
      cookedOn: pot.cookedOn,
      ingredients: [
        for (final (i, it) in pot.meal.ingredients.indexed)
          _ingredientOf(it, stored[it.id], position: i),
      ],
    );
  });

  static Map<String, Object?> _ingredientOf(
    OpenIngredient it,
    Map<String, Object?>? row, {
    required int position,
  }) {
    final isSameFood =
        row != null &&
        row['food_source'] == it.foodSource &&
        row['food_key'] == it.foodKey &&
        decodeAmounts(row['nutrients']! as String)
            .isSameAs(it.ingredient.per100Grams);
    final isSameAmount =
        row != null &&
        row['grams'] == it.grams &&
        Entered.ofStored(row['amount'] as num?, row['unit']! as String) ==
            it.entered;
    return {
      'position': position,
      'food_source': it.foodSource,
      'food_key': it.foodKey,
      'food_name': it.foodName,
      'nutrients': isSameFood
          ? row['nutrients']
          : encodeAmounts(it.ingredient.per100Grams),
      // A unit that this version does not know stays as it is.
      if (isSameAmount) ...{
        'amount': row['amount'],
        'unit': row['unit'],
        'grams': row['grams'],
      } else
        ...amountColumns(it.grams, it.entered),
    };
  }

  /// A pot of the recipe [recipeId] exactly as it is stored, inside of another
  /// change.
  static Future<void> cookStored(
    Change change,
    String recipeId, {
    required DateTime cookedOn,
  }) async {
    final recipe = (await change.select(
      'SELECT name, portions, meals_per_day, finished_weight_g FROM recipe '
      'WHERE id = ?',
      [recipeId],
    )).single;
    final portions = shownPortions(recipe['portions']! as num);
    await _insert(
      change,
      recipeId: recipeId,
      name: recipe['name'] as String? ?? '',
      division: (
        portions: portions,
        mealsPerDay: shownMealsPerDay(
          recipe['meals_per_day'],
          portions: portions,
        ),
      ),
      finishedGrams: (recipe['finished_weight_g'] as num?)?.toDouble(),
      cookedOn: cookedOn,
      ingredients: await change.select(
        '''
SELECT position, food_source, food_key, food_name, nutrients, amount, unit,
    grams
  FROM recipe_ingredient WHERE recipe_id = ? AND deleted_at IS NULL
  ORDER BY position, id''',
        [recipeId],
      ),
    );
  }

  static Future<String> _insert(
    Change change, {
    required String? recipeId,
    required String name,
    required Division division,
    required double? finishedGrams,
    required DateTime cookedOn,
    required List<Map<String, Object?>> ingredients,
  }) {
    // Nothing could be said about a portion of it.
    if (ingredients.isEmpty) throw const StoreException(StoreProblem.other);
    if (PotSize().isTooLong(ingredients, mostPotBytes)) {
      throw const StoreException(StoreProblem.other);
    }
    return change.insert(SyncedTable.pot, {
      'recipe_id': recipeId,
      'name': name,
      'ingredients': jsonEncode(ingredients),
      'finished_weight_g': finishedGrams,
      'cooked_on': storedDay(cookedOn),
      ...divisionColumns(division),
    });
  }

  /// Takes [portions] out of the pot and returns the id of that change. More
  /// than is left is taken too: whoever says so was asked. They were eaten [at]
  /// a time that the user has set, or now. If somebody has counted the pot after
  /// that, it stays at what was counted.
  Future<String> take(
    String potId,
    PotChangeKind kind,
    Portions portions, {
    DayTime? at,
  }) => _store.write((change) async {
    final pot = await _read(change.select, potId);
    return _take(change, pot, kind, portions, at: at);
  });

  /// Inside of another change: writes the change [id] of a pot anew, with other
  /// [portions] or eaten [at] another time than [before]. Returns the new id.
  /// Whoever only corrects the amount does not say that the portion was eaten
  /// after a count that had it already. The pot can lie in the bin, so that it
  /// is right when it comes back, or be erased. [entryId] is the entry of a day
  /// for which it was taken.
  static Future<String> takeAnew(
    Change change,
    String potId,
    String id,
    Portions portions, {
    required String entryId,
    required DayTime before,
    required DayTime at,
  }) async {
    final isThere = (await change.select('SELECT 1 FROM pot WHERE id = ?', [
      potId,
    ])).isNotEmpty;
    if (!isThere) {
      final row = (await change.select(
        'SELECT day, time FROM pot_change WHERE id = ?',
        [id],
      )).single;
      await change.delete(SyncedTable.potChange, id);
      return _insertAt(
        change,
        potId,
        portions,
        at == before
            ? (day: row['day']! as String, time: row['time']! as String)
            : at,
        entryId,
      );
    }
    final pot = await _read(change.select, potId, isInBinToo: true);
    final isAfterCount = at == before ? pot.takesOff(id) : pot.wouldTakeOff(at);
    await change.delete(SyncedTable.potChange, id);
    return _insertEaten(
      change,
      pot,
      portions,
      at,
      entryId,
      isAfterCount: isAfterCount,
    );
  }

  static Future<String> _insertEaten(
    Change change,
    Pot pot,
    Portions portions,
    DayTime at,
    String entryId, {
    required bool isAfterCount,
  }) => _insertAt(
    change,
    pot.id,
    portions,
    pot._placeOf(at, isAfterCount: isAfterCount),
    entryId,
  );

  static Future<String> _insertAt(
    Change change,
    String potId,
    Portions portions,
    DayTime place,
    String entryId,
  ) => change.insert(SyncedTable.potChange, {
    'pot_id': potId,
    'kind': PotChangeKind.eaten.name,
    'portions': portions.number,
    'day': place.day,
    'time': place.time,
    'entry_id': entryId,
  });

  /// Inside of another change: the way back after the change [id] of a pot was
  /// deleted. It was in the last count already if not [isAfterCount]. Returns
  /// the id that it has now.
  static Future<String> putBack(
    Change change,
    String potId,
    String id, {
    required String entryId,
    required bool isAfterCount,
  }) async {
    // If that portion was all that kept the pot, which another device had
    // deleted, the pot went to the bin in the same write, and comes back now.
    final wentWithIt = await change.select(
      '''
SELECT 1 FROM pot p JOIN pot_change c ON c.id = ?
  WHERE p.id = ? AND p.deleted_at IS NOT NULL AND p.changed_by = c.changed_by
    AND p.change_no = c.change_no''',
      [id, potId],
    );
    if (wentWithIt.isNotEmpty) await change.restore(SyncedTable.pot, potId);
    if (isAfterCount) {
      await change.restore(SyncedTable.potChange, id);
      return id;
    }
    // Restored, it would count as written after the count.
    final row = (await change.select(
      'SELECT portions, day, time FROM pot_change WHERE id = ?',
      [id],
    )).single;
    return _insertEaten(
      change,
      await _read(change.select, potId),
      Portions.of(row['portions']! as num),
      (day: row['day']! as String, time: row['time']! as String),
      entryId,
      isAfterCount: false,
    );
  }

  /// Null if nothing is left.
  Future<String?> throwRest(String potId) => _store.write((change) async {
    final pot = await _read(change.select, potId);
    return pot.isEmpty
        ? null
        : _take(change, pot, PotChangeKind.thrown, pot.left);
  });

  Future<String> _take(
    Change change,
    Pot pot,
    PotChangeKind kind,
    Portions portions, {
    DayTime? at,
  }) async {
    if (kind == PotChangeKind.corrected || !(portions > Portions.none)) {
      throw ArgumentError('not something that is taken out');
    }
    final eatenAt = at ?? dayTimeOf(now());
    final place = pot._placeOf(eatenAt, isAfterCount: pot.wouldTakeOff(at));
    final entry = kind == PotChangeKind.eaten ? newId() : null;
    final id = await change.insert(SyncedTable.potChange, {
      'pot_id': pot.id,
      'kind': kind.name,
      'portions': portions.number,
      'day': place.day,
      'time': place.time,
      'entry_id': entry,
    });
    if (entry != null) {
      await change.insert(SyncedTable.dayEntry, {
        'day': eatenAt.day,
        'time': eatenAt.time,
        'kind': 'pot',
        'source_key': pot.id,
        'pot_change_id': id,
        'name': pot.name,
        'amount': portions.number,
        'unit': portionUnit,
        'nutrients': encodeAmounts(pot.meal!.total),
        'whole_portions': pot.portions.number,
        'whole_grams': pot.finishedGrams,
      }, id: entry);
    }
    return id;
  }

  /// Somebody has counted that so many are there. What was taken stays as it is
  /// written.
  Future<String> count(String potId, Portions counted) => _store.write((
    change,
  ) async {
    final pot = await _read(change.select, potId);
    final moment = now();
    final at = moment.millisecondsSinceEpoch;
    final (:day, :time) = dayTimeOf(moment);
    // Later than any count that is known, whatever the clock says.
    final countedAt = switch (newestCorrection(pot.changes)?.countedAt) {
      final before? => math.max(at, before + 1),
      null => at,
    };
    return change.insert(SyncedTable.potChange, {
      'pot_id': potId,
      'kind': PotChangeKind.corrected.name,
      'portions':
          (leftWithoutCorrections(pot.portions, pot.changes) - counted).number,
      'day': day,
      'time': time,
      'counted': counted.number,
      'counted_at': countedAt,
    });
  });

  /// As if it had not happened, also for the day.
  Future<void> undo(String changeId) => _store.write((change) async {
    await change.delete(SyncedTable.potChange, changeId);
    for (final row in await change.select(
      'SELECT id FROM day_entry WHERE pot_change_id = ? AND deleted_at IS NULL',
      [changeId],
    )) {
      await change.delete(SyncedTable.dayEntry, row['id']! as String);
    }
  });

  /// Into the bin. Its changes come back with it, and what was eaten from it
  /// stays eaten.
  Future<void> delete(String id) =>
      _store.write((change) => change.delete(SyncedTable.pot, id));

  Future<void> bringBack(String id) =>
      _store.write((change) => change.restore(SyncedTable.pot, id));

  /// The changes made on one device stand in the order in which they were made,
  /// whatever its clock said: a change counts as made no earlier than the ones
  /// before it (docs/DATA_FORMAT.md, "What is left in a pot"). [rows] are those of
  /// `pot_change`.
  static List<Map<String, Object?>> lastFirst(List<Map<String, Object?>> rows) {
    int by(String column, Map<String, Object?> a, Map<String, Object?> b) =>
        (a[column]! as Comparable<Object?>).compareTo(b[column]);
    final newest = <Object?, int>{};
    final all = [
      for (final row in [...rows]..sort((a, b) => by('change_no', a, b)))
        (
          row: row,
          at: newest[row['changed_by']] = math.max(
            newest[row['changed_by']] ?? 0,
            row['changed_at']! as int,
          ),
        ),
    ];
    all.sort(
      (a, b) => switch (b.at.compareTo(a.at)) {
        0 => switch (by('change_no', b.row, a.row)) {
          0 => by('id', b.row, a.row),
          final order => order,
        },
        final order => order,
      },
    );
    return [for (final it in all) it.row];
  }

  static Future<Pot> _read(
    Select select,
    String id, {
    bool isInBinToo = false,
  }) async {
    final rows = await select(
      '$_head, ingredients FROM pot WHERE id = ?'
      '${isInBinToo ? '' : ' AND deleted_at IS NULL'}',
      [id],
    );
    if (rows.isEmpty) throw const StoreException(StoreProblem.other);
    return _potOf(rows.single, [
      for (final row in lastFirst(
        await select(
          'SELECT * FROM pot_change WHERE pot_id = ? AND deleted_at IS NULL',
          [id],
        ),
      ))
        _changeOf(row),
    ], await readPots(select, potId: id));
  }

  static Pot _potOf(
    Map<String, Object?> row,
    List<PotChange> changes,
    SharedView? view,
  ) {
    final portions = Portions.of(row['portions']! as num);
    return Pot._(
      id: row['id']! as String,
      recipeId: row['recipe_id'] as String?,
      name: row['name']! as String,
      cookedOn: DateTime.parse(row['cooked_on']! as String),
      portions: portions,
      mealsPerDay: shownMealsPerDay(
        row['meals_per_day'],
        portions: shownPortions(portions.number),
      ),
      finishedGrams: (row['finished_weight_g'] as num?)?.toDouble(),
      changes: changes,
      // It can have come or gone between two reads.
      count: view?.content(SyncKind.pot, row['id']! as String) == null
          ? null
          : view!.countOfPot(row['id']! as String),
      ingredients: row['ingredients'] as String?,
    );
  }

  static PotChange _changeOf(Map<String, Object?> row) => (
    id: row['id']! as String,
    by: row['changed_by']! as String,
    no: row['change_no']! as int,
    kind: PotChangeKind.values.byName(row['kind']! as String),
    portions: Portions.of(row['portions']! as num),
    day: row['day']! as String,
    time: row['time']! as String,
    counted: switch (row['counted']) {
      final num it => Portions.of(it),
      _ => null,
    },
    countedAt: row['counted_at'] as int?,
  );
}

/// A calendar day and a time of day, as `day_entry` and `pot_change` have them.
typedef DayTime = ({String day, String time});

/// The user's own day and time at the moment [at].
DayTime dayTimeOf(DateTime at) {
  final local = at.toLocal();
  return (day: storedDay(local), time: storedTime(local));
}

/// The calendar day of [at] as it is stored, such as 2026-03-01.
String storedDay(DateTime at) =>
    '${'${at.year}'.padLeft(4, '0')}-${_twoDigits([at.month, at.day], '-')}';

/// The time of day of [at] as it is stored, such as 08:05.
String storedTime(DateTime at) => _twoDigits([at.hour, at.minute], ':');

String _twoDigits(List<int> numbers, String between) =>
    [for (final it in numbers) '$it'.padLeft(2, '0')].join(between);
