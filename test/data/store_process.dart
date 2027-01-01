// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/nutrition/example_foods.dart' show onion;
import 'store_helper.dart';

/// Recipes written in one go, enough to outgrow SQLite's memory, so that the
/// file itself is half changed.
const recipesInOneWrite = 2000;

/// A second process for the tests that kill it or fill its disk.
Future<void> main(List<String> arguments) async {
  final [task, path, ...more] = arguments;
  final folder = Directory(path);
  switch (task) {
    case 'write':
      final db = await openStore(folder);
      await db.write<void>((change) async {
        for (var i = 0; i < recipesInOneWrite; i++) {
          await change.insert(SyncedTable.recipe, _bigRecipe(i));
        }
        await _waitToBeKilled();
      });
    case 'meal':
      final meals = OpenMealStore(await openStore(folder));
      final meal = await meals.start(_onion);
      await meals.add(meal.id, _onion, portions: 21);
      await _waitToBeKilled();
    case 'migrate':
      await openStore(
        folder,
        migrations: [
          ...migrations,
          (Transaction txn) async {
            await madeUpNext(txn);
            await _waitToBeKilled();
          },
        ],
      );
    case 'migrate-real':
      // The last real one, on a file that is as the version before left it.
      await openStore(
        folder,
        migrations: [
          ...migrations.take(migrations.length - 1),
          (Transaction txn) async {
            await migrations.last(txn);
            await _waitToBeKilled();
          },
        ],
      );
    case 'migrate-full':
      await _reportProblem(
        () => openStore(folder, migrations: [...migrations, madeUpNext]),
      );
    case 'migrate-full-midway':
      await _reportProblem(
        () => openStore(
          folder,
          migrations: [
            ...migrations,
            (Transaction txn) async {
              await madeUpNext(txn);
              await txn.execute(
                'CREATE TABLE big AS SELECT randomblob(50000000)',
              );
            },
          ],
        ),
      );
    case 'bin':
      await _deleteAndWait(folder, DateTime.parse(more.single));
    case 'eat':
      await _eat(folder, [for (final it in more) DateTime.parse(it)]);
    case 'write-full':
      final db = await openStore(folder);
      await _reportProblem(
        () => db.write<void>((change) async {
          for (var i = 0; i < recipesInOneWrite; i++) {
            await change.insert(SyncedTable.recipe, _bigRecipe(i));
          }
        }),
      );
      await db.close();
  }
  exit(0);
}

/// Deletes a recipe at [deleted], a time of the phone's own clock, and prints
/// after which time it is still there, and by how much the clock was changed in
/// between.
Future<void> _deleteAndWait(Directory folder, DateTime deleted) async {
  final db = await openStore(folder, now: deleted);
  final id = await db.write(
    (change) => change.insert(SyncedTable.recipe, {
      'kind': 'saved',
      'name': 'Soup',
      'portions': 4.0,
    }),
  );
  await db.write((change) => change.delete(SyncedTable.recipe, id));
  await db.close();
  var started = deleted;
  for (final later in const [
    Duration(days: 27, hours: 23),
    Duration(days: 28, minutes: 1),
  ]) {
    final now = deleted.add(later);
    // Opened every day: a time without a start makes things stay longer.
    while (now.difference(started) > const Duration(days: 1)) {
      started = started.add(const Duration(days: 1));
      await (await openStore(folder, now: started)).close();
    }
    final db = await openStore(folder, now: now);
    final left = await db.select('SELECT 1 FROM recipe');
    await db.close();
    final changed = now.timeZoneOffset - deleted.timeZoneOffset;
    stdout.writeln('${later.inMinutes} ${left.length} ${changed.inMinutes}');
  }
}

/// Takes a portion out of a pot at each of [moments] and prints every day that
/// has something, with the times, as the app reads them.
Future<void> _eat(Directory folder, List<DateTime> moments) async {
  final db = await openStore(folder);
  final meal = await OpenMealStore(db).start(_onion);
  late DateTime clock;
  final pots = PotStore(db, now: () => clock);
  final pot = await pots.cook((
    recipeId: null,
    name: 'Onions',
    meal: meal,
    division: (portions: 20, mealsPerDay: null),
    cookedOn: moments.first,
  ));
  for (clock in moments) {
    await pots.take(pot, PotChangeKind.eaten, Portions.one);
  }
  for (final row in await db.select(
    'SELECT DISTINCT day FROM day_entry ORDER BY day',
  )) {
    final day = await DayStore(db).read(row['day']! as String);
    stdout.writeln(
      [row['day'], for (final it in day.entries) it.time].join(' '),
    );
  }
  await db.close();
}

final NewIngredient _onion = (
  foodSource: 'basic',
  foodKey: 'X000003',
  foodName: 'Onion',
  per100Grams: onion,
  grams: 160,
);

Map<String, Object?> _bigRecipe(int i) => {
  'kind': 'saved',
  'name': 'Soup $i ${'x' * 4000}',
  'portions': 4.0,
};

Future<void> _waitToBeKilled() async {
  stdout.writeln('midway $pid');
  await stdout.flush();
  await Future<void>.delayed(const Duration(minutes: 5));
}

Future<void> _reportProblem(Future<Object?> Function() action) async {
  try {
    await action();
    stdout.writeln('no problem');
  } on StoreException catch (error) {
    stdout.writeln('problem: ${error.problem.name}');
  }
}
