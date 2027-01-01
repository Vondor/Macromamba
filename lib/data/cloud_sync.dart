// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import '../domain/sync/content.dart';
import '../domain/sync/shared_data.dart';
import 'app_database.dart';
import 'cloud_content.dart';
import 'cloud_file.dart';
import 'cloud_folder.dart';
import 'cloud_state.dart';
import 'locked_file.dart';
import 'tables.dart';

/// How a round has ended. Only after [done] has this phone written anything.
enum CloudOutcome {
  done,

  /// Another device has set a password, or another one than this phone has.
  passwordNeeded,

  /// The one it was given opens nothing.
  passwordWrong,

  /// This phone has a password, but the files in the folder have none: another
  /// device took it away, or it was never there. Nothing of them is read, because
  /// whoever runs the cloud could have put them there. Somebody has to say
  /// whether to go on without one or to set it ([CloudSync.setPassword]).
  filesAreOpen,

  /// The folder did not answer. What was read until then is kept.
  unreachable,
}

/// What somebody may want to know about one file or device.
enum CloudNoteKind {
  /// Half of a file, a changed one, or none that the app would write. The last
  /// good one stays in use.
  damaged,

  /// From a newer version of the app. It was not touched.
  newerApp,

  /// The cloud shows an older file than one that was read before.
  older,

  /// Under an earlier password. That device has to get the new one.
  otherPassword,

  /// Another device's file without a password, although there is one now. Only
  /// that device deletes it, once it has the password.
  stillOpen,

  /// More devices or files than the app looks at.
  tooMany,

  /// This phone's data of an area are more than fit into a file.
  tooLarge,

  /// A file of this phone did not arrive as it was sent. The one before is still
  /// there.
  notWritten,

  /// An old file of this phone is still in the cloud. The next round tries again.
  notRemoved,
}

/// [area] and [device] are null if it is not about one.
typedef CloudNote = ({CloudNoteKind kind, SyncArea? area, String? device});

typedef CloudResult = ({
  CloudOutcome outcome,
  Set<CloudNote> notes,

  /// Whether anything of another device was taken over, so that the pages have to
  /// read again.
  bool hasNews,

  /// Whether [CloudSync.setPassword] has changed it.
  bool hasNewPassword,
});

enum CloudStep { looking, reading, joining, writing }

/// [done] of [step], from 0 to 1.
typedef CloudProgress = ({CloudStep step, double done});

/// Brings this phone and the folder of the user's cloud together
/// (docs/DATA_FORMAT.md, "Files in the user's cloud"). Nothing in the app calls it
/// yet; the pages for it come with M6.5, and they have to ask before the first
/// round.
///
/// The password is as `composed` makes it. It is never stored here, and neither is
/// a key: both are in memory as long as this object is.
final class CloudSync {
  CloudSync(this._store, this._folder, {this.onProgress});

  final AppDatabase _store;
  final CloudFolder _folder;
  final void Function(CloudProgress progress)? onProgress;

  /// Keys by the password and what else they were made with.
  final _keys = <(String, String), Uint8List>{};

  /// Files that are of no use with [_password], so that they are not loaded again
  /// every time.
  final _useless = <CloudEntry, CloudNoteKind>{};
  String? _password;

  /// Files of areas that are off, of which only the first line matters.
  final _heads = <CloudEntry, CloudFile>{};

  Future<void> _last = Future.value();

  /// Reads what other devices have written, and writes what this phone has of
  /// these [areas]. Its files of all other areas are deleted from the folder; with
  /// no areas that is all it does. If that fails, it is in the notes, and the next
  /// round tries again.
  Future<CloudResult> run(Set<SyncArea> areas, {String? password}) =>
      _alone(() => _rounds(areas, password, null));

  /// Sets the password [to], or none, in place of [from]. First all files are
  /// written anew, then the old ones are deleted. Does nothing unless [from] opens
  /// what the other devices have.
  ///
  /// From `hasNewPassword` on only [to] is the right one, also if not all files
  /// could be written: the next [run] goes on. Whoever calls this keeps both until
  /// the result is there. If the app was ended meanwhile, a [run] with [to] goes
  /// on, or finds it wrong or not needed: then nothing was changed, and [from] is
  /// still right.
  Future<CloudResult> setPassword(
    Set<SyncArea> areas, {
    required String? from,
    required String? to,
  }) => _alone(() => _rounds(areas, from, (to,)));

