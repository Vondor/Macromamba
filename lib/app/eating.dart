// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../data/app_database.dart';
import '../data/day_store.dart';
import '../data/food.dart';
import '../data/pot_store.dart';
import '../data/store_exception.dart';
import '../domain/pot.dart';
import 'pots.dart';
import 'today.dart';

/// What was just done to the day.
enum DayDeed { added, removed, takenBack, putBack }

/// The [deed] and what it was done with. [undo] takes it back, or is null if it
/// is one that took something back itself.
typedef DayNews = ({DayDeed deed, String name, Future<void> Function()? undo});

/// Writes what somebody ate and corrects it, and knows what they ate before.
/// The changes throw a [StoreException] if they could not be stored; nothing has
/// changed then. Each is over only when [today] shows it.
class Eating extends ChangeNotifier {
  Eating(AppDatabase store, {required this.today, required this.pots})
    : _store = DayStore(store);

  final DayStore _store;
  final Today today;
  final Pots pots;

  var _again = const <Eaten>[];
  StoreProblem? _problem;
  var _isLoaded = false;
  var _asked = 0;
  var _isDisposed = false;
  var _version = 0;
  DayNews? _news;

  /// Whether it is known what was eaten before, or that it can't be read.
  bool get isLoaded => _isLoaded;

  /// Goes up when a food or recipe is another one than before. What a page has
  /// taken from [again] is old then.
  int get version => _version;

  /// Why it could not be read what was eaten before. [load] tries again.
  StoreProblem? get problem => _problem;

  /// What was eaten before, each thing once and with its last amount, in the
  /// order in which somebody most likely eats it again. Without the dishes of
  /// which a pot has something left: there a portion has to be counted, and the
  /// pot offers it. Empty if it can't be read.
  List<Eaten> get again {
    if (_problem != null) return const [];
    final full = pots.all.where((it) => !it.isEmpty);
    final recipes = {for (final it in full) it.recipeId};
    final names = {for (final it in full) it.name};
    return [
      for (final it in _again)
        if (it.kind != DayEntryKind.recipe ||
            !switch (it.sourceKey) {
              final id? => recipes.contains(id),
              // Its recipe is not known any more.
              null => names.contains(it.name),
            })
          it,
    ];
  }

  /// The codes of the single foods that were eaten, in the same order.
  Iterable<String> get foodCodes => [
    for (final it in _again)
      if (it case Eaten(:final kind, :final sourceKey?) when kind.isFood)
        foodCode(kind.name, sourceKey),
  ];

  /// How much of the food with this [source] and [key] was eaten last, or null.
  Eaten? lastOf(String source, String key) => _again
      .where((it) => it.kind.name == source && it.sourceKey == key)
      .firstOrNull;

  /// What was done last, for the page of the day.
  DayNews? get news => _news;

  /// Somebody looks at the day anew. It is not told, or what is on the page
  /// would move.
  void forgetNews() => _news = null;

  /// A food or recipe was changed, deleted or brought back. Until it is read
  /// anew, nobody can log the values from before.
  Future<void> sourcesChanged() {
    _version++;
    _isLoaded = false;
    return load();
  }

  Future<void> load() async {
    final asked = ++_asked;
    try {
      final again = await _store.readAgain(dayTimeOf(today.now()).day);
      if (asked != _asked) return;
      _again = again;
      _problem = null;
    } catch (error) {
      if (asked != _asked) return;
      _problem = asStoreException(error).problem;
    }
    _isLoaded = true;
    if (!_isDisposed) notifyListeners();
  }

  /// Now, if [at] is null.
  Future<void> add(Eaten eaten, {DayTime? at}) async {
    final id = await _store.add(eaten, at ?? dayTimeOf(today.now()));
    _news = (
      deed: DayDeed.added,
      name: eaten.name,
      undo: () => _undo(DayDeed.takenBack, eaten.name, () async {
        await _store.takeBack(id);
        await _read();
      }),
    );
    await _read();
  }

  /// Takes [portions] out of [pot].
  Future<void> eatFrom(Pot pot, Portions portions) async {
    final id = await pots.take(pot, PotChangeKind.eaten, portions);
    // The way back is on the page of the day, not beside the pot.
    pots.forgetRecent();
    _news = (
      deed: DayDeed.added,
      name: pot.name,
      undo: () => _undo(DayDeed.takenBack, pot.name, () async {
        await pots.undoId(id!);
        pots.forgetRecent();
      }),
    );
    if (!_isDisposed) notifyListeners();
  }

  /// Whether a pot of the user still counts the portion of [entry].
  Future<bool> isFromPot(DayEntry entry) => _store.isFromPot(entry);

  Future<void> change(DayEntry entry, Eaten eaten, DayTime at) async {
    await _store.change(entry, eaten, at);
    _news = null;
    await _read(withPots: entry.potChangeId != null);
  }

  /// With [backInPot] the portion is in its pot again.
  Future<void> remove(DayEntry entry, {bool backInPot = false}) async {
    await _store.remove(entry, backInPot: backInPot);
    _news = (
      deed: DayDeed.removed,
      name: entry.name,
      undo: () => _undo(DayDeed.putBack, entry.name, () async {
        await _store.putBack(entry, backInPot: backInPot);
        await _read(withPots: backInPot);
      }),
    );
    await _read(withPots: backInPot);
  }

  Future<void> _undo(
    DayDeed deed,
    String name,
    Future<void> Function() action,
  ) async {
    await action();
    _news = (deed: deed, name: name, undo: null);
    if (!_isDisposed) notifyListeners();
  }

  Future<void> _read({bool withPots = false}) =>
      Future.wait([today.load(), load(), if (withPots) pots.load()]);

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
