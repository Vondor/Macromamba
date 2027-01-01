// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

import '../domain/nutrition/example_foods.dart' show onion;
import 'shared_store_harness.dart';

/// What each thing that somebody can do notes about who wrote what, in the same
/// write (docs/DATA_FORMAT.md, "Who wrote what").
void main() {
  late SharedPhone phone;
  setUp(() async => phone = await SharedPhone.open());

  /// What of the table `version` is different after [action], without what is
  /// noted of the device itself.
  Future<List<String>> noted(Future<void> Function() action) async {
    Future<Map<String, String>> read() async => {
      for (final row in await phone.store.select('SELECT * FROM version'))
        '${row['table_name']} ${row['id']} ${row['part']} '
                '${row['written_by']} ${row['written_no']}':
            '$row',
    };
    final before = await read();
    phone.wait(const Duration(minutes: 1));
    await action();
    final after = await read();
    await expectRowsFit(phone);
    String tell(String key, String sign) {
      final [table, _, part, ...] = key.split(' ');
      final row = after[key] ?? '';
      bool has(String column) =>
          !RegExp('$column: (null|0)[,}]').hasMatch(row) && row != '';
      return [
        sign,
        table,
        part,
        for (final (column, word) in [
          ('deleted_at', 'in bin'),
          ('folder_id', 'in folder'),
          ('is_copy', 'from file'),
          ('is_gone_with_pot', 'pot gone'),
          ('is_erased', 'erased'),
          ('knew', 'knew'),
        ])
          if (has(column)) word,
      ].join(' ');
    }

    return [
      for (final key in after.keys)
        if (!before.containsKey(key))
          tell(key, '+')
        else if (before[key] != after[key])
          tell(key, '~'),
      for (final key in before.keys)
        if (!after.containsKey(key)) tell(key, '-'),
    ]..sort();
  }

  Future<List<Object?>> edited(String id) async {
    final row = await phone.columns('recipe', id);
    return [row['edited_by'], row['edited_no'], row['edited_at']];
  }

  const changed = ['+ recipe content', '- recipe content'];

  test('a meal is nothing that is shared until it is a recipe', () async {
    late String meal;
    expect(
      await noted(() async {
        meal = (await phone.meals.start((
          foodSource: 'basic',
          foodKey: 'X000003',
          foodName: 'Onion',
          per100Grams: onion,
          grams: 160,
        ))).id;
        await phone.meals.setNote(meal, 'Fry it.');
      }),
      isEmpty,
    );
    expect(await noted(() => phone.recipes.save(meal, 'Soup')), [
      '+ recipe content',
    ]);
    expect(await noted(() => phone.recipes.copy(meal, 'Other soup')), [
      '+ recipe content',
    ]);
    final recipe = (await phone.recipes.read(meal)).meal;
    final scaled = recipe.withPortions(8);
    expect(
      await noted(() => phone.recipes.saveScaled(recipe, scaled, 'Much')),
      ['+ recipe content'],
    );
    // The one as it was before is a recipe of its own in the bin.
    expect(await noted(() => phone.recipes.replace(recipe, scaled)), [
      '+ recipe content',
      '+ recipe content in bin',
      '- recipe content',
    ]);
  });

  test('a recipe: changed, in the bin and back', () async {
    final id = await phone.recipe('Soup', [part('basic', 'X000000')]);
    expect(await noted(() => phone.recipes.rename(id, 'Stew')), changed);

    late String draft;
    Future<void> change() async =>
        draft = (await phone.recipes.change(id)).draft.id;
    expect(await noted(change), isEmpty);
    await phone.meals.setNote(draft, 'Stir.');
    final before = await edited(id);
    // Changes that are not kept yet go to the bin with it, and come back.
    expect(await noted(() => phone.recipes.delete(id)), [
      '~ recipe content in bin',
    ]);
    expect(await noted(() => phone.recipes.bringBack(id)), ['+ recipe return']);
    expect(await edited(id), before);
    expect((await phone.recipes.read(id)).isChanged, isTrue);

    expect(await noted(() => phone.recipes.keep(draft)), [
      '+ recipe content',
      '- recipe content',
      '- recipe return',
    ]);
    await change();
    expect(await noted(() => phone.recipes.forget(draft)), isEmpty);
    await noted(() => phone.recipes.delete(id));
    await noted(() => phone.recipes.bringBack(id));
    expect((await phone.recipes.read(id)).isChanged, isFalse);
  });

  test('folders', () async {
    final id = await phone.recipe('Soup', [part('basic', 'X000000')]);
    final before = await edited(id);
    late String folder;
    expect(
      await noted(
        () async => folder = await phone.folders.make('A', recipes: [id]),
      ),
      ['+ folder content', '+ recipe move in folder'],
    );
    expect(await noted(() => phone.folders.rename(folder, 'B')), [
      '+ folder content',
      '- folder content',
    ]);
    expect(await noted(() => phone.folders.move([id], null)), [
      '+ recipe move',
      '- recipe move',
    ]);
    expect(await noted(() => phone.folders.delete(folder)), [
      '~ folder content in bin',
    ]);
    expect(await noted(() => phone.folders.bringBack(folder)), [
      '+ folder return',
    ]);
    expect(await edited(id), before);
  });

  test('foods, products and weights', () async {
    final bar = await phone.products.keep('2900000000018', 'Bar', kcal(200));
    final id = await phone.recipe('Soup', [
      part('product', 'product:2900000000018', name: 'Bar'),
    ]);
    final before = await edited(id);
    expect(
      await noted(() => phone.products.label(bar, isPer100Millilitres: true)),
      ['+ product content', '- product content'],
    );
    // Its own food in the place of the package, also in the recipe, which
    // nobody has edited by that.
    await noted(
      () => phone.foods.add('My bar', kcal(210), copyOf: bar, takesPlace: true),
    );
    var food = (await phone.foods.readAll()).single;
    expect(await edited(id), before);
    expect((await phone.row(SyncKind.recipe, id)).parts.single, {
      ...(await phone.row(SyncKind.recipe, id)).parts.single,
      'food_source': 'own',
      'food_key': food.id,
      'food_name': 'My bar',
    });
    expect(await noted(() => phone.foods.change(food, 'Mine', kcal(1))), [
      '+ food content',
      '- food content',
    ]);
    expect(await edited(id), before);
    food = (await phone.foods.readAll()).single;
    expect(
      await noted(
        () => phone.weights.set(food, {
          KitchenUnit.piece: 12,
          KitchenUnit.cup: 100,
        }),
      ),
      ['+ unit_weight content', '+ unit_weight content'],
    );
    expect(
      await noted(
        () => phone.weights.set(food, {
          KitchenUnit.piece: null,
          KitchenUnit.cup: 90,
        }),
      ),
      [
        '+ unit_weight content',
        '- unit_weight content',
        '~ unit_weight content in bin',
      ],
    );
    expect(await noted(() => phone.foods.delete(food)), [
      '~ food content in bin',
    ]);
  });

  for (final isLast in [true, false]) {
    test(
      'a package is corrected again after the first correction was erased; '
      'the one who did not know it reads ${isLast ? 'last' : 'first'}',
      () async {
        final other = await SharedPhone.open();
        final bar = await phone.products.keep(
          '2900000000018',
          'Bar',
          kcal(200),
        );
        final id = await phone.recipe('Soup', [
          part('product', bar.key, name: 'Bar'),
        ]);
        final first = await phone.foods.add(
          'First',
          kcal(210),
          copyOf: bar,
          takesPlace: true,
        );
        await other.get([await phone.read()]);
        await other.recipes.rename(id, 'Hot soup');
        await phone.foods.delete(first);
        await phone.store.write((change) => change.emptyBin());
        // Here it is the package again, and still the first correction there.
        await phone.get([await other.read()]);
        Future<Object?> foodOf(SharedPhone it) async =>
            (await it.row(SyncKind.recipe, id)).parts.single['food_key'];
        expect(await foodOf(phone), bar.key);
        expect(await foodOf(other), first.id);
        final second = await phone.foods.add(
          'Second',
          kcal(220),
          copyOf: bar,
          takesPlace: true,
        );
        expect(second.id.compareTo(first.id), greaterThan(0));
        expect(await foodOf(phone), second.id);
        final both = isLast ? [phone, other] : [other, phone];
        for (final it in [...both, ...both]) {
          await it.get([await (it == phone ? other : phone).read()]);
        }
        for (final it in both) {
          expect(await foodOf(it), second.id);
          expect((await it.recipes.read(id)).name, 'Hot soup');
          await expectRowsFit(it);
        }
        expect(told(await phone.read()), told(await other.read()));
      },
    );
  }

  test('targets and the body', () async {
    const body = BodyData(age: 35, heightCm: 168);
    const target = DailyTarget(
      goal: TargetGoal.weight,
      calories: (from: 1900, to: 2000),
    );
    expect(
      await noted(
        () => phone.targets.set(target, from: '2027-03-01', body: body),
      ),
      ['+ body_data content', '+ target content'],
    );
    expect(await noted(() => phone.targets.set(null, from: '2027-03-01')), [
      '+ target content',
      '- target content',
    ]);
    expect(await noted(phone.targets.forgetBody), [
      '+ body_data content',
      '- body_data content',
    ]);
    expect(
      (await phone.view())
          .content(SyncKind.bodyData, bodyId)!
          .values
          .values
          .toSet(),
      {null},
    );
  });

  test('pots and days', () async {
    final recipe = await phone.recipe('Soup', [part('basic', 'X000000')]);
    final meal = (await phone.recipes.read(recipe)).meal;
    late String pot, given;
    expect(
      await noted(
        () async => pot = await phone.pots.cook((
          recipeId: recipe,
          name: 'Soup',
          meal: meal,
          division: (portions: 9, mealsPerDay: null),
          cookedOn: phone.now.single,
        )),
      ),
      ['+ pot content'],
    );
    expect(
      await noted(
        () => phone.pots.take(pot, PotChangeKind.eaten, Portions.one),
      ),
      ['+ day_entry content', '+ pot_change content'],
    );
    expect(
      await noted(
        () async => given = await phone.pots.take(
          pot,
          PotChangeKind.given,
          Portions.one,
        ),
      ),
      ['+ pot_change content'],
    );
    expect(await noted(() => phone.pots.count(pot, Portions.whole(5))), [
      '+ pot_change content knew',
    ]);
    expect(await noted(() => phone.pots.undo(given)), [
      '~ pot_change content in bin',
    ]);
    // The count had taken it in.
    expect((await phone.pots.read(pot)).left, Portions.whole(5));
    expect((await phone.view()).leftInPot(pot), Portions.whole(5));
    expect(await noted(() => phone.pots.delete(pot)), [
      '~ pot content in bin',
      '~ pot_change content in bin pot gone',
      '~ pot_change content pot gone',
      '~ pot_change content pot gone knew',
    ]);
    expect(await noted(() => phone.pots.bringBack(pot)), ['+ pot return']);
    expect((await phone.pots.read(pot)).left, Portions.whole(5));
    expect(await noted(() => phone.pots.throwRest(pot)), [
      '+ pot_change content',
    ]);

    late String typed;
    expect(
      await noted(
        () async => typed = await phone.days.add(Eaten.number('Cake', 300), (
          day: '2027-03-01',
          time: '15:00',
        )),
      ),
      ['+ day_entry content'],
    );
    expect(await noted(() => phone.days.takeBack(typed)), [
      '~ day_entry content in bin',
    ]);
  });

  test('a portion comes back together with the pot that it kept', () async {
    final recipe = await phone.recipe('Soup', [part('basic', 'X000000')]);
    final pot = await phone.pots.cook((
      recipeId: recipe,
      name: 'Soup',
      meal: (await phone.recipes.read(recipe)).meal,
      division: (portions: 9, mealsPerDay: null),
      cookedOn: phone.now.single,
    ));
    final other = await SharedPhone.open();
    await other.get([await phone.read()]);
    await phone.pots.delete(pot);
    other.wait(const Duration(minutes: 5));
    await other.pots.take(pot, PotChangeKind.eaten, Portions.one);
    phone.wait(const Duration(minutes: 9));
    await phone.get([await other.read()]);
    expect((await phone.pots.readAll()).single.left, Portions.whole(8));

    final entry = (await phone.days.read('2027-03-01')).entries.single;
    final removed = await phone.days.remove(entry, backInPot: true);
    expect(await phone.pots.readAll(), isEmpty);
    await expectRowsFit(phone);
    await phone.days.putBack(entry, removed);
    expect((await phone.pots.readAll()).single.left, Portions.whole(8));
    await expectRowsFit(phone);

    // In the bin on its own, it stays there when something else comes back.
    await phone.pots.delete(pot);
    final again = (await phone.days.read('2027-03-01')).entries.single;
    final out = await phone.days.remove(again);
    await phone.days.putBack(again, out);
    expect(await phone.pots.readAll(), isEmpty);
    await expectRowsFit(phone);
  });

  test('the bin: emptied, and after four weeks', () async {
    final id = await phone.recipe('Soup', [part('basic', 'X000000')]);
    final folder = await phone.folders.make('A', recipes: [id]);
    final food = await phone.foods.add('Secret', kcal(1));
    await phone.recipes.delete(id);
    await phone.folders.delete(folder);
    await phone.foods.delete(food);
    for (var day = 0; day < 29; day++) {
      phone.wait(const Duration(days: 1));
      await phone.reopen();
      await expectRowsFit(phone);
    }
    expect(
      await phone.store.select(
        'SELECT * FROM recipe UNION ALL SELECT * FROM recipe',
      ),
      isEmpty,
    );
    final all = await phone.store.select(
      "SELECT * FROM version WHERE table_name != 'device'",
    );
    expect({for (final row in all) row['is_erased']}, {1});
    expect('$all', isNot(contains('Secret')));
    expect({for (final row in all) row['id']}, {id, folder, food.id});
    for (final (kind, id) in [
      (SyncKind.recipe, id),
      (SyncKind.folder, folder),
      (SyncKind.food, food.id),
    ]) {
      expect((await phone.view()).isGone(kind, id), isTrue);
    }
  });

  test('what comes out of a file says so, with the day it was saved', () async {
    final other = await SharedPhone.open();
    final folder = await other.folders.make('A');
    final recipe = await other.recipe('Soup', [
      part('basic', 'X000000'),
    ], folderId: folder);
    final pot = await other.pots.cook((
      recipeId: recipe,
      name: 'Soup',
      meal: (await other.recipes.read(recipe)).meal,
      division: (portions: 9, mealsPerDay: null),
      cookedOn: other.now.single,
    ));
    await other.pots.take(pot, PotChangeKind.eaten, Portions.one);
    await other.pots.count(pot, Portions.whole(4));
    final file = await DataFileStore(other.store)
        .readAll(today: other.now.single);

    phone.wait(const Duration(days: 3));
    expect(await noted(() => DataFileStore(phone.store).add(file)), [
      '+ day_entry content from file',
      '+ folder content from file',
      '+ pot content from file',
      '+ pot_change content from file',
      '+ pot_change content from file knew',
      '+ recipe content from file',
      '+ recipe move in folder from file',
    ]);
    final dates = await phone.store.select(
      'SELECT DISTINCT written_at FROM version WHERE is_copy = 1',
    );
    expect(
      dates.single.values.single,
      DateTime.utc(2027, 3).millisecondsSinceEpoch,
    );
    expect((await phone.pots.read(pot)).left, Portions.whole(4));
    expect((await phone.view()).leftInPot(pot), Portions.whole(4));
    expect(await noted(() => DataFileStore(phone.store).add(file)), isEmpty);
    // From the first change on it is the user's own.
    expect(await noted(() => phone.recipes.rename(recipe, 'Stew')), [
      ...changed,
      // What the recipe was like when the file put it into the folder.
      '~ recipe move in folder from file',
    ]);
    expect(
      (await phone.read()).thing(SyncKind.recipe, recipe)!.used!.isCopy,
      isFalse,
    );
  });

  test('a step that fails leaves nothing behind', () async {
    final id = await phone.recipe('Soup', [part('basic', 'X000000')]);
    expect(
      await noted(
        () => phone.store.write((change) async {
          final first = await change.insert(SyncedTable.folder, {'name': 'A'});
          await expectLater(
            change.update(SyncedTable.recipe, id, {'portions': -1}),
            throwsA(anything),
          );
          await expectLater(
            change.insert(SyncedTable.folder, {'no_column': 1}),
            throwsA(anything),
          );
          await change.delete(SyncedTable.folder, first);
        }),
      ),
      ['+ folder content in bin'],
    );
    expect(
      await noted(
        () => expectLater(
          phone.store.write((change) async {
            await change.update(SyncedTable.recipe, id, {'name': 'B'});
            throw StateError('stop');
          }),
          throwsA(anything),
        ),
      ),
      isEmpty,
    );
  });

  for (final isBehind in [false, true]) {
    test('kept over what another device has changed, with a clock that is '
        '${isBehind ? 'behind' : 'ahead'}', () async {
      final id = await phone.recipe('Soup', [part('basic', 'X000000')]);
      final other = await SharedPhone.open(
        at: firstMoment.add(Duration(hours: isBehind ? 5 : -5)),
      );
      await other.get([await phone.read()]);
      final draft = (await phone.recipes.change(id)).draft.id;
      await phone.meals.setNote(draft, 'Mine');
      await other.recipes.rename(id, 'Theirs');
      await phone.get([await other.read()]);
      expect((await phone.columns('recipe', id))['name'], 'Theirs');

      await phone.recipes.keep(draft);
      await expectRowsFit(phone);
      final row = await phone.columns('recipe', id);
      expect(row['note'], isBehind ? null : 'Mine');
      // Neither has seen the other's: the one that is not used lies in the bin.
      final older = (await phone.view()).older(SyncKind.recipe, id);
      expect(
        older.single.content[isBehind ? 'note' : 'name'],
        isBehind ? 'Mine' : 'Theirs',
      );
    });
  }
}
