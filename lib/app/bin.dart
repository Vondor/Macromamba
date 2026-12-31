// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../data/app_database.dart';
import '../data/bin_store.dart';
import 'cooking.dart';
import 'own_foods.dart';
import 'pots.dart';
import 'recipes.dart';

/// The bin, for its page. All throw a StoreException; nothing has changed then.
final class Bin {
  Bin(
    AppDatabase store, {
    required this.cooking,
    required this.recipes,
    required this.ownFoods,
    required this.pots,
  }) : _store = BinStore(store);

  final BinStore _store;
  final Cooking cooking;
  final Recipes recipes;
  final OwnFoods ownFoods;
  final Pots pots;

  Future<List<BinThing>> read() => _store.readAll();

  /// It is then where it was before. An unfinished meal takes the place of the
  /// open one, which goes to the bin.
  Future<void> bringBack(BinThing thing) => switch (thing.kind) {
    BinKind.recipe => recipes.bringBack(thing.id),
    BinKind.meal => cooking.bringBack(thing.id),
    BinKind.food => ownFoods.bringBack(thing.id),
    BinKind.pot => pots.bringBack(thing.id),
    BinKind.folder => recipes.bringBackFolder(thing.id),
  };

  /// For good.
  Future<void> empty() async {
    await _store.empty();
    await cooking.binEmptied();
  }
}
