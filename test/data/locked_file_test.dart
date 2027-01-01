// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/locked_file.dart';

/// Without a password, letter for letter as the app has always written it.
const _plain =
    '{"format":"macromamba-data","version":1,"saved_on":"2026-12-27",'
    '"foods":[],"recipes":[{"id":"00112233445566778899aabbccddeeff",'
    '"name":"Bowl","portions":4.0,"ingredients":[]}]}';

final _bowl = DataFile(
  savedOn: DateTime.utc(2026, 12, 27),
  foods: const [],
  recipes: [
    FileRecipe(
      id: '00112233445566778899aabbccddeeff',
      name: 'Bowl',
      portions: 4,
      ingredients: const [],
    ),
  ],
);

const _password = 'Żółć Jürgen 🐍';

/// [_plain] with [_password], made with OpenSSL's Argon2id and ChaCha20-Poly1305
/// from the description in docs/DATA_FORMAT.md and not by this app.
const _byOthers =
    '{"format":"macromamba-data","version":6,"lock":{"key":"argon2id",'
    '"memory_kib":32768,"rounds":2,"lanes":1,'
    '"salt":"AAECAwQFBgcICQoLDA0ODw==","cipher":"xchacha20-poly1305",'
    '"nonce":"ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7"},"sealed":"'
    'Gc87ocYVHg3T/Zz2Zbnb0k+E9Z1oBWddRqeSkiB4K+agqFf7kaRw9xSWKAjLHaqBeSa2'
    'cLyBEAuPaOD54lutmjOVE+xpvyeba7bUdwqGONXpiw+BK9inIT3+REWNSj0+6ksTbQ7i'
    'DNVTI0aF/FJf+VjzM4dKDul0H4ajJOd58yrCeAPwn7SKaTlYSXDp/9e+/wpnQwny6XVR'
    '6Zs7GZ8jx+cZVV/PP0NfyDEahHkDI8vrdgRfvmMYxTBqZLzbQ+Q='
    '"}';

Uint8List _hex(String text) => Uint8List.fromList([
  for (var i = 0; i < text.length; i += 2)
    int.parse(text.substring(i, i + 2), radix: 16),
]);

Matcher _refused(FileProblem problem) => throwsA(
  isA<DataFileException>()
      .having((it) => it.problem, 'problem', problem)
      .having((it) => '$it', 'text', 'DataFileException: ${problem.name}'),
);

