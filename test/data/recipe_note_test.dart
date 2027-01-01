// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/loose_meal.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/recipe_note.dart';

import '../domain/nutrition/example_foods.dart' as example;
import 'data_file_test.dart' hide main;
import 'open_helper.dart';
import 'store_helper.dart';

const _text =
    'Fry 2 onions.\n\n  Simmer for 20 min 🌶\n"żółć" & <b>https://x</b>';

/// The note of a recipe, in the store and in files.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<String?> noteOf(Phone phone, String id) async =>
      (await phone.recipes.read(id)).meal.note;

  /// A recipe with [note].
  Future<String> cook(
    Phone phone,
    String? note, {
    String name = 'Chili',
  }) async {
    final meals = OpenMealStore(phone.store);
    final meal = await meals.start(basic('Minced beef', example.beef, 500));
    if (note != null) await meals.setNote(meal.id, note);
    await phone.recipes.save(meal.id, name, portions: 4);
    return meal.id;
  }

  /// All notes in the table, with the kind of their recipe.
  Future<List<String>> notes(Phone phone) async => [
    for (final row in await phone.store.select(
      'SELECT kind, note, deleted_at IS NOT NULL AS is_out FROM recipe '
      'WHERE note IS NOT NULL ORDER BY kind, note',
    ))
      '${row['kind']}${row['is_out'] == 1 ? ' out' : ''}: ${row['note']}',
  ];

  group('the store', () {
    test('has the note word for word after a restart, first of the meal, then '
        'of the recipe', () async {
      final phone = await Phone.open();
      final meals = OpenMealStore(phone.store);
      final meal = await meals.start(basic('Beef', example.beef, 500));
      expect(meal.note, isNull);
      expect((await meals.setNote(meal.id, _text)).note, _text);
      await phone.store.close();
      phone.store = await openStore(phone.folder);
      expect((await OpenMealStore(phone.store).read())!.note, _text);
      await phone.recipes.save(meal.id, 'Chili', portions: 4);
      expect(await noteOf(phone, meal.id), _text);
      expect(await notes(phone), ['saved: $_text']);
    });

    test('is empty if there is nothing to see in it, and can hold the longest '
        'one', () async {
      final phone = await Phone.open();
      final meals = OpenMealStore(phone.store);
      final meal = await meals.start(basic('Beef', example.beef, 500));
      final long = '🌶' * (mostNoteLength ~/ 2);
      expect((await meals.setNote(meal.id, long)).note, long);
      expect((await meals.setNote(meal.id, null)).note, isNull);
      expect(await notes(phone), isEmpty);
    });

    test('a changed note is apart until it is kept; then the version before '
        'has the old one', () async {
      final phone = await Phone.open();
      final meals = OpenMealStore(phone.store);
      final id = await cook(phone, 'Old');
      final (:recipe, :draft) = await phone.recipes.change(id);
      expect(draft.note, 'Old');
      final changed = await meals.setNote(draft.id, 'New');
      expect(await noteOf(phone, id), 'Old');
      final changes = RecipeChanges(from: recipe.meal, to: changed);
      expect(changes.isEmpty, isFalse);
      expect(changes.note, (before: 'Old', now: 'New'));
      expect((await phone.recipes.read(id)).isChanged, isTrue);
      await phone.recipes.keep(draft.id);
      expect(await noteOf(phone, id), 'New');

      final second = (await phone.recipes.change(id)).draft;
      await meals.setNote(second.id, null);
      await phone.recipes.forget(second.id);
      expect(await noteOf(phone, id), 'New');
    });

    test('writing it is an edit, and leaves the ingredients alone', () async {
      final phone = await Phone.open();
      final id = await cook(phone, null);
      Future<Map<String, Object?>> row() async => (await phone.store.select(
        'SELECT edited_no, change_no FROM recipe WHERE id = ?',
        [id],
      )).single;
      Future<Object?> parts() => phone.store.select(
        'SELECT * FROM recipe_ingredient WHERE recipe_id = ?',
        [id],
      );
      final before = await row();
      final had = await parts();
      final draft = (await phone.recipes.change(id)).draft;
      await OpenMealStore(phone.store).setNote(draft.id, 'New');
      await phone.recipes.keep(draft.id);
      final after = await row();
      expect(
        after['edited_no']! as int,
        greaterThan(before['edited_no']! as int),
      );
      expect(after['edited_no'], after['change_no']);
      expect(await parts(), had);
    });

    test('goes along with a copy, more portions, a move, and into the bin and '
        'back', () async {
      final phone = await Phone.open();
      final id = await cook(phone, _text);
      final copy = await phone.recipes.copy(id, 'Copy');
      expect(await noteOf(phone, copy), _text);

      final seen = (await phone.recipes.read(id)).meal;
      final more = seen.scaledTo((portions: 12, mealsPerDay: null));
      expect(more.note, _text, reason: 'its numbers are text');
      final other = await phone.recipes.saveScaled(seen, more, 'For twelve');
      expect(await noteOf(phone, other), _text);

      await phone.recipes.replace(seen, more);
      expect(await noteOf(phone, id), _text);
      final old =
          (await phone.store.select(
                'SELECT id FROM recipe WHERE deleted_at IS NOT NULL',
              )).single['id']!
              as String;
      await phone.store.write(
        (change) => change.restore(SyncedTable.recipe, old),
      );
      expect(await noteOf(phone, old), _text);

      await FolderStore(phone.store).make('Soups', recipes: [id]);
      expect(await noteOf(phone, id), _text);
      await phone.recipes.delete(id);
      await phone.store.write(
        (change) => change.restore(SyncedTable.recipe, id),
      );
      expect(await noteOf(phone, id), _text);
    });

    test('a pot on the stove shows it and cannot change it', () async {
      final phone = await Phone.open();
      final id = await cook(phone, _text);
      final loose = LooseMealStore((await phone.recipes.read(id)).meal);
      expect((await loose.setPortions(id, 9)).note, _text);
      await expectLater(() => loose.setNote(id, 'x'), throwsUnsupportedError);
    });

    test('nothing is stored on a full phone', () async {
      final phone = await Phone.open();
      final id = await cook(phone, 'Old');
      await expectLater(
        phone.store.write((change) async {
          await change.update(SyncedTable.recipe, id, {'note': 'New'});
          throw const StoreException(StoreProblem.diskFull);
        }),
        throwsProblem(StoreProblem.diskFull),
      );
      expect(await noteOf(phone, id), 'Old');
    });
  });

  Map<String, Object?> json(Uint8List bytes) =>
      jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
  Map<String, Object?> recipeIn(Map<String, Object?> file) =>
      (file['recipes']! as List).single as Map<String, Object?>;

  group('the file', () {
    test('is of version 5 only with a note', () async {
      final phone = await Phone.open();
      final id = await cook(phone, null);
      final before = json(await phone.save());
      expect(before['version'], 1);
      expect(recipeIn(before).containsKey('note'), isFalse);
      final draft = (await phone.recipes.change(id)).draft;
      await OpenMealStore(phone.store).setNote(draft.id, _text);
      expect(
        json(await phone.save()),
        before,
        reason: 'nobody has kept it yet',
      );
      await phone.recipes.keep(draft.id);
      final after = json(await phone.save());
      expect(after['version'], 5);
      expect(recipeIn(after)['note'], _text);
    });

    test('brings the note to another phone, once', () async {
      final old = await Phone.open();
      final id = await cook(old, _text);
      final bytes = await old.save();
      final phone = await Phone.open();
      expect((await phone.read(bytes)).added.recipes, 1);
      expect(await noteOf(phone, id), _text);
      expect((await phone.read(bytes)).added.recipes, 0);
      expect(json(await phone.save()), json(bytes));
    });

    test('with another note has another recipe; what is here stays', () async {
      final old = await Phone.open();
      final id = await cook(old, 'Theirs');
      final phone = await Phone.open();
      await phone.read(await old.save());
      final draft = (await phone.recipes.change(id)).draft;
      await OpenMealStore(phone.store).setNote(draft.id, 'Mine');
      await phone.recipes.keep(draft.id);
      final bytes = await old.save();
      expect((await phone.read(bytes)).added.recipes, 1);
      expect((await phone.read(bytes)).added.recipes, 0);
      expect(await noteOf(phone, id), 'Mine');
      final all = await phone.recipes.readAll();
      expect({for (final it in all) it.name}, {'Chili', 'Chili (2)'});
    });

    test('for a friend has it', () async {
      final old = await Phone.open();
      final id = await cook(old, _text);
      final file = await old.data.readPicked(
        PickedRecipes({id}),
        today: DateTime(2026, 12, 31),
      );
      expect(file.recipes.single.note, _text);
      expect(decodeDataFile(encodeDataFile(file)).recipes.single.note, _text);
    });

    test('is refused with a wrong note, and nothing is added', () async {
      final old = await Phone.open();
      await cook(old, 'x' * mostNoteLength);
      final good = await old.save();
      expect(decodeDataFile(good).recipes.single.note, hasLength(10000));
      final phone = await Phone.open();
      for (final wrong in <Object?>[
        1,
        true,
        <Object?>[],
        <String, Object?>{},
        '',
        ' \n\t',
        '\u200b',
        'a\u0000b',
        '\ud83d',
        'x' * (mostNoteLength + 1),
      ]) {
        final file = json(good);
        recipeIn(file)['note'] = wrong;
        await expectLater(
          () async => phone.read(utf8.encode(jsonEncode(file))),
          throwsFile(FileProblem.damaged),
          reason: '$wrong',
        );
      }
      expect(await phone.recipes.readAll(), isEmpty);
    });

    test('of an older version has no note, but can still be read', () async {
      final old = await Phone.open();
      await cook(old, null);
      final file = json(await old.save());
      expect(
        decodeDataFile(utf8.encode(jsonEncode(file))).recipes.single.note,
        isNull,
      );
      recipeIn(file)['note'] = 'Stir';
      expect(
        () => decodeDataFile(utf8.encode(jsonEncode(file))),
        throwsFile(FileProblem.damaged),
      );
    });

    test('hides nothing in the note', () async {
      final old = await Phone.open();
      await cook(old, 'Stir');
      final file = json(await old.save());
      recipeIn(file)['note'] = '\u202eStir\u200b\r\n\ttwice \u2028now\n\n';
      expect(
        decodeDataFile(utf8.encode(jsonEncode(file))).recipes.single.note,
        'Stir\n twice\nnow',
      );
    });
  });

  test(
    'five hundred recipes with the longest note fit into one file',
    () async {
      final old = await Phone.open();
      final id = await cook(old, 'ż' * mostNoteLength);
      final one = (await old.data.readAll(today: DateTime(2026)))
          .recipes
          .single;
      final file = DataFile(
        savedOn: DateTime.utc(2026),
        foods: const [],
        recipes: [
          for (var i = 0; i < 500; i++)
            FileRecipe(
              id: '$i'.padLeft(32, '0'),
              name: 'Dish $i',
              portions: 4,
              note: one.note,
              ingredients: one.ingredients,
            ),
        ],
      );
      expect(decodeDataFile(encodeDataFile(file)).recipes, hasLength(500));
      expect(await noteOf(old, id), hasLength(mostNoteLength));
    },
  );
}
