// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/cloud_file.dart';
import 'package:macromamba/data/cloud_sync.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/sync/content.dart';

import 'memory_cloud_folder.dart';
import 'shared_store_harness.dart';

const _recipes = 500, _days = 365, _perDay = 8;

/// A food as the basic ones are, with a number of its own for every nutrient.
String _valuesOf(int food) => encodeAmounts(
  Nutrients({
    for (final (i, it) in Nutrient.all.indexed)
      it: Amount.known((food * 7919 + i * 104729) % 9973 / 100),
  }),
);

void main() {
  test('500 recipes and a year of days, off the thread of the pages and with '
      'progress', () async {
    final a = await SharedPhone.open(), b = await SharedPhone.open();
    final foods = await a.store.write((change) async {
      // As many as there are basic foods, about.
      final parts = [
        for (var i = 0; i < 1000; i++)
          {
            ...part('basic', 'X00000$i', name: 'A food as it is called $i'),
            'nutrients': _valuesOf(i),
          },
      ];
      for (var i = 0; i < _recipes; i++) {
        final id = await change.insert(SyncedTable.recipe, {
          'kind': 'saved',
          'name': 'Recipe $i',
          'portions': 4,
          'note': 'Cook it for ${i % 50} minutes and stir now and then.',
        });
        for (var k = 0; k < 10; k++) {
          final it = parts[(i * 37 + k * 101) % parts.length];
          await change.insert(SyncedTable.recipeIngredient, {
            ...it,
            'recipe_id': id,
            'position': k,
          });
        }
      }
      for (var i = 0; i < _days * _perDay; i++) {
        final day = DateTime.utc(2026, 3, 1 + i ~/ _perDay);
        await change.insert(SyncedTable.dayEntry, {
          'day': '$day'.substring(0, 10),
          'time': '${'${8 + i % _perDay}'.padLeft(2, '0')}:15',
          'kind': 'basic',
          'source_key': 'X00000${i % 10}',
          'name': 'A food as it is called',
          'amount': 100.0 + i % 90,
          'unit': 'g',
          'grams': 100.0 + i % 90,
          'nutrients': _valuesOf(i),
        });
      }
      return parts.length;
    });
    expect(foods, 1000);

    final folder = MemoryCloudFolder();
    var isSet = false;
    for (final password in [null, 'secret']) {
      // The longest time in which a page could not draw.
      Future<void> timed(String what, SharedPhone phone) async {
        final seen = <CloudProgress>[];
        final sync = CloudSync(phone.store, folder, onProgress: seen.add);
        var longest = 0;
        var isOver = false;
        final watch = Stopwatch()..start(), beat = Stopwatch()..start();
        Future<void> tick() async {
          while (!isOver) {
            beat.reset();
            await Future<void>.delayed(Duration.zero);
            if (beat.elapsedMilliseconds > longest) {
              longest = beat.elapsedMilliseconds;
            }
          }
        }

        final ticking = tick();
        final result = password != null && !isSet
            ? await sync.setPassword(
                {...SyncArea.values},
                from: null,
                to: password,
              )
            : await sync.run({...SyncArea.values}, password: password);
        isSet = isSet || result.hasNewPassword;
        isOver = true;
        await ticking;
        expect(result.outcome, CloudOutcome.done);
        expect(result.notes, isEmpty);
        // ignore: avoid_print
        print(
          '${password == null ? 'open' : 'locked'}, $what: '
          '${watch.elapsedMilliseconds} ms, at most $longest ms apart, '
          'progress ${seen.length} times',
        );
        expect(longest, lessThan(2000), reason: what);
        expect({for (final it in seen) it.step}, contains(CloudStep.writing));
        for (final it in seen) {
          expect(it.done, inInclusiveRange(0, 1));
        }
      }

      await timed('the first phone writes', a);
      for (final MapEntry(key: name, value: bytes) in folder.files.entries) {
        if (CloudName.of(name)!.device != a.id) continue;
        // ignore: avoid_print
        print('${CloudName.of(name)!.area}: ${bytes.length} bytes');
      }
      await timed('the second reads and writes', b);
      await timed('nothing new', b);
      await timed('the first reads what it has', a);
      if (password == null) {
        await b.days.add(Eaten.number('Cake', 300), (
          day: '2027-03-01',
          time: '15:00',
        ));
        await timed('one meal more, written', b);
        await timed('one meal more, read', a);
      }
    }
    expect((await a.read())[SyncArea.days], (await b.read())[SyncArea.days]);
    expect(await b.recipes.readAll(), hasLength(_recipes));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