  /// Forgets what is known of the folder, for another one. The files in it stay
  /// unless [run] has deleted them before.
  Future<void> forget() => _alone(() async {
    _useless.clear();
    _heads.clear();
    await _update((it) => CloudState(device: it.device, number: it.number));
  });

  Future<T> _alone<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<CloudResult> _rounds(
    Set<SyncArea> areas,
    String? password,
    (String?,)? next,
  ) async {
    if (_password != password) _useless.clear();
    _password = password;
    _keys.removeWhere((key, _) => key.$1 != password);
    final notes = <CloudNote>{};
    var hasNews = false;
    while (true) {
      final round = _Round(this, areas, password, next, notes);
      final outcome = await round.run();
      hasNews = hasNews || round.hasNews;
      if (outcome != null) {
        return (
          outcome: outcome,
          notes: notes,
          hasNews: hasNews,
          hasNewPassword: round.hasNewPassword,
        );
      }
    }
  }

  void _tell(CloudStep step, double done) =>
      onProgress?.call((step: step, done: done));

  Future<Uint8List> _keyOf(FileLock lock, String password) async {
    final json = lock.toJson()..remove('nonce');
    return _keys[(password, '$json')] ??= await _keyBeside(lock, password);
  }

  // Static, so that nothing but the arguments goes to the other side. The same
  // for all others that do.
  static Future<Uint8List> _keyBeside(FileLock lock, String password) =>
      Isolate.run(() => lock.keyOf(password));

  static String _checkOf(Uint8List key) => [
    for (final it in checksumOf([utf8.encode('macromamba-cloud'), key]).take(4))
      it.toRadixString(16).padLeft(2, '0'),
  ].join();

  Future<CloudState> _read(Change change) async => CloudState.of(
    (await change.select("SELECT value FROM setting WHERE name = 'cloud'"))
            .firstOrNull?['value']
        as String?,
    device: _store.deviceId,
  );

  Future<CloudState> _update(CloudState Function(CloudState) change) =>
      _store.write((write) async {
        final now = change(await _read(write));
        await write.writeSetting(SettingKey.cloud, now.text);
        return now;
      });
}

/// The limits for one round. All are checked before any work is done.
const _mostDevices = 20;

/// Of one device and area, if the newest ones are of no use.
const _mostTries = 3;

/// Keys that are made in one round. Each takes about a second.
const _mostKeys = 6;

/// In memory at once. What is left is read in another round right after.
const _mostAtOnce = 2 * mostCloudBytes;

/// A file of another device, loaded but not opened.
typedef _Loaded = ({CloudEntry entry, CloudName name, CloudFile file});

final class _Round {
  _Round(this._sync, this._areas, this._password, this._next, this._notes);

  final CloudSync _sync;
  final Set<SyncArea> _areas;
  final String? _password;

  /// The password to be set.
  final (String?,)? _next;
  final Set<CloudNote> _notes;
  var hasNews = false;
  var hasNewPassword = false;

  late CloudState _state;
  final _names = <CloudEntry, CloudName>{};
  var _hasMore = false;
  var _keysMade = 0;

  String get _me => _sync._store.deviceId;
  CloudFolder get _folder => _sync._folder;

  void _note(CloudNoteKind kind, [SyncArea? area, String? device]) =>
      _notes.add((kind: kind, area: area, device: device));

  /// Null if there is more to read.
  Future<CloudOutcome?> run() async {
    try {
      return await _run();
    } on CloudFolderException {
      return CloudOutcome.unreachable;
    }
  }