void main() {
  group('the package computes what is published:', () {
    test('Argon2id, RFC 9106, section 5.3', () async {
      final key =
          await const DartArgon2id(
            memory: 32,
            iterations: 3,
            parallelism: 4,
            hashLength: 32,
            maxIsolates: 0,
          ).deriveKey(
            secretKey: SecretKeyData(List.filled(32, 1)),
            nonce: List.filled(16, 2),
            optionalSecret: List.filled(8, 3),
            associatedData: List.filled(12, 4),
          );
      expect(
        await key.extractBytes(),
        _hex(
          '0d640df58d78766c08c037a34a8b53c9'
          'd01ef0452d75b65eb52520e96b01e659',
        ),
      );
    });

    test('Argon2id with one lane, as the app uses it, from the tests of its '
        'authors', () async {
      for (final (memory, tag) in [
        (
          256,
          '9dfeb910e80bad0311fee20f9c0e2b12c17987b4cac90c2ef54d5b3021c68bfe',
        ),
        (
          65536,
          '09316115d5cf24ed5a15a31a3ba326e5cf32edc24702987c02b6566f61913cf7',
        ),
      ]) {
        final key =
            await DartArgon2id(
              memory: memory,
              iterations: 2,
              parallelism: 1,
              hashLength: 32,
              maxIsolates: 0,
              blocksPerProcessingChunk: -1,
            ).deriveKey(
              secretKey: SecretKeyData(utf8.encode('password')),
              nonce: utf8.encode('somesalt'),
            );
        expect(await key.extractBytes(), _hex(tag), reason: '$memory KiB');
      }
    });

    test('XChaCha20-Poly1305, draft-irtf-cfrg-xchacha-03, A.3.1', () async {
      const cipher = DartXchacha20.poly1305Aead();
      final key = SecretKeyData([for (var i = 0; i < 32; i++) 0x80 + i]);
      final nonce = [for (var i = 0; i < 24; i++) 0x40 + i];
      final aad = _hex('50515253c0c1c2c3c4c5c6c7');
      const text =
          'Ladies and Gentlemen of the class of \'99: If I could offer you '
          'only one tip for the future, sunscreen would be it.';
      final box = await cipher.encrypt(
        utf8.encode(text),
        secretKey: key,
        nonce: nonce,
        aad: aad,
      );
      expect(
        box.cipherText,
        _hex(
          'bd6d179d3e83d43b9576579493c0e939572a1700252bfaccbed2902c21396cbb'
          '731c7f1b0b4aa6440bf3a82f4eda7e39ae64c6708c54c216cb96b72e1213b452'
          '2f8c9ba40db5d945b11b69b982c1bb9e3f3fac2bc369488f76b2383565d3fff9'
          '21f9664c97637da9768812f615c68b13b52e',
        ),
      );
      expect(box.mac.bytes, _hex('c0875924c1c7987947deafd8780acf49'));
      expect(
        await cipher.decrypt(box, secretKey: key, aad: aad),
        utf8.encode(text),
      );
    });
  });

  test('without a password the file is letter for letter as before', () {
    expect(utf8.decode(encodeDataFile(_bowl)), _plain);
  });

  test('the right password gives the same file', () async {
    final locked = await encodeLockedDataFile(_bowl, _password);
    final file = await decodeLockedDataFile(locked, _password);
    expect(utf8.decode(encodeDataFile(file)), _plain);
  });

  test('a file that others made from the description opens', () async {
    final file = await decodeLockedDataFile(ascii.encode(_byOthers), _password);
    expect(utf8.decode(encodeDataFile(file)), _plain);
  });

  test('a password for a file without one does no harm', () async {
    final file = await decodeLockedDataFile(utf8.encode(_plain), _password);
    expect(file.recipes.single.name, 'Bowl');
  });

  test('without the password it says that there is one, and a wrong one opens '
      'nothing', () async {
    final locked = await encodeLockedDataFile(_bowl, _password);
    expect(() => decodeDataFile(locked), _refused(FileProblem.locked));
    for (final wrong in ['', 'żółć jürgen 🐍', '$_password ', 'Zolc Jurgen']) {
      await expectLater(
        decodeLockedDataFile(locked, wrong),
        _refused(FileProblem.wrongPassword),
      );
    }
  });

  test('no two files have the same salt, nonce or content', () async {
    final files = [
      for (var i = 0; i < 4; i++)
        jsonDecode(ascii.decode(await encodeLockedDataFile(_bowl, _password)))
            as Map,
    ];
    for (final of in <Object? Function(Map file)>[
      (it) => (it['lock'] as Map)['salt'],
      (it) => (it['lock'] as Map)['nonce'],
      (it) => it['sealed'],
    ]) {
      expect({for (final it in files) of(it)}, hasLength(files.length));
    }
  });

  test('an older app reads nothing of it but the version, and says that it '
      'needs an update', () async {
    // What every version of decodeDataFile has done: see docs/DATA_FORMAT.md.
    final json = jsonDecode(
      utf8.decode(await encodeLockedDataFile(_bowl, _password)),
    ) as Map<String, Object?>;
    expect(json.keys, ['format', 'version', 'lock', 'sealed']);
    expect(json['format'], 'macromamba-data');
    expect(json['version'], 6);
  });

  test('nothing of the data stands in it, not even how many recipes', () async {
    const names = ['Chili con carne', 'Żurek', 'Haferbrei mit Äpfeln'];
    final file = DataFile(
      savedOn: DateTime.utc(2026, 12, 27),
      foods: [
        FileFood(id: 'a' * 32, name: 'Beef from the farm', nutrients: '{}'),
      ],
      folders: [FileFolder(id: 'b' * 32, name: 'For guests')],
      recipes: [
        for (final (i, name) in names.indexed)
          FileRecipe(
            id: '$i' * 32,
            name: name,
            portions: 4,
            note: 'Stir well',
            folderId: 'b' * 32,
            ingredients: const [],
          ),
      ],
      eaten: [
        FileEntry(
          id: 'c' * 32,
          day: '2026-12-24',
          time: '18:30',
          kind: DayEntryKind.number,
          name: 'Party food',
          amount: 700,
          unit: 'kcal',
          nutrients: '{"ENERCC":700.0}',
        ),
      ],
    );
    final locked = ascii.decode(await encodeLockedDataFile(file, _password));
    final json = jsonDecode(locked) as Map<String, Object?>;
    // All that stands open: nothing but how it is locked.
    expect(
      {
        ...json,
        'sealed': null,
        'lock': {...json['lock']! as Map}
          ..remove('salt')
          ..remove('nonce'),
      },
      {
        'format': 'macromamba-data',
        'version': 6,
        'lock': {
          'key': 'argon2id',
          'memory_kib': 32768,
          'rounds': 2,
          'lanes': 1,
          'cipher': 'xchacha20-poly1305',
        },
        'sealed': null,
      },
    );
    final bytes = latin1.decode(base64.decode(json['sealed']! as String));
    final open = latin1.decode(encodeDataFile(file));
    for (final text in [
      ...names.map((it) => latin1.decode(utf8.encode(it))),
      'Beef', 'For guests', 'Stir well', 'Party food', '2026-12', 'recipes', //
      'ENERCC', 'ingredients', 'a' * 32, 'b' * 32,
    ]) {
      expect(open, contains(text), reason: 'the test looks for what is there');
      expect(bytes, isNot(contains(text)));
      expect(locked, isNot(contains(text)));
      expect(locked, isNot(contains(base64.encode(latin1.encode(text)))));
    }
    expect(locked, isNot(contains(_password)));
  });

  test('every changed byte is noticed', () async {
    final good = ascii.encode(_byOthers);
    final body = _byOthers.indexOf('"sealed":"') + 10;
    var opened = 0;
    for (var i = 0; i < good.length; i++) {
      final bytes = Uint8List.fromList(good)..[i] ^= 1;
      try {
        decodeDataFile(bytes);
        fail('byte $i');
      } on DataFileException catch (error) {
        if (error.problem != FileProblem.locked) continue;
      }
      // Only the key can tell. That takes its time, so of the long middle part
      // it is every eleventh letter, and all of the seal.
      if (i >= body && i < good.length - 26 && i % 11 != 0) continue;
      opened++;
      await expectLater(
        decodeLockedDataFile(bytes, _password),
        _refused(FileProblem.wrongPassword),
        reason: 'byte $i',
      );
    }
    expect(opened, greaterThan(80));
  }, timeout: const Timeout(Duration(minutes: 3)));

  test('a file that was cut off is refused wherever it ends', () async {
    final good = ascii.encode(_byOthers);
    for (var end = 0; end < good.length; end++) {
      final cut = Uint8List.sublistView(good, 0, end);
      expect(() => decodeDataFile(cut), _refused(FileProblem.damaged));
      await expectLater(
        decodeLockedDataFile(cut, _password),
        _refused(FileProblem.damaged),
      );
    }
    // Cut off and closed again, so that it is whole as a text.
    await expectLater(
      decodeLockedDataFile(
        ascii.encode('${_byOthers.substring(0, _byOthers.length - 42)}"}'),
        _password,
      ),
      _refused(FileProblem.wrongPassword),
    );
  });

  test('a lock that would freeze the phone, or is none, is refused before '
      'anything is computed', () async {
    String sealed(int length) => base64.encode(Uint8List(length));
    final watch = Stopwatch()..start();
    for (final (from, to) in [
      ('32768', '4000000000'),
      ('32768', '65537'),
      ('32768', '19455'),
      ('32768', '0'),
      ('32768', '-1'),
      ('32768', '32768.0'),
      ('32768', '"32768"'),
      ('32768', 'null'),
      ('"rounds":2', '"rounds":1'),
      ('"rounds":2', '"rounds":4'),
      ('"rounds":2', '"rounds":1000000000'),
      ('"lanes":1', '"lanes":0'),
      ('"lanes":1', '"lanes":16'),
      ('argon2id', 'argon2i'),
      ('xchacha20-poly1305', 'none'),
      ('AAECAwQFBgcICQoLDA0ODw==', ''),
      ('AAECAwQFBgcICQoLDA0ODw==', 'AAECAwQFBgc='),
      ('AAECAwQFBgcICQoLDA0ODw==', sealed(1000000)),
      ('ZGVmZ2hpamtsbW5vcHFyc3R1dnd4eXp7', 'ZGVmZ2hpamtsbW5v'),
      // Another spelling of the same salt.
      ('AAECAwQFBgcICQoLDA0ODw==', 'AAECAwQFBgcICQoLDA0ODx=='),
      ('"lanes":1,', '"lanes":1, '),
      ('"lanes":1,', '"lanes":1,"lanes":1,'),
      ('"lanes":1,', '"lanes":1,"hint":"my dog",'),
      ('"version":6,', '"version":6,"saved_on":"2026-12-27",'),
      (RegExp(r'"lock":\{.*\},'), ''),
      (RegExp(r'"lock":\{.*\},'), '"lock":[],'),
      (RegExp(r'"sealed":".*"'), '"sealed":""'),
      (RegExp(r'"sealed":".*"'), '"sealed":"${sealed(15)}"'),
      (RegExp(r'"sealed":".*"'), '"sealed":"%"'),
      (RegExp(r'"sealed":".*"'), '"sealed":7'),
    ]) {
      final text = _byOthers.replaceFirst(from, to);
      expect(text, isNot(_byOthers));
      final bytes = ascii.encode(text);
      expect(
        () => decodeDataFile(bytes),
        _refused(FileProblem.damaged),
        reason: to.substring(0, to.length.clamp(0, 40)),
      );
      await expectLater(
        decodeLockedDataFile(bytes, _password),
        _refused(FileProblem.damaged),
      );
    }
    expect(watch.elapsed, lessThan(const Duration(seconds: 5)));
  });

  test('whoever knows the password can still send nothing that the app would '
      'not take open', () async {
    for (final (name, plain, problem) in [
      ('no file', 'hello', FileProblem.damaged),
      (
        'a wrong field',
        _plain.replaceFirst('"Bowl"', '7'),
        FileProblem.damaged,
      ),
      ('a lock in a lock', _byOthers, FileProblem.damaged),
      (
        'a later version',
        _plain.replaceFirst('"version":1', '"version":7'),
        FileProblem.newerApp,
      ),
    ]) {
      final locked = await LockedFile.lock(utf8.encode(plain), _password);
      await expectLater(
        decodeLockedDataFile(locked, _password),
        _refused(problem),
        reason: name,
      );
    }
  });
}
