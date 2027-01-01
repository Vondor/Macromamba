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

/// How a round has ended. If it is about the password, this phone has written
/// nothing.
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

  /// The password could not be set, and nothing was changed: the number of its
  /// setting can't go up any more. Nobody sets one a million times, so somebody has
  /// put a made-up file into the folder. Another folder helps ([CloudSync.forget]).
  passwordNotSet,

  /// There is no room in the cloud for some of the files. All else was done.
  full,

  /// The cloud wants somebody to sign in again.
  signInRefused,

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

  /// A file without a password, although there is one now. Only the device that
  /// wrote it deletes it, once it has the password. It can be this phone's, if the
  /// new one could not be written.
  stillOpen,

  /// More devices or files than the app looks at.
  tooMany,

  /// This phone's data of an area are more than fit into a file.
  tooLarge,

  /// A file of this phone did not arrive as it was sent. The one before is still
  /// there.
  notWritten,

  /// An old file of this phone is still in the cloud, or one of an area that is
  /// off. The next round tries again, also one without any areas.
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

/// How far a number may be ahead of what is known. Anybody can write a file with
/// any number in the folder, and after the highest one there is no other.
const _mostAhead = 1000000;
const _mostTurnsAhead = 1000;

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

  CloudState? _stateOrNull;
  CloudState get _state => _stateOrNull!;
  set _state(CloudState it) => _stateOrNull = it;
  final _names = <CloudEntry, CloudName>{};
  var _hasMore = false;
  var _keysMade = 0;

  /// Devices with a file in these areas that is of no use, and those that are left
  /// for the next round.
  final _failed = <String>{};
  final _later = <String>{};
  CloudFolderProblem? _problem;

  String get _me => _sync._store.deviceId;
  CloudFolder get _folder => _sync._folder;

  void _note(CloudNoteKind kind, [SyncArea? area, String? device]) =>
      _notes.add((kind: kind, area: area, device: device));

  /// Null if there is more to read.
  Future<CloudOutcome?> run() async {
    try {
      return await _run();
    } on CloudFolderException catch (error) {
      _noteOpen();
      return _outcomeOf(error.problem);
    }
  }

  static CloudOutcome _outcomeOf(CloudFolderProblem problem) =>
      switch (problem) {
        CloudFolderProblem.full => CloudOutcome.full,
        CloudFolderProblem.signInRefused => CloudOutcome.signInRefused,
        CloudFolderProblem.unreachable => CloudOutcome.unreachable,
      };

  /// This phone's own files that the password has not reached.
  void _noteOpen() {
    if (_stateOrNull?.known?.lock == null) return;
    for (final MapEntry(key: (area, _), value: it) in _state.files.entries) {
      if (it.isOpen && !it.isDeleted) {
        _note(CloudNoteKind.stillOpen, area, _me);
      }
    }
  }

  Future<CloudOutcome?> _run() async {
    _sync._tell(CloudStep.looking, 0);
    final entries = await _folder.list();
    for (final it in entries) {
      if (CloudName.of(it.name) case final name?) _names[it] = name;
    }
    _state = await _sync._store.write(_sync._read);
    await _confirmDeleted();
    // First, and whatever else is wrong: somebody has said no to these.
    await _removeOff();
    if (_areas.isEmpty) {
      return _problem == CloudFolderProblem.signInRefused
          ? CloudOutcome.signInRefused
          : CloudOutcome.done;
    }

    final loaded = await _load();
    final others = await _others(loaded);
    await _dropFarTurns(loaded, others);
    final files = [
      for (final it in [...loaded.values, ...others]) it.file,
    ];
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
    final looked = {..._state.looked};
    for (final (:name, entry: _, file: _) in [...loaded.values, ...others]) {
      if (name.device != _me && name.number > (looked[name.device] ?? 0)) {
        looked[name.device] = name.number;
      }
    }
    _state = await _sync._update(
      (it) => it.copyWith(known: (known,), looked: looked),
    );

    await _takeOver(loaded, known);
    if (_problem case final problem?) {
      _noteOpen();
      return _outcomeOf(problem);
    }
    if (_hasMore) return null;

    if (_next case (final to,)) {
      final no = known.turn.no + 1;
      if (no > mostTurns) return CloudOutcome.passwordNotSet;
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
    _noteOpen();
    return switch (_problem) {
      final problem? => _outcomeOf(problem),
      null => CloudOutcome.done,
    };
  }

  /// A file can say that the password was set a million times, and then nobody
  /// could set it any more. What is far ahead of this phone is not believed; the
  /// first time, what is far ahead of any other file, and an open file that is
  /// far from the first setting. For a locked one this phone needs the password in
  /// any case.
  Future<void> _dropFarTurns(
    Map<(SyncArea, String), _Loaded> loaded,
    List<_Loaded> others,
  ) async {
    final all = [...loaded.values, ...others];
    if (all.isEmpty) return;
    final least =
        _state.known?.turn.no ??
        all
            .map((it) => it.file.lock == null ? 0 : it.file.turn.no)
            .reduce(math.min);
    bool isFar(_Loaded it) => it.file.turn.no > least + _mostTurnsAhead;
    for (final it in others.where(isFar)) {
      _isUseless(it.entry, CloudNoteKind.damaged);
    }
    others.removeWhere(isFar);
    for (final MapEntry(:key, value: first) in loaded.entries.toList()) {
      _Loaded? it = first;
      while (it != null && isFar(it)) {
        _isUseless(it.entry, CloudNoteKind.damaged);
        it = await _nextOf(key);
      }
      if (it == null) {
        loaded.remove(key);
      } else {
        loaded[key] = it;
      }
    }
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

  static Future<bool> _isWhole(CloudFile file, Uint8List? key) =>
      Isolate.run(() async {
        try {
          return await file.open(key) != null;
        } on CloudFaultException {
          return false;
        }
      });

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
      ..sort(_knownFirst);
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

  /// So that many new ones can't hide them.
  int _knownFirst(String a, String b) {
    final isKnown = _isKnown(b) ? 1 : 0, other = _isKnown(a) ? 1 : 0;
    return isKnown != other ? isKnown - other : a.compareTo(b);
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
        _later.addAll([
          for (final (_, device) in _unread.keys.skip(i - 1)) device,
        ]);
        break;
      }
      if (await _nextOf(key) case final it?) {
        loaded[key] = it;
        bytes += math.max(it.entry.size, 1);
      }
    }
    return loaded;
  }

  /// The first line of one more file of each other device of which none was
  /// loaded, or one that was of no use, and of this phone if it has forgotten what
  /// it knew of the folder. It can say that there is a password. Nothing else of it
  /// is read, whatever its area.
  Future<List<_Loaded>> _others(Map<(SyncArea, String), _Loaded> loaded) async {
    final isHere = {
      for (final (_, device) in loaded.keys)
        if (!_failed.contains(device)) device,
      ..._later,
    };
    final others = <String, List<CloudEntry>>{};
    for (final MapEntry(key: entry, value: name) in _names.entries) {
      final CloudName(:device, :number, :known) = name;
      if (known == null || isHere.contains(device)) continue;
      if (device == _me && _state.known != null) continue;
      if (number <= (_state.looked[device] ?? 0)) continue;
      if (_areas.contains(known) &&
          number <= (_state.seen[(known, device)] ?? 0)) {
        continue;
      }
      (others[device] ??= []).add(entry);
    }
    final devices = others.keys.toList()..sort(_knownFirst);
    return [
      for (final device in devices.take(_mostDevices))
        ?await _headOf(others[device]!),
    ];
  }

  /// Of the newest one that can be read.
  Future<_Loaded?> _headOf(List<CloudEntry> files) async {
    files.sort((a, b) => _names[b]!.number.compareTo(_names[a]!.number));
    var tries = 0;
    for (final entry in files) {
      final name = _names[entry]!;
      if (_sync._heads[entry] case final file?) {
        return (entry: entry, name: name, file: file);
      }
      if (entry.size > mostCloudBytes || _sync._useless.containsKey(entry)) {
        continue;
      }
      if (++tries > _mostTries) break;
      final bytes = await _folder.read(entry.name, most: mostCloudBytes);
      if (bytes == null) continue;
      try {
        final file = _sync._heads[entry] = CloudFile.read(name, bytes);
        return (entry: entry, name: name, file: file);
      } on CloudFaultException {
        // Nobody here misses an area that is off, so it is not in the notes.
        if (bytes.length == entry.size) {
          _sync._useless[entry] = CloudNoteKind.damaged;
        }
      }
    }
    return null;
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
        _failed.add(device);
        continue;
      }
      if (entry.size > mostCloudBytes) {
        _failed.add(device);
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
        _failed.add(device);
        if (bytes.length != entry.size) {
          // Cut off on the way, or another one than was listed. The next round
          // loads it again.
          _note(CloudNoteKind.damaged, area, device);
          continue;
        }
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

  /// Opens what was loaded and joins it with the data of this phone. There is a
  /// [_problem] if the folder did not answer any more.
  Future<void> _takeOver(
    Map<(SyncArea, String), _Loaded> loaded,
    KnownLock known,
  ) async {
    final news = <((SyncArea, String), int, AreaData)>[];
    final lastNo = await _sync._store.write((it) => _lastNo(it, _me));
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
        } on CloudFolderException catch (error) {
          _problem = error.problem;
          break;
        }
      }
    }
    if (news.isNotEmpty) await _join(news);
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
      if ((data.knowledge[_me] ?? 0) <= lastNo) return data;
      // Nobody else can know of something that this phone has not written yet, nor
      // have it. The claim can have come from a made-up file that the other device
      // has read, so all else in this one counts.
      final hasIt = data.things.values.any(
        (it) => it.all.any((it) => it.id.by == _me && it.id.no > lastNo),
      );
      if (!hasIt) {
        return AreaData(
          knowledge: {...data.knowledge, _me: lastNo},
          things: data.things,
        );
      }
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
      if (last != null &&
          last.content == checksum &&
          last.turn == known.turn &&
          _names.containsKey((
            name: '${CloudName(area.name, _me, last.number)}',
            size: last.size,
          ))) {
        good[area] = last.number;
        continue;
      }
      if (content.length > mostCloudContent) {
        _note(CloudNoteKind.tooLarge, area);
        continue;
      }
      // The number first: none is ever used twice, whatever happens to the file.
      final least = await _lastNumber(known.lock, key);
      final isThere = {
        for (final it in _names.values)
          if (it.device == _me) it.number,
      };
      var number = least + 1;
      while (isThere.contains(number)) {
        number++;
      }
      if (number > CloudName.mostNumber) {
        _note(CloudNoteKind.notWritten, area);
        continue;
      }
      _state = await _sync._update((it) => it.copyWith(number: number));
      final name = CloudName(area.name, _me, number);
      final turn = known.turn, lock = known.lock?.forNextFile();
      final bytes = await _fileOf(name, turn, content, lock, key);
      if (bytes.length > mostCloudBytes) {
        _note(CloudNoteKind.tooLarge, area);
        continue;
      }
      _state = await _sync._update(
        (it) => it.copyWith(
          files: {
            ...it.files,
            (area, number): (isOpen: lock == null, isDeleted: false),
          },
        ),
      );
      try {
        await _folder.write('$name', bytes);
      } on CloudFolderException catch (error) {
        if (error.problem != CloudFolderProblem.full) rethrow;
        // A smaller one may still fit.
        _problem = error.problem;
        _note(CloudNoteKind.notWritten, area);
        continue;
      }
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
    await _remove((area, number) => good[area] != null && number != good[area]);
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

  /// The last number that this phone has given to a file. If it has lost what it
  /// knew, a file in the folder can have a higher one. That counts only if the file
  /// is whole, and not if it is far ahead: then the other devices would not read
  /// what comes after the end of all numbers.
  Future<int> _lastNumber(FileLock? lock, Uint8List? key) async {
    final last = _state.number;
    final ahead = [
      for (final MapEntry(key: entry, value: name) in _names.entries)
        if (name.device == _me &&
            name.number > last &&
            name.number <= last + _mostAhead &&
            entry.size <= mostCloudBytes)
          entry,
    ]..sort((a, b) => _names[b]!.number.compareTo(_names[a]!.number));
    for (final entry in ahead.take(_mostDevices)) {
      final bytes = await _folder.read(entry.name, most: mostCloudBytes);
      if (bytes == null) continue;
      try {
        final file = CloudFile.read(_names[entry]!, bytes);
        // One under an earlier password can't be opened here.
        final isOther =
            file.lock != null && !(lock?.hasKeyOf(file.lock!) ?? false);
        if (isOther || await _isWhole(file, file.lock == null ? null : key)) {
          return _names[entry]!.number;
        }
      } on CloudFaultException {
        continue;
      }
    }
    return last;
  }

  /// What was deleted and is not listed any more is gone.
  Future<void> _confirmDeleted() async {
    final isListed = {
      for (final it in _names.values)
        if (it.device == _me) (it.known, it.number),
    };
    bool isGone((SyncArea, int) file, FileMark it) =>
        it.isDeleted && !isListed.contains(file);
    if (_state.files.entries.any((it) => isGone(it.key, it.value))) {
      _state = await _sync._update(
        (it) => it.copyWith(files: {...it.files}..removeWhere(isGone)),
      );
    }
  }

  /// The files of areas that are off. The list can be late, so those that it does
  /// not show are deleted too, and it is asked again whether they are gone.
  Future<void> _removeOff() async {
    bool isOff(SyncArea area) => !_areas.contains(area);
    final areas = await _remove((area, _) => isOff(area));
    if (_state.own.keys.any(isOff)) {
      // Switched on again, it is written again.
      _state = await _sync._update(
        (it) => it.copyWith(
          own: {...it.own}..removeWhere((area, _) => isOff(area)),
        ),
      );
    }
    if (areas.isEmpty) return;
    final List<CloudEntry> entries;
    try {
      entries = await _folder.list();
    } on CloudFolderException {
      for (final it in areas) {
        _note(CloudNoteKind.notRemoved, it);
      }
      rethrow;
    }
    for (final it in entries) {
      final name = CloudName.of(it.name);
      if (name == null || name.device != _me) continue;
      if (name.known case final area? when isOff(area)) {
        _names[it] = name;
        _note(CloudNoteKind.notRemoved, area);
      }
    }
    await _confirmDeleted();
  }

  /// Deletes files of this phone, those that are listed and those that it has
  /// written itself. Returns the areas of those that the cloud says are deleted.
  Future<Set<SyncArea>> _remove(
    bool Function(SyncArea area, int number) isOld,
  ) async {
    final files = {
      for (final name in _names.values)
        if (name.device == _me)
          if (name.known case final area?) (area, name.number),
      for (final MapEntry(key: file, value: it) in _state.files.entries)
        if (!it.isDeleted) file,
    };
    final deleted = <(SyncArea, int)>{};
    for (final (area, number) in files) {
      if (!isOld(area, number)) continue;
      final name = '${CloudName(area.name, _me, number)}';
      try {
        await _folder.delete(name);
        _names.removeWhere((it, _) => it.name == name);
        deleted.add((area, number));
      } on CloudFolderException catch (error) {
        _note(CloudNoteKind.notRemoved, area);
        if (error.problem == CloudFolderProblem.signInRefused) {
          _problem = error.problem;
        }
      }
    }
    if (deleted.isNotEmpty) {
      _state = await _sync._update(
        (it) => it.copyWith(
          files: {
            ...it.files,
            for (final file in deleted)
              if (it.files[file] case final mark?)
                file: (isOpen: mark.isOpen, isDeleted: true),
          },
        ),
      );
    }
    return {for (final (area, _) in deleted) area};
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
