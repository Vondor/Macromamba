// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/cloud_content.dart';
import 'package:macromamba/data/cloud_file.dart';
import 'package:macromamba/data/cloud_sync.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/locked_file.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/kitchen_unit.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

import 'memory_cloud_folder.dart';
import 'shared_store_harness.dart';

const _device = '00112233445566778899aabbccddeeff';
const _recipe = 'ffeeddccbbaa99887766554433221100';
const _name = CloudName('kitchen', _device, 7);

/// Written by hand from docs/DATA_FORMAT.md, "Files in the user's cloud".
const _content =
    '{"knowledge":{"$_device":3},"things":['
    '{"table":"folder","id":"$_recipe","content":['
    '{"written_by":"$_device","written_no":3,"written_at":1800000000000,'
    '"content":{"values":{"name":"Dinner"}}}]}]}';

Uint8List _head(Map<String, Object?> more, int length) => ascii.encode(
  '{"format":"macromamba-cloud","version":1,"area":"kitchen",'
  '"device":"$_device","number":7,"password_no":${more.isEmpty ? 0 : 1},'
  '"password_by":"${more.isEmpty ? '0' * 32 : _device}",'
  '${more.isEmpty ? '' : '"lock":${jsonEncode(more)},'}'
  '"length":$length}\n',
);

Uint8List _open(List<int> packed) {
  final head = _head(const {}, packed.length + 32);
  return Uint8List.fromList([
    ...head,
    ...packed,
    ...const DartSha256().hashSync([...head, ...packed]).bytes,
  ]);
}

Matcher _is(CloudFault fault) =>
    throwsA(isA<CloudFaultException>().having((it) => it.fault, '', fault));

