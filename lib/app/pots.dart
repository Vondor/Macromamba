// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/pot_store.dart';
import '../data/store_exception.dart';
import '../domain/pot.dart';

/// The cooked pots, as all pages see them. The changes throw a
/// [StoreException] if they could not be stored; nothing has changed then.
class Pots extends ChangeNotifier {
  Pots(AppDatabase store, {DateTime Function() now = DateTime.now})
    : _store = PotStore(store, now: now);

  final PotStore _store;

  /// Called when something may have been added to a day or taken back from it.
  /// The change is over only when this is.
  Future<void> Function()? onEaten;
  var _all = const <Pot>[];
  final _recent = <String, String?>{};
  StoreProblem? _problem;
  var _isLoaded = false;
  var _isDisposed = false;
  var _asked = 0;

  /// Whether it is known which there are.
  bool get isLoaded => _isLoaded;

  /// Why they could not be read. Those from before are still there. [load]
  /// tries again.
  StoreProblem? get problem => _problem;

  /// The one cooked first in front, also those that are empty.
  List<Pot> get all => _all;

  /// Null for one that is not there any more.
  Pot? withId(String id) => _all.where((it) => it.id == id).firstOrNull;

  /// What is left in all of them.
  Portions get left => _all.fold(Portions.none, (sum, it) => sum + it.left);

  /// Whether somebody took something out of the pot, or counted it, since
  /// [forgetRecent]. It is not hidden at once then, even if it is empty now.
  bool isRecent(Pot pot) => _recent.containsKey(pot.id);

  /// What [undo] takes back on the page that shows all pots, or null.
  PotChange? recentOf(Pot pot) => switch (_recent[pot.id]) {
    final id? => pot.changes.where((it) => it.id == id).firstOrNull,
    null => null,
  };

  /// The page that shows them was left.
  void forgetRecent() => _recent.clear();

  Future<void> load() async {
    final asked = ++_asked;
    try {
      final read = await _store.readAll();
      if (asked != _asked) return;
      _all = read;
      _problem = null;
    } catch (error) {
      if (asked != _asked) return;
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    notifyListeners();
  }

  /// One pot with what was in it, also if nothing is left.
  Future<Pot> read(String id) => _store.read(id);

  Future<void> cook(NewPot pot) async {
    await _store.cook(pot);
    await load();
  }

  /// Takes [portions] out. [kind] says who had them.
  Future<void> take(Pot pot, PotChangeKind kind, Portions portions) =>
      _change(pot, () => _store.take(pot.id, kind, portions));

  Future<void> throwRest(Pot pot) =>
      _change(pot, () => _store.throwRest(pot.id));

  /// Somebody has counted that so many are there.
  Future<void> count(Pot pot, Portions counted) =>
      _change(pot, () => _store.count(pot.id, counted));

  Future<void> _change(Pot pot, Future<String?> Function() action) async {
    _recent[pot.id] = await action();
    await _reload();
  }

  Future<void> undo(Pot pot, PotChange change) async {
    await _store.undo(change.id);
    _recent[pot.id] = null;
    await _reload();
  }

  Future<void> _reload() => Future.wait([load(), ?onEaten?.call()]);

  /// Into the bin, where [bringBack] finds it.
  Future<void> delete(Pot pot) async {
    await _store.delete(pot.id);
    _recent.remove(pot.id);
    await load();
  }

  Future<void> bringBack(String id) async {
    await _store.bringBack(id);
    await load();
  }

  @override
  void notifyListeners() {
    // The store may answer after the page is gone.
    if (!_isDisposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
