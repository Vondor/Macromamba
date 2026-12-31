// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/kitchen_unit.dart';

import '../data/data_file_test.dart' show Phone;
import '../data/store_helper.dart';
import '../data/stored_rows.dart';
import 'cook_harness.dart';
import 'file_harness.dart';

export '../data/stored_rows.dart';

const place = 'content://messenger/1';

final today = DateTime(2026, 12, 31);

/// Everything in the store that a file could change, also what is in the bin.
Future<List<String>> everythingIn(CookingTester app) async =>
    (await app.tester.runAsync(() => stored(app.store.real)))!;

/// What the sender's phone makes, by the code that sends.
extension Sender on CookingTester {
  /// The bytes of the recipes with these [names], or of the [folder].
  Future<Uint8List> fileOf({List<String>? names, String? folder}) async =>
      (await tester.runAsync(() async {
        final data = DataFileStore(store.real);
        final picked = folder == null
            ? PickedRecipes({
                for (final it in await RecipeStore(store.real).readAll())
                  if (names!.contains(it.name)) it.id,
              })
            : PickedFolder(
                (await FolderStore(
                  store.real,
                ).readAll()).singleWhere((it) => it.name == folder).id,
              );
        return encodeDataFile(await data.readPicked(picked, today: today));
      }))!;

  /// All of it, as "Take your data with you" makes it.
  Future<Uint8List> wholeFile() async => (await tester.runAsync(
    () async =>
        encodeDataFile(await DataFileStore(store.real).readAll(today: today)),
  ))!;
}

/// The file of a phone that nobody sees, which [fill] has filled.
Future<Uint8List> sentBy(
  WidgetTester tester,
  Future<void> Function(CookingTester sender) fill, {
  List<String>? names,
  String? folder,
  bool isWhole = false,
}) async {
  final sender = CookingTester(tester);
  sender.store = TestStore(
    (await tester.runAsync(() => openStore(sender.folder)))!,
  );
  await fill(sender);
  return isWhole
      ? sender.wholeFile()
      : sender.fileOf(names: names, folder: folder);
}

extension Receiver on CookingTester {
  /// The chili of the approved picture. [hasForeign]: its beef is a food that no
  /// other phone knows.
  Future<Uint8List> chiliFile({bool hasForeign = false}) => sentBy(
    tester,
    (it) => it.cookChili(hasForeign: hasForeign),
    names: ['Chili con carne'],
  );

  Future<void> cookChili({bool hasForeign = false}) =>
      tester.runAsync(() async {
        final phone = Phone(folder, store.real);
        final foods = await kitchenFoods('en');
        final basics = foods.foods;
        final beef = !hasForeign
            ? null
            : await phone.foods.add(
                'Beef from the farm',
                basics['X000000']!.per100Grams,
              );
        _Part part(int i, double grams, [double? amount, KitchenUnit? unit]) =>
            (i: i, grams: grams, amount: amount, unit: unit);
        final file = DataFile(
          savedOn: DateTime.utc(2026, 12, 31),
          foods: const [],
          recipes: [
            FileRecipe(
              id: 'c' * 32,
              name: 'Chili con carne',
              portions: 4,
              ingredients: [
                if (beef != null)
                  FileIngredient(
                    source: 'own',
                    key: beef.id,
                    name: beef.name,
                    nutrients: encodeAmounts(beef.per100Grams),
                    grams: 500,
                  ),
                for (final it in [
                  if (beef == null) part(0, 500),
                  part(1, 255, 1, KitchenUnit.can),
                  part(2, 400, 1, KitchenUnit.can),
                  part(3, 160, 2, KitchenUnit.piece),
                  part(4, 20, 2, KitchenUnit.tablespoon),
                  part(5, 250),
                ])
                  FileIngredient(
                    source: 'basic',
                    key: 'X00000${it.i}',
                    name: foods.nameOf(basics['X00000${it.i}']!),
                    nutrients: encodeAmounts(
                      basics['X00000${it.i}']!.per100Grams,
                    ),
                    grams: it.grams,
                    amount: it.amount,
                    unit: it.unit,
                  ),
              ],
            ),
          ],
        );
        await phone.data.add(file);
      });

  Future<void> openFile(PhoneFiles files, Uint8List bytes, String next) async {
    await files.openWith(tester, place, bytes);
    await waitFor(find.text(next));
  }

  /// All texts that are built, from top to bottom.
  List<String> get texts => [
    for (final it in tester.widgetList<RichText>(find.byType(RichText)))
      it.text.toPlainText().replaceAll('\u00a0', ' '),
  ];

  /// The names of the recipes in the store.
  Future<List<String>> recipeNames() async => (await tester.runAsync(
    () async =>
        [for (final it in await RecipeStore(store.real).readAll()) it.name]
          ..sort(),
  ))!;
}

typedef _Part = ({int i, double grams, double? amount, KitchenUnit? unit});