void main() {
  test('an open file as it is described, both ways', () async {
    final bytes = _open(gzip.encode(utf8.encode(_content)));
    final file = CloudFile.read(_name, bytes);
    final content = (await file.open(null))!;
    expect(utf8.decode(content), _content);
    final area = decodeArea(SyncArea.kitchen, content);
    expect(area.knowledge, {_device: 3});
    expect(area.things.keys, [(SyncKind.folder, _recipe)]);
    expect(utf8.decode(encodeArea(SyncArea.kitchen, area)), _content);
    final ours = await CloudFile.write(_name, neverLocked, content);
    final end = ours.indexOf(0x0a) + 1;
    expect(ours, _open(ours.sublist(end, ours.length - 32)));
    expect(gzip.decode(ours.sublist(end, ours.length - 32)), content);
  });

  test('a locked one as it is described, both ways', () async {
    const password = 'Grün 7';
    final packed = gzip.encode(utf8.encode(_content));
    final salt = [for (var i = 0; i < 16; i++) i];
    final nonce = [for (var i = 0; i < 24; i++) 100 + i];
    Future<SecretKey> keyOf(List<int> salt) => const DartArgon2id(
      memory: 32768,
      iterations: 2,
      parallelism: 1,
      hashLength: 32,
    ).deriveKey(secretKey: SecretKeyData(utf8.encode(password)), nonce: salt);
    const cipher = DartXchacha20.poly1305Aead();
    final head = _head({
      'key': 'argon2id',
      'memory_kib': 32768,
      'rounds': 2,
      'lanes': 1,
      'salt': base64.encode(salt),
      'cipher': 'xchacha20-poly1305',
      'nonce': base64.encode(nonce),
    }, packed.length + 16);
    final box = await cipher.encrypt(
      packed,
      secretKey: await keyOf(salt),
      nonce: nonce,
      aad: head,
    );
    final bytes = Uint8List.fromList([
      ...head,
      ...box.cipherText,
      ...box.mac.bytes,
    ]);
    final file = CloudFile.read(_name, bytes);
    final key = await file.lock!.keyOf(password);
    expect(utf8.decode((await file.open(key))!), _content);
    expect(await file.open(Uint8List(32)), isNull);
    // Nothing of the first line can be changed, in any spelling.
    for (final (from, to) in [
      ('"number":7', '"number":8'),
      ('"kitchen"', '"days"'),
      ('"password_no":1', '"password_no":2'),
      ('"version":1', '"version" :1'),
      (_device, _recipe),
    ]) {
      final end = bytes.indexOf(0x0a) + 1;
      final other = Uint8List.fromList([
        ...ascii.encode(
          ascii.decode(bytes.sublist(0, end)).replaceAll(from, to),
        ),
        ...bytes.sublist(end),
      ]);
      final name = CloudName(
        from == '"kitchen"' ? 'days' : 'kitchen',
        from == _device ? _recipe : _device,
        from == '"number":7' ? 8 : 7,
      );
      expect(await CloudFile.read(name, other).open(key), isNull, reason: to);
    }

    final ours = await CloudFile.write(
      _name,
      (no: 1, by: _device),
      utf8.encode(_content),
      lock: file.lock!.forNextFile(),
      key: key,
    );
    final end = ours.indexOf(0x0a) + 1;
    final json = jsonDecode(ascii.decode(ours.sublist(0, end))) as Map;
    expect(json['length'], ours.length - end);
    final lock = json['lock'] as Map;
    expect(base64.decode('${lock['nonce']}'), isNot(nonce));
    final plain = await cipher.decrypt(
      SecretBox(
        ours.sublist(end, ours.length - 16),
        nonce: base64.decode('${lock['nonce']}'),
        mac: Mac(ours.sublist(ours.length - 16)),
      ),
      secretKey: await keyOf(base64.decode('${lock['salt']}')),
      aad: ours.sublist(0, end),
    );
    expect(utf8.decode(gzip.decode(plain)), _content);
  });

  test('no file is taken for one of the other kind, also under the same '
      'password', () async {
    final saved = encodeDataFile(
      DataFile(
        savedOn: DateTime.utc(2026, 12, 27),
        foods: const [],
        recipes: const [],
      ),
    );
    final locked = await LockedFile.lock(saved, 'secret');
    for (final bytes in [saved, locked]) {
      expect(
        () => CloudFile.read(_name, Uint8List.fromList([...bytes, 0x0a])),
        _is(CloudFault.damaged),
      );
    }
    final lock = FileLock.fresh();
    final key = await lock.keyOf('secret');
    final content = utf8.encode(_content);
    final open = await CloudFile.write(_name, neverLocked, content);
    final cloud = await CloudFile.write(
      _name,
      (no: 1, by: _device),
      content,
      lock: lock,
      key: key,
    );
    for (final bytes in [open, cloud, content]) {
      expect(() => decodeDataFile(bytes), throwsA(isA<DataFileException>()));
    }
    // Nor is what somebody makes of one: the locked bytes in the other frame.
    final end = cloud.indexOf(0x0a) + 1;
    final forged = ascii.encode(
      '{"format":"macromamba-data","version":6,'
      '"lock":${jsonEncode(lock.toJson())},'
      '"sealed":"${base64.encode(cloud.sublist(end))}"}',
    );
    final file = LockedFile.read(
      jsonDecode(ascii.decode(forged)) as Map<String, Object?>,
      forged,
    );
    expect(await file.open('secret'), isNull);
  });

  test(
    'a small file that says it is a large one, and wrong first lines',
    () async {
      // 70 MB in 70 KB.
      final bomb = _open(gzip.encode(Uint8List(70 * 1024 * 1024)));
      expect(bomb.length, lessThan(100000));
      final file = CloudFile.read(_name, bomb);
      await expectLater(file.open(null), _is(CloudFault.damaged));
      await expectLater(
        CloudFile.read(_name, _open([1, 2, 3])).open(null),
        _is(CloudFault.damaged),
      );

      final good = latin1.decode(_open(gzip.encode(utf8.encode(_content))));
      for (final (from, to, fault) in [
        ('"version":1', '"version":2', CloudFault.newerApp),
        ('"version":1', '"version":0', CloudFault.damaged),
        ('"version":1', '"version":"1"', CloudFault.damaged),
        ('"number":7', '"number":8', CloudFault.damaged),
        ('"number":7', '"number":7.0', CloudFault.damaged),
        ('"kitchen"', '"days"', CloudFault.damaged),
        ('"$_device"', '"$_recipe"', CloudFault.damaged),
        ('"password_no":0', '"password_no":-1', CloudFault.damaged),
        ('"password_no":0', '"password_no":9999999999', CloudFault.damaged),
        ('"password_no":0', '"password_no":1,"lock":{}', CloudFault.damaged),
        ('"password_no":0', '"password_no":0,"more":1', CloudFault.damaged),
        ('"length":', '"length":1', CloudFault.damaged),
        ('macromamba-cloud', 'macromamba-data', CloudFault.damaged),
        ('{"format"', '${' ' * 3000}{"format"', CloudFault.damaged),
        ('{"format"', '${'[' * 1900}{"format"', CloudFault.damaged),
        ('\n', ' ', CloudFault.damaged),
      ]) {
        expect(
          () =>
              CloudFile.read(_name, latin1.encode(good.replaceFirst(from, to))),
          _is(fault),
          reason: to,
        );
      }
    },
  );

  /// A phone that has one of everything, in use, in the bin and erased, and has
  /// met another one.
  Future<(SharedPhone, SharedData)> full() async {
    final a = await SharedPhone.open(), b = await SharedPhone.open();
    final food = await a.foods.add('Quark', kcal(70), barcode: '2900000000018');
    await a.weights.set(food, {KitchenUnit.tablespoon: 20});
    await a.products.keep('2900000000025', 'Bar', kcal(300));
    final chili = await a.recipe('Chili', [
      part('own', food.id),
      part('basic', 'X000000'),
    ]);
    await a.folders.make('Dinner', recipes: [chili]);
    await a.recipes.delete(await a.recipe('Soup', [part('basic', 'X000000')]));
    final pot = await a.pots.cook((
      recipeId: chili,
      name: 'Pot',
      meal: (await a.recipes.read(chili)).meal,
      division: (portions: 9, mealsPerDay: 2),
      cookedOn: a.now.single,
    ));
    await a.pots.take(pot, PotChangeKind.eaten, Portions.whole(2));
    await a.pots.count(pot, Portions.whole(4));
    await a.days.add(Eaten.number('Cake', 300), (
      day: '2027-03-01',
      time: '15:00',
    ));
    await a.targets.set(
      const DailyTarget(
        goal: TargetGoal.weight,
        calories: (from: 1800, to: 2000),
        mealCalories: 600,
      ),
      from: '2027-03-01',
      body: const BodyData(age: 40, weightKg: 77, heightCm: 180),
    );
    await b.get([await a.read()]);
    await a.recipes.rename(chili, 'Hot chili');
    b.wait(const Duration(minutes: 1));
    await b.recipes.rename(chili, 'Mild chili');
    await b.recipes.delete(chili);
    await b.pots.take(pot, PotChangeKind.thrown, Portions.whole(1));
    await a.get([await b.read()]);
    return (a, await a.read());
  }

  test('every kind is written as it was, and every column has a check', () async {
    final (phone, data) = await full();
    for (final area in SyncArea.values) {
      final bytes = encodeArea(area, data[area]);
      final read = decodeArea(area, bytes);
      expect(SharedData({area: read}), data.only({area}));
      expect(encodeArea(area, read), bytes);
      for (final other in SyncArea.values) {
        if (other == area) continue;
        expect(() => decodeArea(other, bytes), throwsFormatException);
        expect(() => encodeArea(other, data[area]), throwsStateError);
      }
    }
    expect({
      for (final area in data.areas.values)
        for (final (kind, _) in area.things.keys) kind,
    }, SyncKind.values.toSet());
    // A new column in a table has to be in the files of the cloud too. What is
    // missing here is said by the version itself or only of use on one phone.
    for (final kind in SyncKind.values) {
      final table = SyncedTable.of(kind).sqlName;
      final columns = {
        for (final row in await phone.store.select(
          'SELECT name FROM pragma_table_info(?)',
          [table],
        ))
          '${row['name']}',
      };
      final ours = {
        for (final (_, it) in data.all(kind)) ...?it.content?.values.keys,
      };
      expect(columns.containsAll(ours), isTrue, reason: table);
      expect(columns.difference(ours), {
        'id', 'changed_by', 'change_no', 'changed_at', 'deleted_at', //
        if (kind == SyncKind.recipe) ...{
          'kind',
          'folder_id',
          'folder_set_at',
          'edited_by',
          'edited_no',
          'edited_at',
          'begun_by',
          'begun_no', //
        },
      }, reason: table);
    }
  });

  test(
    'whatever is in a field, it is refused or the app can live with it',
    () async {
      final (_, data) = await full();
      final wrong = <Object?>[
        null, true, 0, 1, -1, 1.5, 1e300, 9007199254740993, '', ' ', 'x', //
        '2027-02-30', '0000-01-01', '99:99', '-1', '{"ENERCC":1e999}',
        '{"ENERCC":-5}', '[{}]', '\u0000', '\ud800', 'x' * 300000,
        '0' * 32, <Object?>[], <String, Object?>{}, [null], {'x': 1}, //
      ];
      var (refused, taken) = (0, 0);
      for (final area in SyncArea.values) {
        final good = utf8.decode(encodeArea(area, data[area]));
        // Each place once per kind of thing.
        final places = <String, List<Object>>{};
        void look(Object? json, String as, List<Object> path) {
          places.putIfAbsent(as, () => path);
          switch (json) {
            case final Map<String, Object?> map:
              final table = map['table'] ?? '';
              for (final MapEntry(:key, :value) in map.entries) {
                look(value, '$as$table.${key.length == 32 ? 'id' : key}', [
                  ...path,
                  key,
                ]);
              }
            case final List<Object?> list:
              for (final (i, it) in list.indexed) {
                look(it, '$as[]', [...path, i]);
              }
          }
        }

        look(jsonDecode(good), '', const []);
        // Many that are taken go into one phone, as they would.
        var phone = await SharedPhone.open();
        var count = 0;
        for (final MapEntry(key: place, value: path) in places.entries) {
          for (final value in wrong) {
            final json = jsonDecode(good);
            dynamic it = json;
            for (final step in path.reversed.skip(1).toList().reversed) {
              // ignore: avoid_dynamic_calls
              it = it[step];
            }
            // ignore: avoid_dynamic_calls
            if (path.isNotEmpty) it[path.last] = value;
            final AreaData read;
            try {
              read = decodeArea(
                area,
                utf8.encode(jsonEncode(path.isEmpty ? value : json)),
              );
            } on FormatException {
              refused++;
              continue;
            }
            taken++;
            final reason = '${area.name} $place: $value';
            if (count++ % 8 == 0) phone = await SharedPhone.open();
            try {
              await phone.get([
                SharedData({area: read}),
              ]);
              await _readPages(phone);
              final all = await phone.read();
              for (final it in SyncArea.values) {
                decodeArea(it, encodeArea(it, all[it]));
              }
            } catch (error, trace) {
              fail(
                '${reason.length > 300 ? reason.substring(0, 300) : reason}: '
                '$error\n$trace',
              );
            }
          }
        }
      }
      // ignore: avoid_print
      print('$refused refused, $taken taken');
      expect(refused, greaterThan(2000));
      expect(taken, greaterThan(100));
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test('too many of anything are refused before work is done', () {
    String version(int no) =>
        '{"written_by":"$_device","written_no":$no,"written_at":1,'
        '"content":{"values":{"name":"x"}}}';
    String area(String versions, {String knowledge = '"$_device":9999'}) =>
        '{"knowledge":{$knowledge},"things":['
        '{"table":"folder","id":"$_recipe","content":[$versions]}]}';
    void isRefused(String content) => expect(
      () => decodeArea(SyncArea.kitchen, utf8.encode(content)),
      throwsFormatException,
    );
    AreaData read(String content) =>
        decodeArea(SyncArea.kitchen, utf8.encode(content));
    read(area([for (var i = 1; i <= 1000; i++) version(i)].join(',')));
    isRefused(area([for (var i = 1; i <= 1001; i++) version(i)].join(',')));
    isRefused(area('${version(1)},${version(1)}'));
    isRefused(area(''));
    isRefused(area(version(2), knowledge: '"$_device":1'));
    isRefused(
      area(
        version(1),
        knowledge: [
          '"$_device":1',
          for (var i = 0; i < 1000; i++)
            '"${i.toRadixString(16).padLeft(32, '0')}":1',
        ].join(','),
      ),
    );
    isRefused('${'[' * 100000}${']' * 100000}');
  });

  /// A file that anybody could have put there, without a password.
  Future<Uint8List> madeUp(Map<String, int> knowledge) => CloudFile.write(
    _name,
    neverLocked,
    encodeArea(
      SyncArea.kitchen,
      AreaData(knowledge: knowledge, things: const {}),
    ),
  );

  test('nobody can know of writes this phone has still to make', () async {
    final files = <String, Uint8List>{};
    final phone = await SharedPhone.open();
    await phone.recipe('Chili', [part('basic', 'X000000')]);
    files['$_name'] = await madeUp({phone.id: 1000, _device: 1});
    final sync = CloudSync(phone.store, MemoryCloudFolder(files));
    await sync.run({SyncArea.kitchen});
    final data = await phone.read();
    expect(data[SyncArea.kitchen].knowledge, {phone.id: 2, _device: 1});
    expect((await phone.recipes.readAll()).single.name, 'Chili');
  });

  test('a made-up file that claims to know what nobody has written yet costs '
      'no recipe', () async {
    final files = <String, Uint8List>{};
    final a = await SharedPhone.open(), b = await SharedPhone.open();
    final syncs = {
      for (final it in [a, b])
        it: CloudSync(it.store, MemoryCloudFolder(files)),
    };
    Future<void> run(SharedPhone it) async =>
        syncs[it]!.run({SyncArea.kitchen});
    Future<List<String>> names(SharedPhone it) async => [
      for (final it in await it.recipes.readAll()) it.name,
    ];
    final id = await b.recipe('Chili', [part('basic', 'X000000')]);
    for (final it in [b, a, b]) {
      await run(it);
    }
    files['$_name'] = await madeUp({b.id: 1 << 52, _device: 1});
    await run(a);
    files.remove('$_name');
    b.wait(const Duration(minutes: 1));
    await b.recipes.rename(id, 'Hot chili');
    await run(b);
    await run(a);
    // Its new name can count as known there, but the recipe stays.
    expect(await names(a), hasLength(1));
    await run(b);
    await run(a);
    expect(await names(a), hasLength(1));
    expect(await names(b), await names(a));
    expect(told(await a.read()), told(await b.read()));
    // What the phone that was lied to writes reaches the other one as ever.
    a.wait(const Duration(minutes: 2));
    await a.recipes.rename(id, 'Mild chili');
    for (final it in [a, b, a, b]) {
      await run(it);
    }
    expect(await names(a), ['Mild chili']);
    expect(await names(b), ['Mild chili']);
    expect(told(await a.read()), told(await b.read()));
    await expectRowsFit(a);
    await expectRowsFit(b);
  });
}

/// All that the pages read.
Future<void> _readPages(SharedPhone it) async {
  for (final recipe in await it.recipes.readAll()) {
    await it.recipes.read(recipe.id);
  }
  await it.recipes.readValues(await it.recipes.readAll());
  await it.foods.readAll();
  await it.products.readAll();
  for (final pot in await it.pots.readAll()) {
    final read = await it.pots.read(pot.id);
    expect(read.left.number.isFinite, isTrue);
    read.meal;
    read.daysLeft;
  }
  await it.days.readFirst('2027-03-01');
  await it.days.readToCome('2027-03-01');
  await it.days.readDays('2027-02-01', '2027-04-01');
  await it.days.readAgain('2027-03-01');
  for (final day in await it.days.readLogged('2020-01-01', '2040-01-01')) {
    await it.days.read(day);
  }
  await it.targets.readAll();
  await it.targets.readBody();
}
