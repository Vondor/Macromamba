// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import 'product_answers.dart';
import 'store_helper.dart';

void main() {
  late Directory folder;
  late AppDatabase db;
  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-product');
    db = await openStore(folder);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  final values = Nutrients({
    Nutrient.calories: Amount.known(452),
    Nutrient.fat: Amount.known(0),
    Nutrient.fibre: Amount.atLeast(3),
  });

  test('a product is there after a restart, in its own table, with where it '
      'comes from and when', () async {
    final time = DateTime.utc(2026, 12, 31, 12);
    final kept = await ProductStore(
      db,
      now: () => time,
    ).keep(oatBarcode, 'Oat biscuits', values);
    await db.close();
    db = await openStore(folder);
    final read = (await ProductStore(db).readAll()).single;
    for (final it in [kept, read]) {
      expect(
        (it.source, it.key, it.barcode, it.name),
        ('product', 'product:$oatBarcode', oatBarcode, 'Oat biscuits'),
      );
      expect(Product.barcodeOf(it.key), oatBarcode);
      expect(it.per100Grams.isSameAs(values), isTrue);
      expect(it.per100Grams[Nutrient.fat], Amount.known(0));
      expect(it.per100Grams[Nutrient.salt], const Amount.unknown());
    }
    final row = (await db.select('SELECT * FROM product')).single;
    expect(row['source'], 'open_food_facts');
    expect(row['fetched_at'], time.millisecondsSinceEpoch);
    expect(await db.select('SELECT * FROM food'), isEmpty);
  });

  test('looked up again it has the new values and is still one', () async {
    final store = ProductStore(db);
    await store.keep(oatBarcode, 'Oat biscuits', values);
    await store.keep(
      oatBarcode,
      'Oat cookies',
      Nutrients({Nutrient.calories: Amount.known(460)}),
    );
    final read = (await store.readAll()).single;
    expect(read.name, 'Oat cookies');
    expect(read.per100Grams[Nutrient.calories], Amount.known(460));
    expect(read.per100Grams[Nutrient.fat], const Amount.unknown());
    await db.write((change) => change.delete(SyncedTable.product, read.key));
    expect(await store.readAll(), isEmpty);
  });
}