  Future<CloudOutcome?> _run() async {
    _sync._tell(CloudStep.looking, 0);
    final entries = await _folder.list();
    for (final it in entries) {
      if (CloudName.of(it.name) case final name?) _names[it] = name;
    }
    _state = await _sync._store.write(_sync._read);
    // First, and whatever else is wrong: somebody has said no to these.
    await _remove((it) => !_areas.contains(it.known), isOff: true);
    if (_areas.isEmpty) return CloudOutcome.done;

    final loaded = await _load();
    final files = [for (final it in loaded.values) it.file, ...await _others()];
    final before = _state.known;
    final latest = files.fold<CloudFile?>(
      null,
      (best, it) => best == null || isLaterTurn(it.turn, best.turn) ? it : best,
    );
    final isNews =
        latest != null &&
        (before == null || isLaterTurn(latest.turn, before.turn));
    final password = _password;
    final lock = isNews ? latest.lock : before?.lock;
    KnownLock known;
    if (lock != null) {
      if (password == null) return CloudOutcome.passwordNeeded;
      if (!await _isRight(password, lock, isNews ? null : before!.check, [
        for (final it in files)
          if (it.turn == latest?.turn) it,
      ])) {
        return CloudOutcome.passwordWrong;
      }
      known = (
        turn: isNews ? latest.turn : before!.turn,
        lock: lock,
        check: CloudSync._checkOf(await _sync._keyOf(lock, password)),
      );
    } else if (password != null && (before != null || latest != null)) {
      return CloudOutcome.filesAreOpen;
    } else if (password != null) {
      known = await _newLock(password, 1);
    } else {
      known = (isNews ? latest.turn : before?.turn ?? neverLocked).withoutLock;
    }
    // Before anything is read that says so, as that is not read again.
    _state = await _sync._update((it) => it.copyWith(known: (known,)));

    final isReachable = await _takeOver(loaded, known);
    if (!isReachable) return CloudOutcome.unreachable;
    if (_hasMore) return null;

    if (_next case (final to,)) {
      final no = known.turn.no + 1;
      known = to == null
          ? (no: no, by: _me).withoutLock
          : await _newLock(to, no);
      _state = await _sync._update((it) => it.copyWith(known: (known,)));
      hasNewPassword = true;
      _sync
        .._useless.clear()
        .._password = to;
    }
    await _write(known, to: _next == null ? password : _next.$1);
    return CloudOutcome.done;
  }

  Future<KnownLock> _newLock(String password, int no) async {
    final lock = FileLock.fresh();
    return (
      turn: (no: no, by: _me),
      lock: lock,
      check: CloudSync._checkOf(await _sync._keyOf(lock, password)),
    );
  }

  /// What this phone knows of the password decides, or otherwise one of the files
  /// that said that there is a new one.
  Future<bool> _isRight(
    String password,
    FileLock lock,
    String? check,
    List<CloudFile> files,
  ) async {
    if (check != null) {
      return CloudSync._checkOf(await _sync._keyOf(lock, password)) == check;
    }
    for (final it in files.take(_mostTries)) {
      if (it.lock == null) continue;
      final key = await _sync._keyOf(it.lock!, password);
      if (await _opens(it, key)) return true;
    }
    return false;
  }

  static Future<bool> _opens(CloudFile file, Uint8List key) =>
      Isolate.run(() async {
        try {
          return await file.open(key) != null;
        } on CloudFaultException {
          // The seal was right.
          return true;
        }
      });

  // Reading.

  /// The files of each area and other device, the newest first, without those that
  /// are no newer than what was read.
  Iterable<(SyncArea, String, List<CloudEntry>)> _newFiles() sync* {
    final files = <(SyncArea, String), List<CloudEntry>>{};
    final newer = <String>{};
    for (final MapEntry(key: entry, value: name) in _names.entries) {
      if (name.device == _me) continue;
      final area = name.known;
      if (area == null) {
        newer.add(name.device);
      } else if (_areas.contains(area)) {
        (files[(area, name.device)] ??= []).add(entry);
      }
    }
    for (final it in newer.take(_mostDevices)) {
      _note(CloudNoteKind.newerApp, null, it);
    }
    final devices = {for (final (_, device) in files.keys) device}.toList()
      ..sort((a, b) {
        // Those that are known come first, so that many new ones can't hide them.
        final isKnown = _isKnown(b) ? 1 : 0, other = _isKnown(a) ? 1 : 0;
        return isKnown != other ? isKnown - other : a.compareTo(b);
      });
    if (devices.length > _mostDevices) _note(CloudNoteKind.tooMany);
    for (final device in devices.take(_mostDevices)) {
      for (final area in SyncArea.values) {
        final its = files[(area, device)];
        if (its == null) continue;
        its.sort((a, b) => _names[b]!.number.compareTo(_names[a]!.number));
        final seen = _state.seen[(area, device)] ?? 0;
        if (_names[its.first]!.number < seen) {
          _note(CloudNoteKind.older, area, device);
        }
        yield (
          area,
          device,
          [
            for (final it in its)
              if (_names[it]!.number > seen) it,
          ],
        );
      }
    }
  }

