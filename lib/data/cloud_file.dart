// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';

import '../domain/sync/content.dart';
import 'device_id.dart';
import 'locked_file.dart';

/// So many bytes can one file in the cloud have, and so many what is in it once
/// it is unpacked. Ten years with eight entries a day fit.
const mostCloudBytes = 16 * 1024 * 1024;
const mostCloudContent = 64 * 1024 * 1024;

/// What a file in the cloud is called. The [number] goes up with every file that
/// the [device] writes.
final class CloudName {
  const CloudName(this.area, this.device, this.number);

  /// Null if it is none of our files.
  static CloudName? of(String name) {
    final match = _form.firstMatch(name);
    return match == null
        ? null
        : CloudName(match[1]!, match[2]!, int.parse(match[3]!));
  }

  /// The highest number that a name can have.
  static const mostNumber = 999999999999;

  static final _form = RegExp(
    r'^macromamba-([a-z]{1,20})-([0-9a-f]{32})-([1-9][0-9]{0,11})\.cloud$',
  );

  /// The name of a [SyncArea], or one that only a later version knows.
  final String area;
  final String device;
  final int number;

  SyncArea? get known => SyncArea.values.asNameMap()[area];

  @override
  String toString() => 'macromamba-$area-$device-$number.cloud';
}

/// Which setting of the password counts: each new password, and each time it is
/// taken away, has a higher number than all that the device [by] knew of. If two
/// devices did that at once, the order of their ids decides.
typedef LockTurn = ({int no, String by});

/// No password, and never one.
const LockTurn neverLocked = (
  no: 0,
  by: '00000000000000000000000000000000', //
);

/// No setting has a higher number. It goes up by one each time.
const mostTurns = 1000000;

bool isLaterTurn(LockTurn one, LockTurn other) =>
    one.no != other.no ? one.no > other.no : one.by.compareTo(other.by) > 0;

/// What is wrong with a file.
enum CloudFault { damaged, newerApp }

final class CloudFaultException implements Exception {
  const CloudFaultException(this.fault);

  final CloudFault fault;

  @override
  String toString() => 'CloudFaultException: ${fault.name}';
}

/// A file in the user's cloud (docs/DATA_FORMAT.md, "Files in the user's cloud"):
/// one line that says what it is, and behind it the packed content, locked or
/// with a checksum. Both cover the line too, so a file counts only as what it
/// was written as: for this area, by this device, with this number.
final class CloudFile {
  const CloudFile._(this.turn, this.lock, this._head, this._body);

  static const _format = 'macromamba-cloud';
  static const version = 1;

  final LockTurn turn;

  /// Null if it has no password.
  final FileLock? lock;

  /// The first line with its end.
  final Uint8List _head;
  final Uint8List _body;

  static const _mostHead = 2048;
  static const _checkLength = 32;

  /// Looks at the first line and the length, and computes nothing. Throws a
  /// [CloudFaultException].
  static CloudFile read(CloudName name, Uint8List bytes) {
    try {
      final end = bytes.take(_mostHead).toList().indexOf(0x0a) + 1;
      if (end == 0) _refuse();
      final json = jsonDecode(ascii.decode(bytes.sublist(0, end)));
      if (json is! Map<String, Object?> || json['format'] != _format) {
        _refuse();
      }
      final itsVersion = json['version'];
      if (itsVersion is! int || itsVersion < 1) _refuse();
      if (itsVersion > version) {
        throw const CloudFaultException(CloudFault.newerApp);
      }
      if (json
          case {
            'area': final String area,
            'device': final String device,
            'number': final int number,
            'password_no': final int no && >= 0 && <= mostTurns,
            'password_by': final String by,
            'length': final int length,
          }
          when json.length == (json.containsKey('lock') ? 9 : 8)) {
        final lock = json.containsKey('lock')
            ? FileLock.read(json['lock'])
            : null;
        if (area == name.area &&
            device == name.device &&
            number == name.number &&
            isId(by) &&
            (lock == null || no > 0) &&
            length == bytes.length - end) {
          return CloudFile._(
            (no: no, by: by),
            lock,
            Uint8List.sublistView(bytes, 0, end),
            Uint8List.sublistView(bytes, end),
          );
        }
      }
      _refuse();
    } on FormatException {
      throw const CloudFaultException(CloudFault.damaged);
    }
  }

  /// What was written. Null if it is locked and the [key] does not open it, or
  /// something was changed: nobody can tell the two apart. Throws a
  /// [CloudFaultException].
  Future<Uint8List?> open(Uint8List? key) async {
    final Uint8List packed;
    if (lock case final lock?) {
      final it = await lock.open(_body, key!, head: _head);
      if (it == null) return null;
      packed = it;
    } else {
      final end = _body.length - _checkLength;
      if (end < 0) throw const CloudFaultException(CloudFault.damaged);
      packed = Uint8List.sublistView(_body, 0, end);
      final check = checksumOf([_head, packed]);
      for (var i = 0; i < _checkLength; i++) {
        if (check[i] != _body[end + i]) {
          throw const CloudFaultException(CloudFault.damaged);
        }
      }
    }
    return _unpacked(packed);
  }

  /// A whole file with [content] in it. With a [lock] that no other file has, and
  /// its [key], it is locked.
  static Future<Uint8List> write(
    CloudName name,
    LockTurn turn,
    Uint8List content, {
    FileLock? lock,
    Uint8List? key,
  }) async {
    final packed = gzip.encode(content);
    final plain = packed is Uint8List ? packed : Uint8List.fromList(packed);
    final extra = lock == null ? _checkLength : FileLock.sealLength;
    final head = ascii.encode(
      '${jsonEncode({'format': _format, 'version': version, 'area': name.area, 'device': name.device, 'number': name.number, 'password_no': turn.no, 'password_by': turn.by, if (lock != null) 'lock': lock.toJson(), 'length': plain.length + extra})}\n',
    );
    return (BytesBuilder(copy: false)
          ..add(head)
          ..add(
            lock != null
                ? await lock.seal(plain, key!, head: head)
                : (BytesBuilder(copy: false)
                        ..add(plain)
                        ..add(checksumOf([head, plain])))
                      .takeBytes(),
          ))
        .takeBytes();
  }

  /// A small file can say that it is a large one a thousand times over, so it is
  /// unpacked piece by piece.
  static Uint8List _unpacked(Uint8List packed) {
    final all = _Capped();
    final into = gzip.decoder.startChunkedConversion(all);
    try {
      const atOnce = 16 * 1024;
      for (var i = 0; i < packed.length; i += atOnce) {
        final end = i + atOnce < packed.length ? i + atOnce : packed.length;
        into.add(Uint8List.sublistView(packed, i, end));
      }
      into.close();
    } on FormatException {
      throw const CloudFaultException(CloudFault.damaged);
    }
    return all.bytes.takeBytes();
  }

  static Never _refuse() => throw const FormatException('not as described');
}

final class _Capped implements Sink<List<int>> {
  final bytes = BytesBuilder(copy: false);

  @override
  void add(List<int> data) {
    bytes.add(data);
    if (bytes.length > mostCloudContent) CloudFile._refuse();
  }

  @override
  void close() {}
}

/// SHA-256 of all [parts] one behind the other.
List<int> checksumOf(List<List<int>> parts) {
  final sink = const DartSha256().newHashSink();
  parts.forEach(sink.add);
  sink.close();
  return sink.hashSync().bytes;
}
