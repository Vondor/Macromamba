// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/recipes.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/bin_store.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'open_helper.dart';
import 'store_helper.dart';

NewIngredient _onion(double grams) => (
  foodSource: 'basic',
  foodKey: 'X000003',
  foodName: 'Onion',
  per100Grams: example.onion,
  grams: grams,
);

/// With the real store in a real file, on a phone whose clock the tests set.
void main() {
  final begin = DateTime.utc(2027, 3, 1, 12);
  late Directory folder;
  late AppDatabase db;
  late DateTime clock;

  FolderStore folders() => FolderStore(db);
  RecipeStore recipes() => RecipeStore(db);
  OpenMealStore meals() => OpenMealStore(db);

  Future<void> open() async => db = await AppDatabase.open(
    factory: databaseFactoryFfi,
    path: storeFile(folder).path,
    idFile: DeviceIdFile(Directory('${folder.path}/no_backup')),
    now: () => clock,
  );

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-folder');
    clock = begin;
    await open();
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  Future<String> cook(String name) async {
    final meal = await meals().start(_onion(160));
    await recipes().save(meal.id, name, portions: 4);
    return meal.id;
  }

  /// For each folder its name, how many recipes it says it has, and the names of
  /// those that are in it. Without a name: those that are in none.
  Future<List<String>> shelf() async {
    final all = Recipes(db);
    await all.load();
    expect(all.problem, isNull);
    final its = await folders().readAll();
    final lines = [
      for (final it in its)
        '${it.name} ${it.recipes}: '
            '${all.inFolder(it.id).map((it) => it.name).join(', ')}',
      ': ${all.inFolder(null).map((it) => it.name).join(', ')}',
    ];
    all.dispose();
    return lines;
  }

  Future<Map<String, Object?>> row(String id) async =>
      (await db.select('SELECT * FROM recipe WHERE id = ?', [id])).single;

  Future<List<Map<String, Object?>>> all(String columns) => db.select(
    'SELECT $columns FROM recipe WHERE deleted_at IS NULL ORDER BY id',
  );

  test('60 recipes are moved, their folder is deleted and comes back: they are '
      'all there, none was edited, and nothing went to the bin', () async {
    final ids = [for (var i = 0; i < 60; i++) await cook('Soup $i')];
    const untouched =
        'id, kind, origin_id, name, portions, meals_per_day, finished_weight_g, '
        'is_shared, deleted_at, edited_by, edited_no, edited_at';
    final before = await all(untouched);
    final parts = await db.select('SELECT * FROM recipe_ingredient');

    clock = begin.add(const Duration(hours: 1));
    final soups = await folders().make('Soups', recipes: ids);
    expect((await folders().readAll()).single, (
      id: soups,
      name: 'Soups',
      recipes: 60,
    ));
    expect(await all(untouched), before);
    expect(
      {for (final row in await all('changed_at, folder_set_at')) ...row.values},
      {clock.millisecondsSinceEpoch},
    );

    final moved = await all('*');
    await folders().delete(soups);
    expect(await folders().readAll(), isEmpty);
    expect((await shelf()).single.split(', '), hasLength(60));
    expect(await all('*'), moved, reason: 'no recipe is written for it');

    await folders().bringBack(soups);
    expect((await folders().readAll()).single.recipes, 60);
    expect(await all('*'), moved);
    expect(await db.select('SELECT * FROM recipe_ingredient'), parts);
    expect(await BinStore(db, now: () => clock).readAll(), isEmpty);
  });

  test('a deleted folder comes back without what was moved, deleted or put '
      'nowhere since', () async {
    final [a, b, c, d] = [
      for (final name in ['A', 'B', 'C', 'D']) await cook(name),
    ];
    final first = await folders().make('First', recipes: [a, b, c, d]);
    final second = await folders().make('Second');
    await folders().delete(first);
    await folders().move([a], second);
    // It is in none on every page, and stays there.
    await folders().move([b], null);
    await recipes().delete(c);
    await folders().bringBack(first);
    expect(await shelf(), ['First 1: D', 'Second 1: A', ': B']);
    await recipes().bringBack(c);
    expect(await shelf(), ['First 2: C, D', 'Second 1: A', ': B']);
  });

  test('a folder is erased after 28 days, and no recipe is touched', () async {
    final id = await cook('Soup');
    final soups = await folders().make('Soups', recipes: [id]);
    await folders().delete(soups);
    final before = await row(id);
    for (final (days, left) in [(27, 1), (29, 0)]) {
      while (clock.difference(begin) < Duration(days: days)) {
        await db.close();
        clock = clock.add(const Duration(days: 1));
        await open();
      }
      expect(await db.select('SELECT id FROM folder'), hasLength(left));
    }
    expect(await row(id), before);
    expect(await shelf(), [': Soup']);
    final note = (await db.select('SELECT * FROM erased')).single;
    expect((note['id'], note['table_name']), (soups, 'folder'));
    expect(note.values, isNot(contains('Soups')));
    // Out of the folder that is gone into another one.
    final other = await folders().make('Other', recipes: [id]);
    expect((await row(id))['folder_id'], other);
  });

  test('a later move has a later moment, whatever the clock says', () async {
    final id = await cook('Soup');
    final a = await folders().make('A', recipes: [id]);
    final b = await folders().make('B');
    var last = (await row(id))['folder_set_at']! as int;
    expect(last, begin.millisecondsSinceEpoch);
    for (final (later, target) in [
      (Duration.zero, b),
      (const Duration(days: -400), a),
      (const Duration(days: -400), null),
      (const Duration(days: 3), b),
    ]) {
      clock = begin.add(later);
      await folders().move([id], target);
      final now = await row(id);
      expect(now['folder_id'], target);
      expect(now['folder_set_at'], greaterThan(last));
      last = now['folder_set_at']! as int;
    }
    expect(last, clock.millisecondsSinceEpoch);
    // To where it is already is no move.
    final before = await row(id);
    clock = clock.add(const Duration(hours: 1));
    await folders().move([id], b);
    expect(await row(id), before);
  });

  test('folders are sorted by name, also with one name twice, and can be '
      'renamed', () async {
    final zurek = await folders().make('Żurek');
    await folders().make('Öfen');
    final [one, two] = [
      await folders().make('apples'),
      await folders().make('apples'),
    ]..sort();
    expect(
      [for (final it in await folders().readAll()) it.name],
      ['apples', 'apples', 'Öfen', 'Żurek'],
    );
    expect(
      [for (final it in (await folders().readAll()).take(2)) it.id],
      [one, two],
    );
    await folders().rename(zurek, 'Bread');
    expect((await folders().readAll())[2].name, 'Bread');
  });

  test('the search finds recipes in every folder', () async {
    final [a, b, _] = [
      for (final name in ['Red soup', 'Green soup', 'Soup']) await cook(name),
    ];
    await folders().make('A', recipes: [a]);
    await folders().delete(await folders().make('B', recipes: [b]));
    final list = Recipes(db);
    addTearDown(list.dispose);
    await list.load();
    expect(
      [for (final it in list.find('soup')) it.name],
      ['Green soup', 'Red soup', 'Soup'],
    );
    expect([for (final it in list.find('red')) it.folderId], [isA<String>()]);
  });

  test('all of it or nothing: a folder or recipe that is not there', () async {
    final id = await cook('Soup');
    final gone = await cook('Gone');
    await recipes().delete(gone);
    final a = await folders().make('A', recipes: [id]);
    final b = await folders().make('B');
    await folders().delete(b);
    final (recipe: _, :draft) = await recipes().change(id);
    Future<List<Object?>> everything() async => [
      ...await db.select('SELECT * FROM folder ORDER BY id'),
      ...await db.select('SELECT * FROM recipe ORDER BY id'),
    ];
    final before = await everything();
    for (final action in <Future<Object?> Function()>[
      () => folders().move([id], b),
      () => folders().move([id], newId()),
      () => folders().move([id, gone], null),
      () => folders().move([id, newId()], null),
      // The copy in which a recipe is changed is in no folder.
      () => folders().move([draft.id], a),
      () => folders().make('C', recipes: [id, gone]),
      () => folders().rename(b, 'C'),
      () => folders().delete(b),
      () => folders().delete(newId()),
    ]) {
      await expectLater(action(), throwsProblem(StoreProblem.other));
    }
    expect(await everything(), before);
  });

  group('what is made of a recipe:', () {
    late String id;
    late String soups;
    setUp(() async {
      id = await cook('Soup');
      soups = await folders().make('Soups', recipes: [id]);
    });

    test('changing it leaves it in its folder, also one it was moved to in the '
        'meantime', () async {
      final (recipe: _, :draft) = await recipes().change(id);
      expect((await row(draft.id))['folder_id'], isNull);
      await meals().setPortions(draft.id, 8);
      final other = await folders().make('Other', recipes: [id]);
      expect((await recipes().read(id)).isChanged, isTrue);
      await recipes().keep(draft.id);
      expect((await row(id))['folder_id'], other);
      expect((await recipes().read(id)).meal.portions, 8);
      expect(await shelf(), ['Other 1: Soup', 'Soups 0: ', ': ']);
    });

    test(
      'a move does not keep begun changes from coming back with it',
      () async {
        final (recipe: _, :draft) = await recipes().change(id);
        await meals().setPortions(draft.id, 8);
        await folders().move([id], null);
        await recipes().delete(id);
        await recipes().bringBack(id);
        expect((await recipes().read(id)).isChanged, isTrue);
      },
    );

    test('a copy and one for more portions are beside it', () async {
      await recipes().copy(id, 'Soup (copy)');
      final meal = (await recipes().read(id)).meal;
      final scaled = meal.scaledTo((portions: 21, mealsPerDay: null));
      await recipes().saveScaled(meal, scaled, 'Soup (21 portions)');
      expect(await shelf(), [
        'Soups 3: Soup, Soup (21 portions), Soup (copy)',
        ': ',
      ]);
    });

    test('replaced by one for more portions it stays there, and the old one '
        'comes back beside it', () async {
      final meal = (await recipes().read(id)).meal;
      final scaled = meal.scaledTo((portions: 21, mealsPerDay: null));
      await recipes().replace(meal, scaled);
      expect(await shelf(), ['Soups 1: Soup', ': ']);
      final old = (await BinStore(db, now: () => clock).readAll()).single;
      await recipes().bringBack(old.id);
      expect(await shelf(), ['Soups 2: Soup, Soup', ': ']);
    });

    test('the open meal can be put into a folder, and is there once it is '
        'saved', () async {
      final meal = await meals().start(_onion(1));
      await folders().move([meal.id], soups);
      expect((await folders().readAll()).single.recipes, 1);
      // Also after it was put away and fetched back.
      await meals().start(_onion(2));
      await meals().bringBack(meal.id);
      await recipes().save(meal.id, 'New');
      expect(await shelf(), ['Soups 2: New, Soup', ': ']);
    });
  });
}