  bool _isKnown(String device) =>
      SyncArea.values.any((it) => _state.seen.containsKey((it, device)));

  late final _unread = <(SyncArea, String), List<CloudEntry>>{
    for (final (area, device, files) in _newFiles()) (area, device): files,
  };

  /// The newest file of each that looks whole.
  Future<Map<(SyncArea, String), _Loaded>> _load() async {
    final loaded = <(SyncArea, String), _Loaded>{};
    var (bytes, i) = (0, 0);
    for (final key in _unread.keys) {
      _sync._tell(CloudStep.reading, i++ / _unread.length);
      if (bytes > _mostAtOnce - mostCloudBytes) {
        _hasMore = true;
        break;
      }
      if (await _nextOf(key) case final it?) {
        loaded[key] = it;
        bytes += math.max(it.entry.size, 1);
      }
    }
    return loaded;
  }

  /// One file of each other device that has none in these areas, and one of this
  /// phone if it has forgotten what it knew of the folder. Nothing of it is read
  /// but the first line: it can say that there is a password.
  Future<List<CloudFile>> _others() async {
    final others = <String, CloudEntry>{};
    final isHere = {for (final (_, device) in _unread.keys) device};
    for (final MapEntry(key: entry, value: name) in _names.entries) {
      if (name.device == _me && _state.known != null) continue;
      if (name.known == null) continue;
      if (isHere.contains(name.device)) continue;
      final other = others[name.device];
      if (other == null || name.number > _names[other]!.number) {
        others[name.device] = entry;
      }
    }
    final files = <CloudFile>[];
    for (final entry in others.values.take(_mostDevices)) {
      if (_sync._heads[entry] case final file?) {
        files.add(file);
      } else if (entry.size <= mostCloudBytes &&
          !_sync._useless.containsKey(entry)) {
        final bytes = await _folder.read(entry.name, most: mostCloudBytes);
        if (bytes == null) continue;
        try {
          files.add(
            _sync._heads[entry] = CloudFile.read(_names[entry]!, bytes),
          );
        } on CloudFaultException {
          // It is no area of this phone, so nobody here misses it.
          _sync._useless[entry] = CloudNoteKind.damaged;
        }
      }
    }
    return files;
  }

  final _tries = <(SyncArea, String), int>{};

  /// The next file of the same area and device that looks whole, or null.
  Future<_Loaded?> _nextOf((SyncArea, String) key) async {
    final (area, device) = key;
    final files = _unread[key]!;
    while (files.isNotEmpty) {
      final tries = _tries[key] = (_tries[key] ?? 0) + 1;
      if (tries > _mostTries) break;
      final entry = files.removeAt(0);
      if (_sync._useless[entry] case final kind?) {
        _note(kind, area, device);
        continue;
      }
      if (entry.size > mostCloudBytes) {
        _isUseless(entry, CloudNoteKind.damaged);
        continue;
      }
      final bytes = await _folder.read(entry.name, most: mostCloudBytes);
      // Gone since the folder was listed: there is a newer one.
      if (bytes == null) continue;
      try {
        return (
          entry: entry,
          name: _names[entry]!,
          file: CloudFile.read(_names[entry]!, bytes),
        );
      } on CloudFaultException catch (error) {
        _isUseless(entry, switch (error.fault) {
          CloudFault.damaged => CloudNoteKind.damaged,
          CloudFault.newerApp => CloudNoteKind.newerApp,
        });
      }
    }
    return null;
  }

  /// A half one can become whole, but then it has another size.
  void _isUseless(CloudEntry entry, CloudNoteKind kind) {
    final name = _names[entry]!;
    _note(kind, name.known, name.device);
    _sync._useless[entry] = kind;
  }

