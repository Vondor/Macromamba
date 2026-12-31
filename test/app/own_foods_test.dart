// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/own_foods.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';

import '../data/store_helper.dart';

/// The user's own foods together with the real foods of the app.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Map<String, FoodCatalogue> basic;
  late Directory folder;
  late AppDatabase db;
  late OwnFoods foods;

  setUpAll(() async {
    basic = {
      for (final language in ['de', 'en', 'pl'])
        language: await openFoodCatalogue(language),
    };
  });
  setUp(() async {
    folder = Directory.systemTemp.createTempSync('mm-own');
    db = await openStore(folder);
    foods = OwnFoods(db);
    await foods.load();
  });
  tearDown(() async {
    foods.dispose();
    await db.close();
    folder.deleteSync(recursive: true);
  });

  final values = Nutrients({Nutrient.calories: Amount.known(300)});
  List<String> find(String typed, {String language = 'en'}) => [
    for (final food in foods.findAmongAll(basic[language]!, typed).foods)
      switch (food) {
        OwnFood(:final name) => '* $name',
        BasicFood() => basic[language]!.nameOf(food),
        _ => '?',
      },
  ];

  test('a scanned product is found by its barcode and its name until an own '
      'food takes its place', () async {
    ListedProduct listed(String barcode) => ListedProduct(
      barcode: barcode,
      name: 'Oat biscuits',
      quantity: null,
      per100Grams: values,
    );
    expect(foods.withBarcode('2900000000018'), isNull);
    var changes = 0;
    foods.addListener(() => changes++);
    final kept = await foods.keepProduct(
      listed('2900000000018'),
      'Oat biscuits',
    );
    expect(changes, 1);
    for (var i = 0; i < 2; i++) {
      expect(foods.withBarcode('2900000000018')?.code, kept.code);
      expect(foods.anyWithCode(kept.code)?.code, kept.code);
      expect(foods.withCode(kept.code), isNull);
      expect(foods.products.map((it) => it.name), ['Oat biscuits']);
      expect(foods.findProducts('bisc'), hasLength(1));
      expect(foods.count, 0);
      final found = foods.findAmongAll(basic['en']!, 'oat biscuits').foods;
      expect(found.first.code, kept.code);
      // The same after it was read again.
      await foods.load();
    }

    final own = await foods.add(
      'My biscuits',
      values,
      copyOf: kept,
      barcode: '2900000000018',
    );
    expect(own.copiedFromSource, 'product');
    expect(foods.withBarcode('2900000000018'), same(own));
    expect(foods.products, isEmpty);
    expect(foods.anyWithCode(kept.code), isNull);
    final changed = await foods.change(own, 'Biscuits, mine', values);
    expect(foods.withBarcode('2900000000018'), same(changed));
    await foods.delete(changed);
    expect(foods.withBarcode('2900000000018')?.code, kept.code);
  });

  test('without any the search is that of the basic foods', () {
    for (final typed in ['butter', 'chese', 'grandma’s jam', '']) {
      final all = foods.findAmongAll(basic['en']!, typed);
      final alone = basic['en']!.find(typed);
      expect(all.foods, alone.foods);
      expect((all.total, all.isGuess), (alone.total, alone.isGuess));
    }
  });

  test('own ones come first where both fit equally well', () async {
    await foods.add('Butter', values);
    await foods.add('Butter biscuits, example brand', values);
    await foods.add('Peanut butter', values);
    await foods.add('Protein pasta', values);
    expect(find('butter').take(2), ['* Butter', 'Butter']);
    // A worse fit does not push a better one down.
    expect(
      find('butter').indexOf('* Peanut butter'),
      greaterThan(find('butter').indexOf('Butter')),
    );
    expect(find('protein pasta').first, '* Protein pasta');
    expect(find('prot').first, '* Protein pasta');
    // In all languages, by the name it was given.
    expect(find('protein pasta', language: 'pl').first, '* Protein pasta');
    final all = foods.findAmongAll(basic['en']!, 'butter');
    expect(all.foods.length, 20);
    expect(all.total, basic['en']!.find('butter').total + 3);
    expect(all.foods.toSet().length, 20);
  });

  test('a guess gives way to what was really found', () async {
    await foods.add('Zwackelmann bar', values);
    // One letter wrong, and nothing else is near.
    expect(find('zwackelman bar'), ['* Zwackelmann bar']);
    expect(find('zwackelmenn'), contains('* Zwackelmann bar'));
    expect(find('butter'), isNot(contains('* Zwackelmann bar')));
  });

  test('changes are in the next search, deleted ones are not', () async {
    final food = await foods.add('Zwackelmann', values);
    expect(find('zwackelmann'), ['* Zwackelmann']);
    final changed = await foods.change(food, 'Quillbert', values);
    expect(find('zwackelmann'), isEmpty);
    expect(find('quillbert'), ['* Quillbert']);
    await foods.delete(changed);
    expect(find('quillbert'), isEmpty);
    await foods.restore(changed);
    expect(find('quillbert'), ['* Quillbert']);
  });

  test('a taken name is noticed however it is written', () async {
    final food = await foods.add('Crème Example', values);
    expect(foods.hasName('creme EXAMPLE'), isTrue);
    expect(foods.hasName('Creme'), isFalse);
    expect(foods.hasName('Crème Example', except: food), isFalse);
    // It is allowed all the same.
    await foods.add('Crème Example', values);
    expect(foods.find('creme'), hasLength(2));
    expect(foods.hasName('Crème Example', except: food), isTrue);
  });

  test('1,000 own foods: every letter is answered in time', () async {
    final names = [
      for (final (i, food) in basic['en']!.foods.all.indexed)
        if (i % 7 == 0) '${basic['en']!.nameOf(food)}, brand ${i % 90}',
    ].take(1000).toList();
    expect(names, hasLength(1000));
    // Not one after the other, which would wait for the disk 1,000 times.
    await db.write((change) async {
      for (final name in names) {
        await change.insert(SyncedTable.food, {
          'name': name,
          'nutrients': '{"ENERCC":300}',
        });
      }
    });
    await foods.load();
    expect(foods.count, 1000);
    var slowest = Duration.zero;
    var first = Duration.zero;
    var worst = '';
    for (final typed in ['chicken breast brand', 'chese', 'milk 3', 'xqzj']) {
      for (var i = 1; i <= typed.length; i++) {
        final text = typed.substring(0, i);
        final watch = Stopwatch()..start();
        foods.findAmongAll(basic['en']!, text);
        watch.stop();
        if (first == Duration.zero) {
          first = watch.elapsed;
        } else if (watch.elapsed > slowest) {
          slowest = watch.elapsed;
          worst = text;
        }
      }
    }
    // ignore: avoid_print
    print(
      '1,000 own foods: first letter ${first.inMilliseconds} ms, slowest '
      'later one ${slowest.inMilliseconds} ms ("$worst")',
    );
    // As in food_search_test.dart: without optimisation, on a shared machine.
    expect(slowest.inMilliseconds, lessThan(500));
    expect(first.inMilliseconds, lessThan(1000));
  });
}
