// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/cloud_file.dart';
import 'package:macromamba/data/cloud_state.dart';
import 'package:macromamba/data/cloud_sync.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/shared_device.dart';

import 'memory_cloud_folder.dart';
import 'shared_store_harness.dart';

/// Try more with `--dart-define=TIMES=10`; more than 20 repeat some.
const _times = int.fromEnvironment('TIMES', defaultValue: 1);

/// Made-up histories through the real stores, and the same writes through the
/// rules in memory. After every step both must say the same, and in the end all
/// devices too.
void main() {
  const barcode = '2900000000018';

  /// One thing that somebody does. Null if there was nothing to do it with.
  Future<String?> step(SharedPhone it, Random random, List<int> all) async {
    Future<List<String>> ids(String table, String where) async => [
      for (final row in await it.store.select(
        'SELECT id FROM $table WHERE $where ORDER BY id',
      ))
        row['id']! as String,
    ];
    Future<String?> any(String table, [String where = '1']) async {
      final all = await ids(table, 'deleted_at IS NULL AND $where');
      return all.isEmpty ? null : pick(random, all);
    }

    Future<String?> anyInBin(String table, [String where = '1']) async {
      final all = await ids(table, 'deleted_at IS NOT NULL AND $where');
      return all.isEmpty ? null : pick(random, all);
    }

    Future<void> put(
      SyncKind kind,
      String id, {
      void Function(SharedChange)? and,
    }) async {
      final content = await it.row(kind, id);
      await it.remember((change) {
        change.put(kind, id, content);
        and?.call(change);
      });
    }

    final name = 'N${random.nextInt(1000)}';
    final (day, time) = (
      '2027-03-0${1 + random.nextInt(3)}',
      '${10 + random.nextInt(10)}:00',
    );
    final what = pick(random, all);
    switch (what) {
      case 0 || 1:
        final food = await any('food');
        final folder = await any('folder');
        final id = await it.recipe(name, [
          part('basic', 'X000000', grams: 1 + random.nextInt(500)),
          if (food != null) part('own', food, name: 'as typed'),
          if (random.nextBool()) part('product', 'product:$barcode'),
        ], folderId: folder);
        final content = await it.row(SyncKind.recipe, id);
        await it.remember((change) {
          change.put(SyncKind.recipe, id, content);
          if (folder != null) change.move(id, folder);
        });
        // The store copies what the food says when it is picked.
        if (food != null) {
          final row = await it.row(SyncKind.food, food);
          await it.store.write((change) async {
            for (final row2 in await change.select(
              "SELECT id FROM recipe_ingredient WHERE food_source = 'own' "
              'AND recipe_id = ?',
              [id],
            )) {
              await change.copyFoodInto(
                row2['id']! as String,
                foodName: row['name']! as String,
                nutrients: row['nutrients']! as String,
              );
            }
          });
        }
      case 2:
        final id = await any('recipe', "kind = 'saved'");
        if (id == null) return null;
        await it.recipes.rename(id, name);
        await put(SyncKind.recipe, id);
      case 3 || 4:
        // Begin to change a recipe, or go on and keep it.
        final drafts = await ids(
          'recipe',
          "kind = 'draft' AND deleted_at IS NULL",
        );
        if (drafts.isEmpty || random.nextInt(3) == 0) {
          final id = await any('recipe', "kind = 'saved'");
          if (id == null) return null;
          await it.recipes.change(id);
        } else {
          final draft = pick(random, drafts);
          final row = await it.columns('recipe', draft);
          final id = row['origin_id']! as String;
          if ((await ids('recipe', "id = '$id'")).isEmpty) return null;
          final name = (await it.row(SyncKind.recipe, id))['name'];
          await it.meals.setNote(draft, 'Note $time');
          await it.recipes.keep(draft);
          // What was kept, whichever version is used now.
          final data = await it.read();
          final no =
              (await it.store.select(
                    'SELECT last_change_no AS no FROM own_device WHERE device_id = ?',
                    [it.id],
                  )).single['no']!
                  as int;
          final kept = data
              .thing(SyncKind.recipe, id)!
              .contents[(by: it.id, no: no)]!
              .content!;
          expect((kept['note'], kept['name']), ('Note $time', name));
          await it.remember(
            (change) => change.put(
              SyncKind.recipe,
              id,
              kept,
              from: (
                by: row['begun_by']! as String,
                no: row['begun_no']! as int,
              ),
            ),
          );
        }
      case 5:
        final id = await any('recipe', "kind = 'saved'");
        if (id == null) return null;
        await it.recipes.delete(id);
        await it.remember((change) => change.delete(SyncKind.recipe, id));
      case 6:
        final id = await anyInBin('recipe', "kind = 'saved'");
        if (id == null) return null;
        await it.recipes.bringBack(id);
        await it.remember((change) => change.bringBack(SyncKind.recipe, id));
      case 7 || 8:
        final id = await any('recipe', "kind = 'saved'");
        if (id == null) return null;
        final folder = random.nextInt(3) == 0 ? null : await any('folder');
        if ((await it.columns('recipe', id))['folder_id'] == folder) {
          return null;
        }
        await it.folders.move([id], folder);
        await it.remember((change) => change.move(id, folder));
      case 9:
        if ((await any('folder')) case final id? when random.nextBool()) {
          await it.folders.delete(id);
          await it.remember((change) => change.delete(SyncKind.folder, id));
        } else {
          final id = await it.folders.make(name);
          await put(SyncKind.folder, id);
        }
      case 10:
        final id = await anyInBin('folder');
        if (id == null) return null;
        await it.folders.bringBack(id);
        await it.remember((change) => change.bringBack(SyncKind.folder, id));
      case 11:
        final food = await it.foods.add(name, kcal(random.nextInt(900)));
        await put(SyncKind.food, food.id);
      case 12:
        final all = await it.foods.readAll();
        if (all.isEmpty) return null;
        final food = pick(random, all);
        await it.foods.change(food, name, kcal(random.nextInt(900)));
        await put(SyncKind.food, food.id);
      case 13:
        final id = await any('food');
        if (id == null) return null;
        final food = (await it.foods.readAll()).firstWhere((it) => it.id == id);
        await it.foods.delete(food);
        await it.remember((change) => change.delete(SyncKind.food, id));
      case 14:
        final id = await anyInBin('food', 'barcode IS NULL');
        if (id == null) return null;
        await it.foods.bringBack(id);
        await it.remember((change) => change.bringBack(SyncKind.food, id));
      case 15:
        if (random.nextBool()) {
          await it.products.keep(barcode, name, kcal(200));
          await put(SyncKind.product, 'product:$barcode');
        } else {
          final product = (await it.products.readAll()).firstOrNull;
          if (product == null) return null;
          final food = await it.foods.add(
            name,
            kcal(210),
            copyOf: product,
            takesPlace: true,
          );
          await put(
            SyncKind.food,
            food.id,
            and: (change) => change.useOwnFood('product', product.key, food.id),
          );
        }
      case 16:
        final food = (await it.foods.readAll()).firstOrNull;
        if (food == null) return null;
        final grams = random.nextInt(3) == 0 ? null : 10.0 + random.nextInt(9);
        final id = 'unit_weight:piece:own:${food.id}';
        final isThere = (await ids(
          'unit_weight',
          "id = '$id' AND deleted_at IS NULL",
        )).isNotEmpty;
        if (grams == null && !isThere) return null;
        await it.weights.set(food, {KitchenUnit.piece: grams});
        if (grams == null) {
          await it.remember((change) => change.delete(SyncKind.unitWeight, id));
        } else {
          await put(SyncKind.unitWeight, id);
        }
      case 17:
        final recipe = await any('recipe', "kind = 'saved'");
        if (recipe == null) return null;
        final meal = (await it.recipes.read(recipe)).meal;
        final id = await it.pots.cook((
          recipeId: recipe,
          name: name,
          meal: meal,
          division: (portions: 9, mealsPerDay: null),
          cookedOn: it.now.single,
        ));
        await put(SyncKind.pot, id);
      case 18 || 19:
        final pot = await any('pot');
        if (pot == null) return null;
        final kind = pick(random, [PotChangeKind.eaten, PotChangeKind.given]);
        final id = await it.pots.take(
          pot,
          kind,
          Portions.one,
          at: random.nextBool() ? null : (day: day, time: time),
        );
        final change = await it.row(SyncKind.potChange, id);
        final entry = change['entry_id'] as String?;
        final entryRow = entry == null
            ? null
            : await it.row(SyncKind.dayEntry, entry);
        await it.remember((its) {
          its.put(SyncKind.potChange, id, change);
          if (entry != null) its.put(SyncKind.dayEntry, entry, entryRow!);
        });
      case 20:
        final pot = await any('pot');
        if (pot == null) return null;
        final id = await it.pots.count(pot, Portions.whole(random.nextInt(9)));
        await put(SyncKind.potChange, id);
      case 21:
        final entry = await _entry(it, random);
        if (entry == null) return null;
        final before = entry.potChangeId;
        final hadChange =
            before != null &&
            (await ids(
              'pot_change',
              "id = '$before' AND deleted_at IS NULL",
            )).isNotEmpty;
        await it.days.change(
          entry,
          entry.kind == DayEntryKind.pot
              ? entry.eaten.inPortions(1 + random.nextInt(3))
              : Eaten.number(name, 300),
          (day: day, time: time),
        );
        final row = await it.row(SyncKind.dayEntry, entry.id);
        final now = row['pot_change_id'] as String?;
        final changeRow = now == null || now == before
            ? null
            : await it.row(SyncKind.potChange, now);
        await it.remember((change) {
          if (hadChange && changeRow != null) {
            change
              ..delete(SyncKind.potChange, before)
              ..put(SyncKind.potChange, now!, changeRow);
          }
          change.put(SyncKind.dayEntry, entry.id, row);
        });
      case 22:
        final entry = await _entry(it, random);
        if (entry == null) return null;
        final removed = await it.days.remove(
          entry,
          backInPot: random.nextBool(),
        );
        await it.remember((change) {
          if (removed != null) {
            change.delete(SyncKind.potChange, entry.potChangeId!);
          }
          change.delete(SyncKind.dayEntry, entry.id);
        });
        if (random.nextBool()) return 'remove';
        it.wait(const Duration(seconds: 2));
        final wasInBin = {...await ids('pot', 'deleted_at IS NOT NULL')};
        await it.days.putBack(entry, removed);
        final cameBack = wasInBin.difference({
          ...await ids('pot', 'deleted_at IS NOT NULL'),
        });
        final row = await it.row(SyncKind.dayEntry, entry.id);
        final now = row['pot_change_id'] as String?;
        final changeRow = now == null || now == entry.potChangeId
            ? null
            : await it.row(SyncKind.potChange, now);
        await it.remember((change) {
          change.bringBack(SyncKind.dayEntry, entry.id);
          for (final pot in cameBack) {
            change.bringBack(SyncKind.pot, pot);
          }
          if (changeRow != null) {
            change
              ..put(SyncKind.potChange, now!, changeRow)
              ..put(SyncKind.dayEntry, entry.id, row);
          } else if (removed != null) {
            change.bringBack(SyncKind.potChange, entry.potChangeId!);
          }
        });
      case 23:
        if ((await any('pot')) case final id? when random.nextBool()) {
          await it.pots.delete(id);
          await it.remember((change) => change.delete(SyncKind.pot, id));
        } else if ((await anyInBin('pot')) case final id?) {
          await it.pots.bringBack(id);
          await it.remember((change) => change.bringBack(SyncKind.pot, id));
        } else {
          return null;
        }
      case 24:
        final id = await it.days.add(Eaten.number(name, 250), (
          day: day,
          time: time,
        ));
        await put(SyncKind.dayEntry, id);
      case 25:
        await it.store.write((change) => change.emptyBin());
        it.memory = it.memory.tidied(now: it.at, isOver: (_) => true);
    }
    return '$what';
  }

  Future<void> expectSame(SharedPhone phone, String reason) async {
    final data = await phone.read();
    final (stored, remembered) = (told(data), told(phone.memory));
    for (final key in {...stored.keys, ...remembered.keys}) {
      expect(stored[key], remembered[key], reason: '$reason: $key');
    }
  }

  Future<void> run(
    int seed, {
    required int phones,
    required int steps,
    List<int>? about,
    bool isThroughCloud = false,
  }) async {
    final random = Random(seed);
    final all = [for (var i = 0; i < phones; i++) await SharedPhone.open()];
    for (final it in all) {
      it.memory = await it.read();
      // One clock is a little ahead.
      it.wait(Duration(minutes: all.indexOf(it) * 7));
    }
    final which = about ?? [for (var i = 0; i < 26; i++) i];
    final done = <String>[];
    bool Function(int) overAt(SharedPhone it) =>
        (date) => date < it.at - const Duration(hours: 30).inMilliseconds;
    final cloud = isThroughCloud ? _Cloud(random, all) : null;
    Future<void> sync(SharedPhone it, List<SharedPhone> others) async {
      if (cloud != null) return cloud.sync(it);
      final theirs = [for (final it in others) await it.read()];
      await it.get(theirs, isOver: overAt(it));
      it.memory = [for (final it in others) it.memory]
          .fold(it.memory, (all, it) => all.joinedWith(it))
          .tidied(now: it.at, isOver: overAt(it));
    }

    if (about != null) {
      // Few things that everybody has, so that they meet.
      for (final what in [11, 9, 0, 17]) {
        await step(all.first, random, [what]);
        all.first.wait(const Duration(minutes: 1));
      }
      for (final it in all.skip(1)) {
        await sync(it, [all.first]);
      }
    }
    for (var i = 0; i < steps; i++) {
      final passed = Duration(minutes: 1 + random.nextInt(120));
      for (final it in all) {
        it.wait(passed);
      }
      final it = pick(random, all);
      final index = all.indexOf(it);
      if (phones > 1 && random.nextInt(7) == 0) {
        final other = pick(random, [...all]..remove(it));
        done.add('$index reads ${all.indexOf(other)}');
        if (cloud != null) {
          done.add(await cloud.syncBadly(it));
        } else {
          await sync(it, [other]);
        }
      } else {
        try {
          final what = await step(it, random, which);
          if (what == null) continue;
          done.add('$index does $what');
        } on StoreException {
          // Nothing of it has happened.
          done.add('$index could not');
        }
      }
      final reason = 'seed $seed, $done';
      await expectSame(it, reason);
      await expectRowsFit(it);
      await _expectSameLeft(it, reason);
    }
    // Everybody reads everybody, twice, as the bin is tidied after that.
    for (var round = 0; round < (cloud == null ? 2 : 3); round++) {
      for (final it in all) {
        await sync(it, [...all]..remove(it));
        await expectSame(it, 'seed $seed, $done, at the end');
        await expectRowsFit(it);
      }
    }
    await cloud?.expectQuiet();
    final ends = [for (final it in all) await it.view()];
    for (final kind in SyncKind.values) {
      for (final it in ends) {
        expect(it.inUse(kind), ends.first.inUse(kind), reason: 'seed $seed');
        for (final id in it.inUse(kind)) {
          expect(
            it.content(kind, id),
            ends.first.content(kind, id),
            reason: 'seed $seed, $done',
          );
        }
      }
    }
    for (final it in all) {
      await it.store.close();
    }
  }

  test('one phone: the store says what the rules say', () async {
    for (var seed = 0; seed < 30 * _times; seed++) {
      await run(seed, phones: 1, steps: 50);
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));

  test('two or three phones that read each other', () async {
    for (var seed = 1000; seed < 1000 + 50 * _times; seed++) {
      await run(seed, phones: 2 + seed % 2, steps: 50);
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));

  test('two or three phones that meet in the cloud', () async {
    for (var seed = 4000; seed < 4000 + 30 * _times; seed++) {
      await run(
        seed,
        phones: 2 + seed % 2,
        steps: 40,
        about: switch (seed % 3) {
          0 => null,
          1 => const [18, 18, 19, 20, 21, 21, 22, 22, 23, 23, 24],
          _ => const [
            2, 3, 3, 4, 4, 5, 6, 6, 7, 9, 10, 12, 13, 14, 15, 15, 16, 25, //
          ],
        },
        isThroughCloud: true,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));

  test('two or three phones that correct a package again and again', () async {
    for (var seed = 5000; seed < 5000 + 25 * _times; seed++) {
      await run(
        seed,
        phones: 2 + seed % 2,
        steps: 30,
        about: const [0, 2, 3, 4, 4, 13, 13, 15, 15, 15, 25, 25],
        isThroughCloud: seed % 5 == 0,
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));

  test('two or three phones with one pot', () async {
    for (var seed = 2000; seed < 2000 + 50 * _times; seed++) {
      await run(
        seed,
        phones: 2 + seed % 2,
        steps: 25,
        about: [18, 18, 19, 20, 21, 21, 22, 22, 23, 23],
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));

  test('two or three phones with one recipe', () async {
    for (var seed = 3000; seed < 3000 + 50 * _times; seed++) {
      await run(
        seed,
        phones: 2 + seed % 2,
        steps: 25,
        about: [2, 3, 3, 4, 4, 5, 6, 6, 7, 9, 10, 12, 13, 14, 15, 16],
      );
    }
  }, timeout: const Timeout(Duration(minutes: 10 * _times)));
}

/// The same phones, but each reads what the others have put into a folder. Beside
/// it goes what the rules say of it: what a phone has in a file is what its
/// memory had when it wrote that, and what it has read it says itself.
final class _Cloud {
  _Cloud(this.random, this.phones)
    : password = random.nextInt(8) == 0 ? 'secret' : null;

  final Random random;
  final List<SharedPhone> phones;
  final String? password;
  final files = <String, Uint8List>{};
  final written = <String, SharedData>{};
  late final folders = {
    for (final it in phones) it.id: MemoryCloudFolder(files),
  };
  late final syncs = {for (final it in phones) it.id: _new(it)};

  CloudSync _new(SharedPhone it) => CloudSync(it.store, folders[it.id]!);

  Future<CloudState> _stateOf(SharedPhone it) async => CloudState.of(
    await it.store.readSetting(SettingKey.cloud),
    device: it.id,
  );

  Future<CloudResult?> _run(SharedPhone it) async {
    final before = (await _stateOf(it)).seen;
    CloudResult? result;
    try {
      result = await syncs[it.id]!.run({
        ...SyncArea.values,
      }, password: password);
    } on Stopped {
      syncs[it.id] = _new(it);
    }
    final read = [
      for (final MapEntry(key: (area, device), value: number)
          in (await _stateOf(it)).seen.entries)
        if (before[(area, device)] != number)
          written['${CloudName(area.name, device, number)}']!.only({area}),
    ];
    if (read.isNotEmpty) {
      it.memory = read
          .fold(it.memory, (all, it) => all.joinedWith(it))
          .tidied(now: it.at, isOver: (_) => false);
    }
    for (final name in files.keys) {
      if (CloudName.of(name)!.device == it.id) written[name] ??= it.memory;
    }
    return result;
  }

  Future<void> sync(SharedPhone it) async {
    folders[it.id]!
      ..reset()
      ..shows = null;
    final result = await _run(it);
    expect(result!.outcome, CloudOutcome.done);
  }

  /// Stopped or cut off anywhere, with files that arrive late, or all read a
  /// second time.
  Future<String> syncBadly(SharedPhone it) async {
    final folder = folders[it.id]!..reset();
    final what = random.nextInt(6);
    final at = random.nextInt(14);
    final hidden = random.nextInt(3);
    folder.shows = what != 0
        ? null
        : (names) => [
            for (final it in names)
              if (it.hashCode % 3 != hidden) it,
          ];
    switch (what) {
      case 1:
        folder.stopAt = at;
      case 2:
        folder.failAt = at;
      case 3:
        // The other way round, and nothing in it is known any more.
        folder.shows = (names) => names.toList().reversed;
        await syncs[it.id]!.forget();
    }
    await _run(it);
    return 'through the cloud: $what $at $hidden';
  }

  /// Everybody has everything, so nobody has anything to write.
  Future<void> expectQuiet() async {
    for (final it in phones) {
      await sync(it);
      expect(folders[it.id]!.done, ['list']);
    }
    expect(files, hasLength(3 * phones.length));
  }
}

Future<DayEntry?> _entry(SharedPhone it, Random random) async {
  final days = await it.days.readDays('2027-01-01', '2028-01-01');
  final all = [for (final day in days.values) ...day!.entries]
    ..sort((a, b) => a.id.compareTo(b.id));
  return all.isEmpty ? null : pick(random, all);
}

/// What the pages show as left is what the rules say (D-050, 7).
Future<void> _expectSameLeft(SharedPhone it, String reason) async {
  final view = await it.view();
  final pots = await it.pots.readAll();
  expect({for (final pot in pots) pot.id}, view.inUse(SyncKind.pot));
  for (final pot in pots) {
    final left = view.leftInPot(pot.id);
    expect(
      pot.left,
      left > Portions.none ? left : Portions.none,
      reason: reason,
    );
  }
}
