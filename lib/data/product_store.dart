// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../domain/nutrition/nutrients.dart';
import 'app_database.dart';
import 'food.dart';
import 'nutrients.dart';
import 'tables.dart';

/// A packaged product that the user has compared with its package, a row of
/// `product` (docs/DATA_FORMAT.md). Its values come from Open Food Facts, which
/// has to be named wherever they are shown.
final class Product implements Food {
  Product._(
    this.barcode,
    this.name,
    this._nutrients, {
    required this.isPer100Millilitres,
  });

  /// As it is stored.
  final String barcode;
  final String name;
  final String _nutrients;

  @override
  final bool? isPer100Millilitres;

  static const sourceName = 'product';

  /// The id of its row.
  static String keyOf(String barcode) =>
      SyncedTable.product.naturalId({'barcode': barcode});

  /// The other way round.
  static String barcodeOf(String key) => key.split(':').last;

  /// The key that an ingredient made of it has in a file that has not the product
  /// itself, as all of the first two versions (docs/DATA_FORMAT.md).
  static String keyInFile(String key) => barcodeOf(key).padLeft(32, '0');

  /// Whether [key] is such a one. No barcode has more than 14 digits, and no
  /// random id begins with so many zeros.
  static bool isKeyInFile(String key) => _keyInFile.hasMatch(key);
  static final _keyInFile = RegExp(r'^0{18}\d{14}$');

  @override
  String get source => sourceName;

  @override
  String get key => keyOf(barcode);

  @override
  late final String code = foodCode(source, key);

  @override
  late final Nutrients per100Grams = decodeAmounts(_nutrients);
}

/// Reads and writes the products, which never mix with the basic foods or the
/// user's own (AGENTS.md hard rule 16). All throw a StoreException.
final class ProductStore {
  const ProductStore(this._store, {this._now = DateTime.now});

  final AppDatabase _store;
  final DateTime Function() _now;

  /// The word in the column `source`.
  static const openFoodFacts = 'open_food_facts';

  /// All, in no order.
  Future<List<Product>> readAll() async => [
    for (final row in await _store.select(
      'SELECT barcode, name, nutrients, values_per FROM product '
      'WHERE deleted_at IS NULL',
    ))
      Product._(
        row['barcode']! as String,
        row['name']! as String,
        row['nutrients']! as String,
        isPer100Millilitres: _perOf(row['values_per']),
      ),
  ];

  static bool? _perOf(Object? stored) =>
      readsPerMillilitres(stored, isFromPackage: true);

  /// Keeps what the user has said yes to. One that is there already gets the
  /// new values; meals keep the copy they have.
  Future<Product> keep(
    String barcode,
    String name,
    Nutrients per100Grams, {
    bool? isPer100Millilitres,
  }) => _store.write((change) async {
    final id = Product.keyOf(barcode);
    final columns = {
      'name': name,
      'source': openFoodFacts,
      'fetched_at': _now().millisecondsSinceEpoch,
      'nutrients': encodeAmounts(per100Grams),
      'values_per': storedPer(isPer100Millilitres, isFromPackage: true),
    };
    final isThere = (await change.select(
      'SELECT 1 FROM product WHERE id = ? AND deleted_at IS NULL',
      [id],
    )).isNotEmpty;
    if (isThere) {
      await change.update(SyncedTable.product, id, columns);
    } else {
      await change.insert(SyncedTable.product, {
        'barcode': barcode,
        ...columns,
      });
    }
    return Product._(
      barcode,
      name,
      columns['nutrients']! as String,
      isPer100Millilitres: isPer100Millilitres,
    );
  });

  /// Notes for what the values of [product] are, and nothing else.
  Future<Product> label(Product product, {required bool isPer100Millilitres}) =>
      _store.write((change) async {
        await change.update(SyncedTable.product, product.key, {
          'values_per': storedPer(isPer100Millilitres, isFromPackage: true),
        });
        return Product._(
          product.barcode,
          product.name,
          product._nutrients,
          isPer100Millilitres: isPer100Millilitres,
        );
      });
}
