// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import '../domain/sync/content.dart';
import 'cloud_file.dart';
import 'locked_file.dart';

/// The password that counts, as far as this phone knows. [check] tells whether a
/// password is the right one, without a file: a few digits of a checksum of the
/// key, never the key or the password.
typedef KnownLock = ({LockTurn turn, FileLock? lock, String? check});

/// The newest file that this phone has written for an area. [content] is a
/// checksum of what is in it.
typedef OwnFile = ({int number, int size, String content, LockTurn turn});

/// A file of this phone that it has begun to write and that may still be there.
/// [isDeleted]: the cloud said so, but no list has shown it yet.
typedef FileMark = ({bool isOpen, bool isDeleted});

/// What this phone has to remember about the files in the cloud, as the setting
/// `cloud` (docs/DATA_FORMAT.md, "Tables that stay on this phone").
final class CloudState {
  const CloudState({
    required this.device,
    this.number = 0,
    this.known,
    this.own = const {},
    this.files = const {},
    this.seen = const {},
    this.looked = const {},
  });

  /// Nothing, if [text] is null or can't be read. The files of an earlier id are
  /// those of another device: the phone it was may still be in use.
  factory CloudState.of(String? text, {required String device}) {
    try {
      final json = jsonDecode(text ?? '{}') as Map<String, Object?>;
      final isSame = json['device'] == device;
      return CloudState(
        device: device,
        number: isSame ? json['number']! as int : 0,
        known: switch (json['password']) {
          final Map<String, Object?> it => (
            turn: _turn(it),
            lock: it['lock'] == null ? null : FileLock.read(it['lock']),
            check: it['check'] as String?,
          ),
          _ => null,
        },
        own: {
          if (isSame)
            for (final MapEntry(key: area, value: it)
                in (json['own']! as Map<String, Object?>).entries)
              if (it case final Map<String, Object?> it)
                SyncArea.values.byName(area): (
                  number: it['number']! as int,
                  size: it['size']! as int,
                  content: it['content']! as String,
                  turn: _turn(it),
                ),
        },
        files: {
          if (isSame)
            for (final MapEntry(key: area, value: it)
                in (json['files'] as Map<String, Object?>? ?? const {}).entries)
              for (final MapEntry(key: number, value: marks)
                  in (it! as Map<String, Object?>).entries)
                (SyncArea.values.byName(area), int.parse(number)): (
                  isOpen: (marks! as List).contains('open'),
                  isDeleted: (marks as List).contains('deleted'),
                ),
        },
        looked: {
          for (final MapEntry(key: device, value: number)
              in (json['looked'] as Map<String, Object?>? ?? const {}).entries)
            device: number! as int,
        },
        seen: {
          for (final MapEntry(key: area, value: it)
              in (json['seen'] as Map<String, Object?>? ?? const {}).entries)
            for (final MapEntry(key: device, value: number)
                in (it! as Map<String, Object?>).entries)
              (SyncArea.values.byName(area), device): number! as int,
        },
      );
    } catch (_) {
      // Then everything is read and written again, which does no harm.
      return CloudState(device: device);
    }
  }

  static LockTurn _turn(Map<String, Object?> json) =>
      (no: json['no']! as int, by: json['by']! as String);

  final String device;

  /// The last number that this phone has given to a file, also if that file never
  /// came to be.
  final int number;

  /// Null before the first time.
  final KnownLock? known;
  final Map<SyncArea, OwnFile> own;

  /// By area and number. So files can be deleted that the cloud does not list yet.
  final Map<(SyncArea, int), FileMark> files;

  /// The number of the newest file of each other device that was read.
  final Map<(SyncArea, String), int> seen;

  /// The number of the newest file of each other device, whatever its area, whose
  /// first line this phone knows.
  final Map<String, int> looked;

  CloudState copyWith({
    int? number,
    (KnownLock?,)? known,
    Map<SyncArea, OwnFile>? own,
    Map<(SyncArea, int), FileMark>? files,
    Map<String, int>? looked,
    Map<(SyncArea, String), int>? seen,
  }) => CloudState(
    device: device,
    number: number ?? this.number,
    known: known == null ? this.known : known.$1,
    own: own ?? this.own,
    files: files ?? this.files,
    looked: looked ?? this.looked,
    seen: seen ?? this.seen,
  );

  String get text => jsonEncode({
    'device': device,
    'number': number,
    if (known case (:final turn, :final lock, :final check))
      'password': {
        'no': turn.no,
        'by': turn.by,
        'lock': ?lock?.toJson(),
        'check': ?check,
      },
    'own': {
      for (final MapEntry(key: area, value: it) in own.entries)
        area.name: {
          'number': it.number,
          'size': it.size,
          'content': it.content,
          'no': it.turn.no,
          'by': it.turn.by,
        },
    },
    'files': {
      for (final area in {for (final (area, _) in files.keys) area})
        area.name: {
          for (final MapEntry(key: (its, number), value: it) in files.entries)
            if (its == area)
              '$number': [if (it.isOpen) 'open', if (it.isDeleted) 'deleted'],
        },
    },
    'looked': looked,
    'seen': {
      for (final area in SyncArea.values)
        area.name: {
          for (final MapEntry(key: (its, device), value: number)
              in seen.entries)
            if (its == area) device: number,
        },
    },
  });
}
