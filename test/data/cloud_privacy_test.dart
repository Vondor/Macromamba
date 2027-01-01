// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/clock.dart';
import 'package:macromamba/data/cloud_file.dart';
import 'package:macromamba/data/cloud_sync.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

import 'memory_cloud_folder.dart';
import 'shared_store_harness.dart';

/// Only what somebody has switched on leaves the phone.
void main() {
  /// Name, first line and content of all files, as anybody can read them.
  Future<String> all(Map<String, Uint8List> files) async {
    final text = StringBuffer();
    for (final MapEntry(key: name, value: bytes) in files.entries) {
      final file = CloudFile.read(CloudName.of(name)!, bytes);
      text
        ..writeln(name)
        ..writeln(latin1.decode(bytes))
        ..writeln(utf8.decode((await file.open(null))!));
    }
    return '$text';
  }

  /// Every word, id and large number of these [areas], wherever the store has it:
  /// in the rows, in what is left of erased ones and in the versions.
  Future<Set<String>> marks(SharedPhone phone, Set<SyncArea> areas) async {
    final found = <String>{};
    void add(Object? value) {
      switch (value) {
        case final String text:
          found.addAll(
            RegExp(r'LEAK\d+|77\d{5,}|[0-9a-f]{32}|\d{4}-\d\d-\d\d')
                .allMatches(text)
                .map((it) => it[0]!),
          );
        case final num number when number > 1000000:
          found.add('${number.round()}');
      }
    }

    for (final table in SyncedTable.values) {
      if (!areas.contains(table.kind?.area)) continue;
      for (final row in [
        ...await phone.store.select('SELECT * FROM ${table.sqlName}'),
        for (final it in ['version', 'erased'])
          ...await phone.store.select(
            'SELECT * FROM $it WHERE table_name = ?',
            [table.sqlName],
          ),
      ]) {
        row.values.forEach(add);
      }
    }
    return found;
  }

  test(
    'with one switch on, nothing of the other areas is in any file',
    () async {
      final files = <String, Uint8List>{};
      final a = await SharedPhone.open(), b = await SharedPhone.open();
      var mark = 0;
      String word() => 'LEAK${1000 + mark++}';
      double number() => 7700000.0 + mark++;

      // The kitchen first. Nothing later belongs to it, so neither a time nor a
      // number of a later write may be there.
      final food = await a.foods.add('Quark', kcal(70));
      final chili = await a.recipe('Chili', [
        part('own', food.id, name: 'Quark'),
        part('basic', 'X000000'),
      ]);
      final gone = await a.recipe('Soup', [part('basic', 'X000000')]);
      await a.recipes.delete(gone);
      await a.folders.make('Dinner', recipes: [chili]);
      final kitchen = await marks(a, {SyncArea.kitchen});
      for (final it in [a, b]) {
        await CloudSync(
          it.store,
          MemoryCloudFolder(files),
        ).run({...SyncArea.values});
      }

      // Days, pots and targets on both, with a part of it in the bin, erased or
      // said anew, on one and on the other.
      for (final it in [a, b]) {
        it.wait(const Duration(days: 1));
        final pot = await it.pots.cook((
          recipeId: chili,
          name: word(),
          meal: (await it.recipes.read(chili)).meal,
          division: (portions: 9, mealsPerDay: null),
          cookedOn: it.now.single,
        ));
        await it.pots.take(pot, PotChangeKind.eaten, Portions.whole(2));
        await it.pots.take(pot, PotChangeKind.given, Portions.whole(1));
        await it.pots.count(pot, Portions.whole(4));
        for (var i = 0; i < 4; i++) {
          final id = await it.days.add(Eaten.number(word(), number()), (
            day: '2027-03-0${i + 2}',
            time: '15:00',
          ));
          if (i.isOdd) {
            await it.store.write((c) => c.delete(SyncedTable.dayEntry, id));
          }
        }
        final wasted = await it.pots.cook((
          recipeId: chili,
          name: word(),
          meal: (await it.recipes.read(chili)).meal,
          division: (portions: 3, mealsPerDay: null),
          cookedOn: it.now.single,
        ));
        await it.pots.delete(wasted);
        for (final day in ['2027-03-02', '2027-03-04']) {
          await it.targets.set(
            DailyTarget(
              goal: TargetGoal.weight,
              isOwn: true,
              calories: (from: number(), to: number()),
              protein: (from: number(), to: number()),
              mealCalories: number(),
              mealProtein: number(),
            ),
            from: day,
            body: BodyData(
              age: 47,
              heightCm: number(),
              weightKg: number(),
              wantedKg: number(),
              slimKg: number(),
            ),
          );
        }
      }
      // Each knows what the other said, as rows of the version table.
      final both = <String, Uint8List>{};
      final direct = [
        for (final it in [a, b]) CloudSync(it.store, MemoryCloudFolder(both)),
      ];
      for (final it in [...direct, ...direct]) {
        await it.run({...SyncArea.values});
      }
      await a.targets.forgetBody();
      final early = {
        for (final it in [a, b])
          ...await marks(it, {SyncArea.days, SyncArea.body}),
      };
      // And what is in the bin is erased, so that only its id is left.
      for (final it in [a, b]) {
        for (var i = 0; i < 31; i++) {
          it.wait(const Duration(days: 1));
          await it.reopen();
        }
      }
      expect(await a.store.select('SELECT * FROM erased'), isNotEmpty);

      // The one id of all body data says nothing: every phone has the same.
      final leaks = {
        ...early,
        for (final it in [a, b])
          ...await marks(it, {SyncArea.days, SyncArea.body}),
      }.difference(kitchen)..removeAll([bodyId, a.id, b.id, chili]);
      expect(leaks.length, greaterThan(70));

      for (final it in [a, b]) {
        files.clear();
        final sync = CloudSync(it.store, MemoryCloudFolder(files));
        expect((await sync.run({SyncArea.kitchen})).outcome, CloudOutcome.done);
        expect(files, hasLength(1));
        final text = await all(files);
        expect(text, contains('Chili'));
        expect(
          text,
          isNot(matches(RegExp('LEAK|"target|"body|"pot|"day|weight_kg'))),
        );
        expect(leaks.where(text.contains), isEmpty);

        // The same for each of the others, and this test would see it.
        for (final (on, off) in [
          (SyncArea.days, SyncArea.body),
          (SyncArea.body, SyncArea.days),
        ]) {
          await sync.run({on});
          expect(files, hasLength(1));
          final text = await all(files);
          final its = await marks(it, {on});
          expect(its.where(text.contains), hasLength(greaterThan(5)));
          final others = (await marks(it, {
            off,
            SyncArea.kitchen,
          })).difference(its)..removeAll([bodyId, a.id, b.id]);
          expect(others, isNotEmpty);
          expect(others.where(text.contains), isEmpty, reason: on.name);
        }
      }
    },
  );

  test(
    'what is written for the day changes no byte about the recipes',
    () async {
      final phone = await SharedPhone.open();
      final chili = await phone.recipe('Chili', [part('basic', 'X000000')]);
      final files = <String, Uint8List>{};
      final sync = CloudSync(phone.store, MemoryCloudFolder(files));
      await sync.run({SyncArea.kitchen});
      final before = {...files};
      phone.wait(keptFor);
      final pot = await phone.pots.cook((
        recipeId: chili,
        name: 'Pot',
        meal: (await phone.recipes.read(chili)).meal,
        division: (portions: 4, mealsPerDay: 2),
        cookedOn: phone.now.single,
      ));
      await phone.pots.take(pot, PotChangeKind.eaten, Portions.whole(1));
      await phone.pots.delete(pot);
      await phone.targets.set(
        null,
        from: '2027-03-01',
        body: const BodyData(weightKg: 77),
      );
      await sync.run({SyncArea.kitchen});
      expect(files, before);
    },
  );
}
