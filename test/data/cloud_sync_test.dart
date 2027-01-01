// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/cloud_file.dart';
import 'package:macromamba/data/cloud_folder.dart';
import 'package:macromamba/data/cloud_state.dart';
import 'package:macromamba/data/cloud_sync.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_view.dart';

import 'memory_cloud_folder.dart';
import 'shared_store_harness.dart';

const _all = {...SyncArea.values};
const _kitchen = {SyncArea.kitchen};

/// A phone with its way to the folder that all share.
final class _Device {
  _Device(this.phone, Map<String, Uint8List> files)
    : folder = MemoryCloudFolder(files) {
    restart();
  }

  final SharedPhone phone;
  final MemoryCloudFolder folder;
  final steps = <CloudProgress>[];
  late CloudSync sync;

  /// The app ended and was started again.
  void restart() =>
      sync = CloudSync(phone.store, folder, onProgress: steps.add);

  Future<CloudResult> run([Set<SyncArea> areas = _all, String? password]) =>
      sync.run(areas, password: password);

  Future<Set<String?>> names() async {
    final view = await phone.view();
    return {
      for (final id in view.inUse(SyncKind.recipe))
        view.content(SyncKind.recipe, id)!['name'] as String?,
    };
  }

  Iterable<String> get own =>
      folder.files.keys.where((it) => CloudName.of(it)!.device == phone.id);
}

CloudFile _read(Map<String, Uint8List> files, String name) =>
    CloudFile.read(CloudName.of(name)!, files[name]!);

/// Its list shows what there was the first time.
final class _LateFolder extends MemoryCloudFolder {
  _LateFolder(super.files);

  bool isLate = true;
  List<CloudEntry>? _first;

  @override
  Future<List<CloudEntry>> list() async {
    final now = await super.list();
    return isLate ? _first ??= now : now;
  }
}

