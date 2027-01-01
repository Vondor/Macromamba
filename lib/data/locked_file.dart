// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';

/// Bytes that only a password opens (docs/DATA_FORMAT.md, "With a password").
/// The key comes from Argon2id, and XChaCha20-Poly1305 locks and seals; both are
/// the package's. What stands open in the file is sealed too.
final class LockedFile {
  const LockedFile._(this._lock, this._head, this._sealed);

  final FileLock _lock;

  /// All of the file before the locked bytes.
  final Uint8List _head;

  /// The locked bytes, and behind them the seal.
  final Uint8List _sealed;

  /// The fields that every form of our files has, then those of this one. Apps
  /// before this one look at the first two only and say that they are too old.
  static const _format = 'macromamba-data';
  static const version = 6;
  static const _tail = '"}';

  /// What [json], read from [bytes], says. Throws a [FormatException] unless the
  /// file is letter for letter as [lock] writes it. Computes nothing yet.
  static LockedFile read(Map<String, Object?> json, Uint8List bytes) {
    final sealed = json['sealed'];
    if (sealed is! String) throw const FormatException('not as described');
    final lock = FileLock.read(json['lock']);
    final file = LockedFile._(lock, _headOf(lock), base64.decode(sealed));
    // Another spelling of the same content is a change that the seal would miss.
    if (file._sealed.length < FileLock.sealLength ||
        !_areSame(file._written(), bytes)) {
      throw const FormatException('not as described');
    }
    return file;
  }

  /// A new file with [plain] in it. The same password gives another key and
  /// other bytes each time. [password] is as `composed` makes it.
  static Future<Uint8List> lock(Uint8List plain, String password) async {
    final lock = FileLock.fresh();
    final head = _headOf(lock);
    final sealed = await lock.seal(
      plain,
      await lock.keyOf(password),
      head: head,
    );
    return LockedFile._(lock, head, sealed)._written();
  }

  /// What was locked, or null if [password] does not open it. That can also be
  /// because something in the file was changed: nobody can tell the two apart.
  Future<Uint8List?> open(String password) async =>
      _lock.open(_sealed, await _lock.keyOf(password), head: _head);

  Uint8List _written() =>
      (BytesBuilder(copy: false)
            ..add(_head)
            ..add(ascii.encode(base64.encode(_sealed)))
            ..add(ascii.encode(_tail)))
          .takeBytes();

  static Uint8List _headOf(FileLock lock) {
    final json = jsonEncode({
      'format': _format,
      'version': version,
      'lock': lock.toJson(),
      'sealed': '',
    });
    return ascii.encode(json.substring(0, json.length - _tail.length));
  }
}

/// How the key is made of the password, and the two random values. Files in the
/// user's cloud have the same lock in another head (cloud_file.dart).
final class FileLock {
  const FileLock._({
    required this.memory,
    required this.rounds,
    required this.salt,
    required this.nonce,
  });

  /// So many bytes stand behind the locked ones.
  static const sealLength = 16;

  /// For a new password, or a new file to take along.
  factory FileLock.fresh() => FileLock._(
    memory: _memory,
    rounds: _rounds,
    salt: _random(_saltLength),
    nonce: _random(_nonceLength),
  );

  /// For the next file under the same password: the key stays, and the nonce is
  /// another one. With 24 random bytes no two files get the same.
  FileLock forNextFile() => FileLock._(
    memory: memory,
    rounds: rounds,
    salt: salt,
    nonce: _random(_nonceLength),
  );

  /// The file may come from anywhere, so nothing here may cost more than a slow
  /// phone has, nor be weaker than what OWASP asks for at least.
  factory FileLock.read(Object? json) {
    if (json
        case {
          'key': _key,
          'memory_kib': final int memory && >= _leastMemory && <= _mostMemory,
          'rounds': final int rounds && >= _leastRounds && <= _mostRounds,
          'lanes': 1,
          'salt': final String salt,
          'cipher': _cipherName,
          'nonce': final String nonce,
        }
        when salt.length < 100 && nonce.length < 100) {
      final lock = FileLock._(
        memory: memory,
        rounds: rounds,
        salt: base64.decode(salt),
        nonce: base64.decode(nonce),
      );
      if (lock.salt.length == _saltLength &&
          lock.nonce.length == _nonceLength) {
        return lock;
      }
    }
    throw const FormatException('not as described');
  }

  /// In KiB.
  final int memory;
  final int rounds;
  final Uint8List salt;
  final Uint8List nonce;

  Map<String, Object?> toJson() => {
    'key': _key,
    'memory_kib': memory,
    'rounds': rounds,
    'lanes': 1,
    'salt': base64.encode(salt),
    'cipher': _cipherName,
    'nonce': base64.encode(nonce),
  };

  /// Whether one password gives the same key with both.
  bool hasKeyOf(FileLock other) =>
      memory == other.memory &&
      rounds == other.rounds &&
      _areSame(salt, other.salt);

  /// [plain] locked, and behind it the seal, which covers [head] too.
  Future<Uint8List> seal(
    Uint8List plain,
    Uint8List key, {
    required Uint8List head,
  }) async {
    final box = await _cipher.encrypt(
      plain,
      secretKey: SecretKeyData(key),
      nonce: nonce,
      aad: head,
    );
    return Uint8List(plain.length + sealLength)
      ..setAll(0, box.cipherText)
      ..setAll(plain.length, box.mac.bytes);
  }

  /// What is in [sealed], or null if the [key] does not open it or something of
  /// it or of [head] was changed.
  Future<Uint8List?> open(
    Uint8List sealed,
    Uint8List key, {
    required Uint8List head,
  }) async {
    final end = sealed.length - sealLength;
    if (end < 0) return null;
    try {
      final plain = await _cipher.decrypt(
        SecretBox(
          Uint8List.sublistView(sealed, 0, end),
          nonce: nonce,
          mac: Mac(Uint8List.sublistView(sealed, end)),
        ),
        secretKey: SecretKeyData(key),
        aad: head,
      );
      return plain is Uint8List ? plain : Uint8List.fromList(plain);
    } on SecretBoxAuthenticationError {
      return null;
    }
  }

  /// Takes about a second and [memory], so not on the thread of the pages.
  Future<Uint8List> keyOf(String password) async {
    final key = await DartArgon2id(
      memory: memory,
      iterations: rounds,
      parallelism: 1,
      hashLength: 32,
      // It runs beside the pages already. The package's own way of doing that
      // gives up after 10 seconds.
      maxIsolates: 0,
      blocksPerProcessingChunk: -1,
    ).deriveKey(secretKey: SecretKeyData(utf8.encode(password)), nonce: salt);
    return Uint8List.fromList(await key.extractBytes());
  }
}

const _key = 'argon2id';
const _cipherName = 'xchacha20-poly1305';
const _cipher = DartXchacha20.poly1305Aead();

/// OWASP asks for 19 MiB and 2 rounds at least. This is 1.7 times the work.
const _memory = 32 * 1024;
const _rounds = 2;
const _leastMemory = 19 * 1024;
const _leastRounds = 2;

/// Three times the work of [_memory] and [_rounds].
const _mostMemory = 64 * 1024;
const _mostRounds = 3;

const _saltLength = 16;
const _nonceLength = 24;

/// From the system's own secure source.
Uint8List _random(int length) {
  final random = Random.secure();
  return Uint8List.fromList([
    for (var i = 0; i < length; i++) random.nextInt(256),
  ]);
}

bool _areSame(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