  /// Opens what was loaded and joins it with the data of this phone. False if the
  /// folder did not answer any more.
  Future<bool> _takeOver(
    Map<(SyncArea, String), _Loaded> loaded,
    KnownLock known,
  ) async {
    final news = <((SyncArea, String), int, AreaData)>[];
    final lastNo = await _sync._store.write((it) => _lastNo(it, _me));
    var isReachable = true;
    for (final MapEntry(:key, value: first) in loaded.entries) {
      _Loaded? it = first;
      while (it != null) {
        final data = await _open(it, known, lastNo);
        if (data != null) {
          news.add((key, it.name.number, data));
          break;
        }
        try {
          it = await _nextOf(key);
        } on CloudFolderException {
          isReachable = false;
          break;
        }
      }
    }
    if (news.isNotEmpty) await _join(news);
    return isReachable;
  }

  Future<AreaData?> _open(_Loaded it, KnownLock known, int lastNo) async {
    final file = it.file;
    final area = it.name.known!;
    final lock = file.lock;
    if (lock == null && known.lock != null) {
      _isUseless(it.entry, CloudNoteKind.stillOpen);
      return null;
    }
    if (lock != null && known.lock == null) {
      _isUseless(it.entry, CloudNoteKind.otherPassword);
      return null;
    }
    Uint8List? key;
    if (lock != null) {
      if (!lock.hasKeyOf(known.lock!) && ++_keysMade > _mostKeys) {
        _note(CloudNoteKind.tooMany);
        return null;
      }
      key = await _sync._keyOf(lock, _password!);
    }
    try {
      final data = await _decode(file, area, key);
      if (data == null) {
        _isUseless(
          it.entry,
          file.turn == known.turn
              ? CloudNoteKind.damaged
              : CloudNoteKind.otherPassword,
        );
        return null;
      }
      // Nobody else can know of something that this phone has not written yet.
      if ((data.knowledge[_me] ?? 0) <= lastNo) return data;
    } on CloudFaultException {
      // See below.
    }
    _isUseless(it.entry, CloudNoteKind.damaged);
    return null;
  }

  static Future<AreaData?> _decode(
    CloudFile file,
    SyncArea area,
    Uint8List? key,
  ) => Isolate.run(() async {
    final content = await file.open(key);
    try {
      return content == null ? null : decodeArea(area, content);
    } on FormatException {
      throw const CloudFaultException(CloudFault.damaged);
    }
  });

  static Future<int> _lastNo(Change change, String me) async =>
      (await change.select(
            'SELECT last_change_no FROM own_device WHERE device_id = ?',
            [me],
          )).single['last_change_no']!
          as int;

  Future<void> _join(List<((SyncArea, String), int, AreaData)> news) async {
    _sync._tell(CloudStep.joining, 0);
    final others = [
      for (final ((area, _), _, data) in news) SharedData({area: data}),
    ];
    for (var tries = 0; ; tries++) {
      final (mine, lastNo, now) = await _sync._store.write(
        (change) async => (
          await change.readShared(),
          await _lastNo(change, _me),
          await change.binDate(),
        ),
      );
      final joined = await _joinedBeside(mine, others, now);
      final isWritten = await _sync._store.write((change) async {
        var data = joined;
        if (await _lastNo(change, _me) != lastNo) {
          // Somebody has changed something meanwhile. Once more, but in the end
          // nobody may come between.
          if (tries < 2) return false;
          data = _joined(
            await change.readShared(),
            others,
            await change.binDate(),
          );
        }
        if (data != null) {
          await change.writeShared(
            data,
            onProgress: (done) => _sync._tell(CloudStep.joining, done),
          );
          hasNews = true;
        }
        final seen = {..._state.seen};
        for (final ((area, device), number, _) in news) {
          seen[(area, device)] = number;
          await change.heardFrom(area, device);
        }
        final now = (await _sync._read(change)).copyWith(seen: seen);
        await change.writeSetting(SettingKey.cloud, now.text);
        _state = now;
        return true;
      });
      if (isWritten) return;
    }
  }