void main() {
  late Map<String, Uint8List> files;
  late _Device a, b;

  setUp(() async {
    files = {};
    a = _Device(await SharedPhone.open(), files);
    b = _Device(await SharedPhone.open(), files);
  });

  Future<void> isGood(
    Future<CloudResult> result, {
    Iterable<CloudNoteKind> notes = const [],
  }) async {
    final it = await result;
    expect(it.outcome, CloudOutcome.done, reason: '$it');
    expect(it.notes.map((it) => it.kind).toSet(), notes.toSet());
  }

  Future<String> onion(_Device it, String name) =>
      it.phone.recipe(name, [part('basic', 'X000000')]);

  test('an area that is switched off goes also if the list does not show its '
      'file, or still shows it', () async {
    await onion(a, 'Chili');
    await a.run();
    a.folder.shows = (names) => names.where((it) => !it.contains('body'));
    await isGood(a.run({SyncArea.kitchen, SyncArea.days}));
    expect(a.own.map((it) => CloudName.of(it)!.area), ['kitchen', 'days']);
    // All of it, by a list that shows nothing.
    a.folder.shows = (_) => const [];
    await isGood(a.run({}));
    expect(files, isEmpty);

    // One that could not be deleted is not forgotten, whatever the list says.
    a.folder.shows = null;
    await a.run();
    a.folder
      ..shows = ((_) => const [])
      ..keepsAll = true;
    a.restart();
    for (var i = 0; i < 2; i++) {
      final result = await a.run({});
      expect(result.notes, {
        for (final it in SyncArea.values)
          (kind: CloudNoteKind.notRemoved, area: it, device: null),
      });
    }
    a.folder.keepsAll = false;
    a.restart();
    await isGood(a.run({}));
    expect(files, isEmpty);

    // A list that still shows what was deleted.
    a.folder.shows = null;
    await a.run();
    final slow = _LateFolder(files);
    final sync = CloudSync(a.phone.store, slow);
    final result = await sync.run(_kitchen);
    expect(
      {for (final it in result.notes) (it.kind, it.area)},
      {
        (CloudNoteKind.notRemoved, SyncArea.days),
        (CloudNoteKind.notRemoved, SyncArea.body),
      },
    );
    slow.isLate = false;
    await isGood(sync.run(_kitchen));
    slow.done.clear();
    await isGood(sync.run(_kitchen));
    expect(slow.done, ['list']);
  });

  test(
    'a made-up file under the name of this phone, with the last number there '
    'is',
    () async {
      await onion(a, 'Chili');
      await a.run(_all, 'secret');
      await b.run(_all, 'secret');
      final junk = CloudName('kitchen', a.phone.id, CloudName.mostNumber);
      for (final password in ['secret', 'secret']) {
        files['$junk'] = Uint8List(1);
        await onion(a, 'New ${files.length}');
        await isGood(a.run(_all, password));
        expect(files, isNot(contains('$junk')));
        await isGood(b.run(_all, 'secret'));
        expect(await b.names(), await a.names());
      }
      expect(a.own.map((it) => CloudName.of(it)!.number < 20), [
        true,
        true,
        true,
      ]);
      // A phone that has lost what it knew still goes on behind its real files.
      final last = a.own.map((it) => CloudName.of(it)!.number).reduce(max);
      await a.phone.store.writeSetting(SettingKey.cloud, 'lost');
      files['$junk'] = Uint8List(1);
      files['${CloudName('days', a.phone.id, last + 5)}'] = Uint8List(1);
      a.restart();
      await onion(a, 'After');
      await isGood(a.run(_all, 'secret'));
      expect(a.own.map((it) => CloudName.of(it)!.number > last), [
        true,
        true,
        true,
      ]);
      expect(a.own, hasLength(3));
      expect(a.own.every((it) => files[it]!.length > 100), isTrue);
      await isGood(b.run(_all, 'secret'));
      expect(await b.names(), contains('After'));
    },
  );

  test('a download that was cut off once', () async {
    await onion(a, 'Chili');
    await a.run(_kitchen);
    var cuts = 1;
    b.folder.arrives = (_, bytes) =>
        cuts-- > 0 ? bytes.sublist(0, bytes.length ~/ 2) : bytes;
    final result = await b.run(_kitchen);
    expect(result.notes.single.kind, CloudNoteKind.damaged);
    expect(await b.names(), isEmpty);
    await isGood(b.run(_kitchen));
    expect(await b.names(), {'Chili'});
  });

  test('what the folder says is wrong is the outcome', () async {
    await onion(a, 'Chili');
    await a.run();
    await onion(a, 'Soup');
    for (final (problem, outcome) in [
      (CloudFolderProblem.signInRefused, CloudOutcome.signInRefused),
      (CloudFolderProblem.unreachable, CloudOutcome.unreachable),
      (CloudFolderProblem.full, CloudOutcome.full),
    ]) {
      a.folder
        ..reset()
        ..problem = problem
        ..failAt = 0;
      expect((await a.run()).outcome, outcome);
    }
    // Nothing but a delete, which the cloud refuses.
    a.folder
      ..reset()
      ..problem = CloudFolderProblem.signInRefused
      ..keepsAll = true;
    expect((await a.run({})).outcome, CloudOutcome.signInRefused);
    a.folder
      ..keepsAll = false
      ..room = 500;
    // The recipes don't fit any more, all else does.
    await onion(a, 'Bread');
    await a.phone.targets.set(null, from: '2027-03-01');
    final result = await a.run();
    expect(result.outcome, CloudOutcome.full);
    expect(result.notes, {
      (kind: CloudNoteKind.notWritten, area: SyncArea.kitchen, device: null),
    });
    a.folder.room = null;
    await isGood(a.run());
    await isGood(b.run());
    expect(await b.names(), {'Chili', 'Soup', 'Bread'});
  });

  test('two phones end with the same, and then nothing is written any more', () async {
    await onion(a, 'Chili');
    await onion(b, 'Soup');
    await a.phone.days.add(Eaten.number('Cake', 300), (
      day: '2027-03-01',
      time: '15:00',
    ));
    await isGood(a.run());
    final result = await b.run();
    expect((result.outcome, result.hasNews), (CloudOutcome.done, true));
    await isGood(a.run());
    await isGood(b.run());
    expect(await a.names(), {'Chili', 'Soup'});
    expect(await b.names(), {'Chili', 'Soup'});
    expect(told(await a.phone.read()), told(await b.phone.read()));
    expect(files, hasLength(6));
    for (final it in [a, b]) {
      it.folder.reset();
      final result = await it.run();
      expect(result.hasNews, isFalse);
      expect(it.folder.done, ['list']);
    }
    expect({for (final it in b.steps) it.step}, CloudStep.values.toSet());
    final states = await b.phone.store.select(
      'SELECT last_success_at, last_error FROM sync_state WHERE device_id = ?',
      [a.phone.id],
    );
    expect(states, hasLength(3));
    expect({for (final it in states) it['last_success_at']}, {b.phone.at});
  });

  test('a meal that is logged changes nothing about the recipes', () async {
    await onion(a, 'Chili');
    await a.run(_kitchen);
    final before = {...files};
    for (var i = 0; i < 5; i++) {
      await a.phone.days.add(Eaten.number('Cake', 300), (
        day: '2027-03-01',
        time: '15:0$i',
      ));
    }
    await a.run(_kitchen);
    expect(files.keys, before.keys);
    final data = await a.phone.read();
    final no = data[SyncArea.kitchen].knowledge[a.phone.id]!;
    expect(data[SyncArea.days].knowledge[a.phone.id], no + 5);
  });

  test(
    'what this phone knew of itself stays when another one replaces it',
    () async {
      // Otherwise a third phone would take the replaced version for a new one.
      final id = await onion(a, 'Chili');
      await a.run();
      await b.run();
      await b.phone.recipes.rename(id, 'Hot chili');
      await b.run();
      final no = (await a.phone.read())[SyncArea.kitchen].knowledge[a.phone.id];
      await a.run();
      final data = await a.phone.read();
      expect(data[SyncArea.kitchen].knowledge[a.phone.id], no);
      expect(
        data.thing(SyncKind.recipe, id)!.contents.keys.map((it) => it.by),
        [b.phone.id],
      );
    },
  );

  test('an area that is switched off again goes from the folder, and if that '
      'fails, later', () async {
    await onion(a, 'Chili');
    await a.run();
    await b.run();
    await a.run();
    final ofB = b.own.toSet();
    a.folder.keepsAll = true;
    final result = await a.run(_kitchen);
    expect(result.outcome, CloudOutcome.done);
    expect(result.notes, {
      for (final it in [SyncArea.days, SyncArea.body])
        (kind: CloudNoteKind.notRemoved, area: it, device: null),
    });
    a.folder.keepsAll = false;
    a.restart();
    await isGood(a.run(_kitchen));
    expect(a.own.map((it) => CloudName.of(it)!.known), [SyncArea.kitchen]);
    expect(b.own.toSet(), ofB);
    // Also without the password that the folder has now.
    await b.sync.setPassword(_all, from: null, to: 'secret');
    final needed = await a.run({});
    expect(needed.outcome, CloudOutcome.done);
    expect(a.own, isEmpty);
    expect(await a.names(), {'Chili'});
    // And on again.
    await isGood(a.run(_all, 'secret'));
    expect(a.own, hasLength(3));
  });

  group('a password', () {
    test('set later: first the locked files, then the open ones go', () async {
      await onion(a, 'Chili');
      await a.run();
      await b.run();
      await a.run();
      a.folder.reset();
      final result = await a.sync.setPassword(_all, from: null, to: 'secret');
      expect(result.hasNewPassword, isTrue);
      final done = a.folder.done.map((it) => it.split(' ').first).toList();
      expect(done.lastIndexOf('write') < done.indexOf('delete'), isTrue);
      expect(a.own, hasLength(3));
      for (final it in a.own) {
        final file = _read(files, it);
        expect(file.lock, isNotNull);
        expect(latin1.decode(files[it]!), isNot(contains('Chili')));
      }

      // The other one asks, and writes nothing until then.
      final before = {...files};
      await onion(b, 'Soup');
      for (final password in [null, 'wrong']) {
        final result = await b.run(_all, password);
        expect(
          result.outcome,
          password == null
              ? CloudOutcome.passwordNeeded
              : CloudOutcome.passwordWrong,
        );
        expect(files, before);
      }
      await isGood(b.run(_all, 'secret'));
      expect(
        [for (final it in files.keys) _read(files, it).lock],
        [for (var i = 0; i < 6; i++) isNotNull],
      );
      // One key for all: the salt is the same, and no nonce is there twice.
      final locks = [
        for (final it in files.keys) _read(files, it).lock!.toJson(),
      ];
      expect({for (final it in locks) it['salt']}, hasLength(1));
      expect({for (final it in locks) it['nonce']}, hasLength(6));
      await isGood(a.run(_all, 'secret'));
      expect(await a.names(), {'Chili', 'Soup'});
      a.restart();
      a.folder.reset();
      expect((await a.run(_all, 'wrong')).outcome, CloudOutcome.passwordWrong);
      expect((await a.run()).outcome, CloudOutcome.passwordNeeded);
      await isGood(a.run(_all, 'secret'));
      expect(a.folder.done, ['list', 'list', 'list']);
    });

    test('changed and taken away', () async {
      await onion(a, 'Chili');
      await isGood(a.run(_all, 'one'));
      await isGood(b.run(_all, 'one'));
      // Not with a wrong one.
      final wrong = await a.sync.setPassword(_all, from: 'two', to: 'three');
      expect(wrong.outcome, CloudOutcome.passwordWrong);
      expect(wrong.hasNewPassword, isFalse);
      await isGood(a.sync.setPassword(_all, from: 'one', to: 'two'));
      // That goes on beside the files of one that does not know it yet.
      await onion(a, 'Soup');
      await isGood(a.run(_all, 'two'));
      await onion(b, 'Bread');
      expect((await b.run(_all, 'one')).outcome, CloudOutcome.passwordWrong);
      await isGood(b.run(_all, 'two'));
      await isGood(a.run(_all, 'two'));
      expect(await a.names(), {'Chili', 'Soup', 'Bread'});

      await isGood(a.sync.setPassword(_all, from: 'two', to: null));
      final before = {...files};
      final open = await b.run(_all, 'two');
      // Nobody but a person can say that this is right.
      expect(open.outcome, CloudOutcome.filesAreOpen);
      expect(files, before);
      await isGood(b.run());
      await isGood(a.run());
      expect({for (final it in files.keys) _read(files, it).lock}, {null});
    });

    test('the same one set on both before they met', () async {
      await onion(a, 'Chili');
      await onion(b, 'Soup');
      await a.run(_all, 'same');
      final other = MemoryCloudFolder();
      await CloudSync(b.phone.store, other).run(_all, password: 'same');
      files.addAll(other.files);
      for (final it in [a, b, a, b]) {
        await isGood(it.run(_all, 'same'));
      }
      expect(await a.names(), {'Chili', 'Soup'});
      expect(await b.names(), {'Chili', 'Soup'});
      expect({
        for (final it in files.keys) _read(files, it).turn,
      }, hasLength(1));
    });

    test('is found in another area if the file of this one is of no use, or '
        'never came', () async {
      for (final isThere in [true, false]) {
        files.clear();
        a = _Device(await SharedPhone.open(), files);
        b = _Device(await SharedPhone.open(), files);
        await onion(a, 'Chili');
        await a.run();
        await b.run(_kitchen);
        await a.run();
        await onion(a, 'More');
        await a.sync.setPassword(_all, from: null, to: 'secret');
        final kitchen = a.own.firstWhere((it) => it.contains('kitchen'));
        if (isThere) {
          files[kitchen] = files[kitchen]!.sublist(0, 400);
        } else {
          files.remove(kitchen);
        }
        final before = {...files};
        await onion(b, 'After');
        for (var i = 0; i < 2; i++) {
          final result = await b.run(_kitchen);
          expect(result.outcome, CloudOutcome.passwordNeeded);
          expect(files, before);
        }
        // Nothing is loaded again and again once that is known.
        await b.run(_kitchen, 'secret');
        b.restart();
        b.folder.reset();
        await b.run(_kitchen, 'secret');
        expect(b.folder.done.where((it) => !it.contains('kitchen')), ['list']);
      }
    });

    test('can be set although a made-up file has the last number of a '
        'setting', () async {
      await onion(a, 'Chili');
      final c = '1' * 32;
      Future<void> forge(int no) async {
        final name = CloudName('kitchen', c, no);
        files['$name'] = await CloudFile.write(name, (
          no: no,
          by: c,
        ), utf8.encode('{"knowledge":{},"things":[]}'));
      }

      // Also for a phone that sees the folder for the first time.
      await forge(mostTurns);
      await onion(b, 'Soup');
      await b.run();
      await a.run();
      await b.run();
      expect((await a.run()).notes.map((it) => it.kind), [
        CloudNoteKind.damaged,
      ]);
      await a.sync.setPassword(_all, from: null, to: 'secret');
      await onion(a, 'New');
      await a.run(_all, 'secret');
      expect((await b.run()).outcome, CloudOutcome.passwordNeeded);
      await b.run(_all, 'secret');
      expect(await b.names(), {'Chili', 'Soup', 'New'});
    });

    test('that has no number left is not set', () async {
      await a.run();
      final state = CloudState.of(
        await a.phone.store.readSetting(SettingKey.cloud),
        device: a.phone.id,
      );
      await a.phone.store.writeSetting(
        SettingKey.cloud,
        state
            .copyWith(
              known: (
                (turn: (no: mostTurns, by: 'f' * 32), lock: null, check: null),
              ),
            )
            .text,
      );
      final before = {...files};
      final result = await a.sync.setPassword(_all, from: null, to: 'secret');
      expect(result.outcome, CloudOutcome.passwordNotSet);
      expect(result.hasNewPassword, isFalse);
      expect(files, before);
      // In another folder it can be.
      await a.sync.forget();
      files.clear();
      await isGood(a.sync.setPassword(_all, from: null, to: 'secret'));
    });

    test(
      'set while the cloud is full: the open files that stay are reported',
      () async {
        await onion(a, 'Chili');
        await a.run();
        a.folder.room = 0;
        for (var i = 0; i < 2; i++) {
          final result = i == 0
              ? await a.sync.setPassword(_all, from: null, to: 'secret')
              : await a.run(_all, 'secret');
          expect(result.outcome, CloudOutcome.full);
          expect(result.hasNewPassword, i == 0);
          expect(result.notes, {
            for (final it in SyncArea.values) ...[
              (kind: CloudNoteKind.notWritten, area: it, device: null),
              (kind: CloudNoteKind.stillOpen, area: it, device: a.phone.id),
            ],
          });
          a.restart();
        }
        // Also if nothing answers any more.
        a.folder
          ..reset()
          ..failAt = 0;
        final result = await a.run(_all, 'secret');
        expect(result.outcome, CloudOutcome.unreachable);
        a.folder
          ..reset()
          ..room = null;
        await isGood(a.run(_all, 'secret'));
        expect(a.own, hasLength(3));
      },
    );

    test('also holds for somebody who shares other areas', () async {
      await a.run(_kitchen, 'secret');
      final before = {...files};
      final needed = await b.run({SyncArea.body});
      expect(needed.outcome, CloudOutcome.passwordNeeded);
      expect(files, before);
      await isGood(b.run({SyncArea.body}, 'secret'));
      expect(_read(files, b.own.single).lock, isNotNull);
    });

    test(
      'a folder that was forgotten and comes back is still locked',
      () async {
        await a.run(_all, 'secret');
        await a.sync.forget();
        expect((await a.run()).outcome, CloudOutcome.passwordNeeded);
        expect((await a.run(_all, 'x')).outcome, CloudOutcome.passwordWrong);
        await isGood(a.run(_all, 'secret'));
        expect(a.own, hasLength(3));
      },
    );

    for (final (from, to) in [(null, 'new'), ('old', 'new'), ('old', null)]) {
      test(
        'from $from to $to, stopped at any point: nothing is lost',
        () async {
          await onion(a, 'Chili');
          await onion(b, 'Soup');
          await a.run(_all, from);
          await b.run(_all, from);
          await a.run(_all, from);
          var stops = 0;
          for (var at = 0; at < 40; at++) {
            final before = {...files};
            await onion(a, 'New $at');
            a.restart();
            a.folder.reset();
            a.folder.stopAt = at;
            try {
              await a.sync.setPassword(_all, from: from, to: to);
              expect(stops, greaterThan(9));
              return;
            } on Stopped {
              stops++;
            }
            // Somebody else finds all of it, with one of the two.
            final names = await a.names();
            final c = _Device(await SharedPhone.open(), {...files});
            final tried = [
              for (final it in [from, to]) await c.run(_all, it),
            ].where((it) => it.outcome == CloudOutcome.done);
            expect(tried, isNotEmpty, reason: 'stopped at $at');
            expect(
              await c.names(),
              containsAll(names.difference({'New $at'})),
              reason: 'stopped at $at',
            );
            // This phone goes on.
            a.restart();
            a.folder.reset();
            var it = await a.run(_all, to);
            if (it.outcome != CloudOutcome.done) {
              expect(at, lessThan(2), reason: '$it');
              it = await a.sync.setPassword(_all, from: from, to: to);
            }
            expect(it.outcome, CloudOutcome.done);
            expect(
              {for (final it in a.own) _read(files, it).lock == null},
              {to == null},
            );
            expect(a.own, hasLength(3));
            // All over again.
            files
              ..clear()
              ..addAll(before);
            await a.sync.forget();
            a.restart();
            a.folder.reset();
            expect((await a.run(_all, from)).outcome, CloudOutcome.done);
          }
          fail('never done');
        },
      );
    }
  });

  group('files that are not as they were written', () {
    late String name;

    setUp(() async {
      await onion(a, 'Chili');
      await a.run(_kitchen);
      await b.run(_kitchen);
      await onion(a, 'Soup');
      final before = {...files};
      await a.run(_kitchen);
      name = files.keys.firstWhere((it) => !before.containsKey(it));
    });

    Future<void> isIgnored(CloudNoteKind kind, {SharedPhone? by}) async {
      for (var i = 0; i < 2; i++) {
        final result = await b.run(_kitchen);
        expect(result.outcome, CloudOutcome.done);
        expect(result.notes.map((it) => it.kind), [kind]);
        expect(result.notes.single.device, a.phone.id);
        expect(await b.names(), {'Chili'});
      }
    }

    test('half of one, and whole the next time', () async {
      final whole = files[name]!;
      for (final length in [0, 1, 40, whole.length ~/ 2, whole.length - 1]) {
        files[name] = Uint8List.sublistView(whole, 0, length);
        await isIgnored(CloudNoteKind.damaged);
      }
      files[name] = whole;
      await isGood(b.run(_kitchen));
      expect(await b.names(), {'Chili', 'Soup'});
    });

    test('one byte changed', () async {
      final whole = files[name]!;
      for (var i = 0; i < whole.length; i += 7) {
        files[name] = Uint8List.fromList(whole)..[i] ^= 1;
        b.restart();
        final result = await b.run(_kitchen);
        expect(result.notes, isNotEmpty, reason: 'byte $i');
        expect(await b.names(), {'Chili'}, reason: 'byte $i');
      }
    });

    test('a later file of no use does not hide the good one before', () async {
      final later = CloudName('kitchen', a.phone.id, 90000);
      files['$later'] = files[name]!;
      final result = await b.run(_kitchen);
      expect(result.notes.single.kind, CloudNoteKind.damaged);
      expect(await b.names(), {'Chili', 'Soup'});
    });

    test('from a newer app: not read, not touched', () async {
      final text = latin1
          .decode(files[name]!)
          .replaceFirst('"version":1', '"version":2');
      files[name] = latin1.encode(text);
      files['macromamba-plans-${a.phone.id}-7.cloud'] = Uint8List(3);
      final before = {...files};
      final result = await b.run(_kitchen);
      expect(result.notes, {
        (
          kind: CloudNoteKind.newerApp,
          area: SyncArea.kitchen,
          device: a.phone.id,
        ),
        (kind: CloudNoteKind.newerApp, area: null, device: a.phone.id),
      });
      for (final it in before.keys.where((it) => it.contains(a.phone.id))) {
        expect(files[it], before[it]);
      }
    });

    test('an older one than before is reported and changes nothing', () async {
      final older = {...files}..remove(name);
      await b.run(_kitchen);
      final no = CloudName.of(name)!.number;
      final old = CloudName('kitchen', a.phone.id, no - 1);
      files
        ..remove(name)
        ..addAll(older)
        ..['$old'] = Uint8List(10);
      final result = await b.run(_kitchen);
      expect(result.notes, {
        (kind: CloudNoteKind.older, area: SyncArea.kitchen, device: a.phone.id),
      });
      expect(await b.names(), {'Chili', 'Soup'});
    });

    test('files of others, and far too many', () async {
      files['holiday.jpg'] = Uint8List(5);
      files['macromamba-kitchen-x-1.cloud'] = Uint8List(5);
      await isGood(b.run(_kitchen));
      for (var i = 0; i < 6000; i++) {
        final id = i.toRadixString(16).padLeft(32, '0');
        files['${CloudName('kitchen', id, 1)}'] = Uint8List(5);
      }
      b.folder.reset();
      await onion(a, 'Bread');
      await a.run(_kitchen);
      final result = await b.run(_kitchen);
      expect(
        result.notes.map((it) => it.kind),
        contains(CloudNoteKind.tooMany),
      );
      expect(await b.names(), {'Chili', 'Soup', 'Bread'});
      int reads() => b.folder.done.where((it) => it.startsWith('read')).length;
      expect(reads(), lessThan(45));
      b.folder.reset();
      for (var i = 0; i < 3; i++) {
        await b.run(_kitchen);
      }
      // The new ones are not loaded again and again.
      expect(reads(), lessThan(45));
      expect(files, contains('holiday.jpg'));
    });
  });

  test('locked files that were swapped or come from somebody else', () async {
    await onion(a, 'Chili');
    await a.run(_all, 'secret');
    await b.run(_all, 'secret');
    final before = {...files};
    String of(SyncArea area) => '${CloudName(area.name, a.phone.id, 77)}';
    final days = before.keys.firstWhere(
      (it) => it.contains('days-${a.phone.id}'),
    );
    // Under the name of another area, and the same with a first line that fits.
    final swapped = latin1.decode(before[days]!);
    final no = CloudName.of(days)!.number;
    files[of(SyncArea.kitchen)] = before[days]!;
    files[of(SyncArea.body)] = latin1.encode(
      swapped
          .replaceFirst('"days"', '"body"')
          .replaceFirst('"number":$no', '"number":77'),
    );
    var result = await b.run(_all, 'secret');
    expect(result.outcome, CloudOutcome.done);
    expect(result.notes, {
      for (final it in [SyncArea.kitchen, SyncArea.body])
        (kind: CloudNoteKind.damaged, area: it, device: a.phone.id),
    });
    // An open one by somebody who does not know the password.
    files
      ..clear()
      ..addAll(before);
    final c = _Device(await SharedPhone.open(), {});
    await onion(c, 'Poison');
    await c.run();
    files.addAll(c.folder.files);
    result = await b.run(_all, 'secret');
    expect(result.outcome, CloudOutcome.done);
    expect({for (final it in result.notes) it.kind}, {CloudNoteKind.stillOpen});
    expect(await b.names(), {'Chili'});
  });

  test('a folder that stops answering, and a phone that is killed, at any '
      'point', () async {
    await onion(a, 'Chili');
    await a.run();
    await b.run();
    for (var at = 0; at < 30; at++) {
      for (final isKilled in [true, false]) {
        await onion(a, 'A$at$isKilled');
        await a.run();
        await onion(b, 'B$at$isKilled');
        b.folder.reset();
        if (isKilled) {
          b.folder.stopAt = at;
        } else {
          b.folder.failAt = at;
        }
        try {
          final result = await b.run();
          expect(
            result.outcome,
            result.notes.isNotEmpty || b.folder.done.length <= at
                ? CloudOutcome.done
                : CloudOutcome.unreachable,
          );
        } on Stopped {
          b.restart();
        }
        b.folder.reset();
        // Meanwhile somebody else can read what there is.
        await a.run();
        expect(await a.names(), contains('Chili'));
        await isGood(b.run());
        await isGood(a.run());
        expect(await a.names(), await b.names());
        expect(
          await a.names(),
          containsAll(['A$at$isKilled', 'B$at$isKilled']),
        );
        expect(files, hasLength(6));
      }
    }
  });

  test('somebody changes something while it is being joined', () async {
    await onion(a, 'Chili');
    await a.run();
    Future<void>? write;
    final sync = CloudSync(
      b.phone.store,
      b.folder,
      onProgress: (it) {
        if (it.step == CloudStep.joining) write ??= onion(b, 'Soup');
      },
    );
    await sync.run(_all);
    await write;
    expect(await b.names(), {'Chili', 'Soup'});
  });

  test('what is left in a pot is what the rules say, once the days of another '
      'phone are read', () async {
    await onion(a, 'Chili');
    await a.run();
    await b.run();
    final recipe = (await a.phone.view()).inUse(SyncKind.recipe).single;
    final pot = await a.phone.pots.cook((
      recipeId: recipe,
      name: 'Chili',
      meal: (await a.phone.recipes.read(recipe)).meal,
      division: (portions: 9, mealsPerDay: null),
      cookedOn: a.phone.now.single,
    ));
    await a.run();
    await b.run();
    // B ate two before, A counts 8 without knowing it, B's clock is behind.
    b.phone.wait(const Duration(hours: 3));
    await b.phone.pots.take(pot, PotChangeKind.eaten, Portions.whole(2));
    a.phone.wait(const Duration(hours: 1));
    await a.phone.pots.count(pot, Portions.whole(8));
    await a.run();
    await b.run();
    await a.run();
    for (final it in [a, b]) {
      final left = SharedView(await it.phone.read()).leftInPot(pot);
      expect(left.number, 6);
      expect((await it.phone.pots.read(pot)).left, left);
      expect((await it.phone.pots.readAll()).single.left, left);
    }
  });
}
