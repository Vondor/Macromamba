// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/food_uses.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/often_used.dart';

import 'store_helper.dart';

void main() {
  test('"often used" follows the ingredients in the store', () async {
    final folder = Directory.systemTemp.createTempSync('mm-food-uses');
    addTearDown(() => folder.deleteSync(recursive: true));
    final store = await openStore(folder);
    addTearDown(store.close);
    expect(await readFoodUses(store), isEmpty);

    /// Writes a recipe with these foods and returns the ids of its rows.
    Future<List<String>> cook(
      List<(String, String)> foods, {
      String kind = 'saved',
    }) => store.write((change) async {
      final recipe = await change.insert(SyncedTable.recipe, {
        ...sampleRows('')[SyncedTable.recipe]!,
        'kind': kind,
      });
      return [
        recipe,
        for (final (source, key) in foods)
          await change.insert(SyncedTable.recipeIngredient, {
            ...sampleRows(recipe)[SyncedTable.recipeIngredient]!,
            'food_source': source,
            'food_key': key,
          }),
      ];
    });

    const butter = ('basic', 'Q611000');
    const flour = ('basic', 'X000001');
    const leek = ('basic', 'X000002');
    await cook([butter, flour, ('own', 'X000009')]);
    // An unfinished meal counts.
    await cook([flour], kind: 'draft');
    // Not an older version, not what is in the bin.
    await cook([leek], kind: 'older');
    final [_, removed] = await cook([leek]);
    await store.write(
      (change) => change.delete(SyncedTable.recipeIngredient, removed),
    );
    final [deleted, _] = await cook([leek]);
    await store.write((change) => change.delete(SyncedTable.recipe, deleted));

    final uses = await readFoodUses(store);
    expect(
      {for (final use in uses) use.code: use.times},
      {'X000001': 2, 'Q611000': 1, 'own:X000009': 1},
    );
    expect(uses.every((use) => use.lastUsed > 0), isTrue);
    // The user's own foods count like all others.
    expect(oftenUsed(uses).take(4), [
      'X000001',
      'Q611000',
      'own:X000009',
      'G480100',
    ]);
  });
}