  static Future<SharedData?> _joinedBeside(
    SharedData mine,
    List<SharedData> others,
    int now,
  ) => Isolate.run(() => _joined(mine, others, now));

  /// Null if the others have nothing new. Nothing is erased here. The start of the
  /// app does that, by a clock that it believes.
  static SharedData? _joined(
    SharedData mine,
    List<SharedData> others,
    int now,
  ) {
    final all = others
        .fold(mine, (all, it) => all.joinedWith(it))
        .tidied(now: now, isOver: (_) => false);
    return all == mine ? null : all;
  }

  // Writing.

  Future<void> _write(KnownLock known, {required String? to}) async {
    final areas = [
      for (final it in SyncArea.values)
        if (_areas.contains(it)) it,
    ];
    final data = await _sync._store.write((change) => change.readShared());
    final key = known.lock == null
        ? null
        : await _sync._keyOf(known.lock!, to!);
    final good = <SyncArea, int>{};
    for (final (i, area) in areas.indexed) {
      _sync._tell(CloudStep.writing, i / areas.length);
      final its = data[area];
      final (content, checksum) = await _contentOf(area, its);
      final last = _state.own[area];
      final newest = [
        for (final MapEntry(key: entry, value: name) in _names.entries)
          if (name.device == _me && name.known == area)
            (number: name.number, size: entry.size),
      ].fold((number: 0, size: 0), (a, b) => b.number > a.number ? b : a);
      // One after the last that is known is half, or nobody has looked at it.
      if (last != null &&
          last.content == checksum &&
          last.turn == known.turn &&
          newest == (number: last.number, size: last.size)) {
        good[area] = last.number;
        continue;
      }
      if (content.length > mostCloudContent) {
        _note(CloudNoteKind.tooLarge, area);
        continue;
      }
      // The number first: none is ever used twice, whatever happens to the file.
      final inFolder = _names.values
          .where((it) => it.device == _me)
          .fold(0, (most, it) => math.max(most, it.number));
      _state = await _sync._update(
        (it) => it.copyWith(number: math.max(it.number, inFolder) + 1),
      );
      final name = CloudName(area.name, _me, _state.number);
      final turn = known.turn, lock = known.lock?.forNextFile();
      final bytes = await _fileOf(name, turn, content, lock, key);
      if (bytes.length > mostCloudBytes) {
        _note(CloudNoteKind.tooLarge, area);
        continue;
      }
      await _folder.write('$name', bytes);
      _names[(name: '$name', size: bytes.length)] = name;
      final arrived = await _folder.read('$name', most: mostCloudBytes);
      if (arrived == null || !_areSame(arrived, bytes)) {
        _note(CloudNoteKind.notWritten, area);
        continue;
      }
      _state = await _sync._update(
        (it) => it.copyWith(
          own: {
            ...it.own,
            area: (
              number: name.number,
              size: bytes.length,
              content: checksum,
              turn: turn,
            ),
          },
        ),
      );
      good[area] = name.number;
    }
    // All the new ones are there before the first old one goes.
    await _remove((it) => it.number < (good[it.known] ?? 0));
    _sync._tell(CloudStep.writing, 1);
  }

  static Future<(Uint8List, String)> _contentOf(SyncArea area, AreaData data) =>
      Isolate.run(() {
        final content = encodeArea(area, data);
        return (content, base64.encode(checksumOf([content])));
      });

  static Future<Uint8List> _fileOf(
    CloudName name,
    LockTurn turn,
    Uint8List content,
    FileLock? lock,
    Uint8List? key,
  ) => Isolate.run(
    () => CloudFile.write(name, turn, content, lock: lock, key: key),
  );

  /// Deletes files of this phone.
  Future<void> _remove(
    bool Function(CloudName) isOld, {
    bool isOff = false,
  }) async {
    for (final MapEntry(key: entry, value: name) in _names.entries.toList()) {
      if (name.device != _me || name.known == null || !isOld(name)) continue;
      try {
        await _folder.delete(entry.name);
        _names.remove(entry);
      } on CloudFolderException {
        _note(CloudNoteKind.notRemoved, name.known);
      }
    }
  }

  static bool _areSame(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

extension on LockTurn {
  KnownLock get withoutLock => (turn: this, lock: null, check: null);
}
