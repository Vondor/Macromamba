// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/everyday_names.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/kitchen_weights.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/screens/scan_pages.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store_helper.dart';
import '../domain/nutrition/example_foods.dart' as example;
import '../widgets/harness.dart';

/// The made-up foods of docs/BUILD_PLAN.md section 6 as the app's food list,
/// three foods with gaps and a wine. English, German and Polish names.
final _foods = <(String, String, String, Nutrients)>[
  ('Minced beef', 'Hackfleisch', 'Mięso mielone', example.beef),
  ('Kidney beans', 'Kidneybohnen', 'Fasola czerwona', example.beans),
  ('Tomatoes, tin', 'Tomaten, Dose', 'Pomidory z puszki', example.tomatoes),
  ('Onion', 'Zwiebel', 'Cebula', example.onion),
  ('Oil', 'Öl', 'Olej', example.oil),
  ('Rice, dry', 'Reis, trocken', 'Ryż, suchy', example.rice),
  (
    'Mystery jam',
    'Rätselmarmelade',
    'Dżem zagadka',
    Nutrients({Nutrient.fat: Amount.known(10)}),
  ),
  (
    'Mystery tea',
    'Rätseltee',
    'Herbata zagadka',
    Nutrients({
      Nutrient.calories: const Amount.traces(),
      Nutrient.protein: const Amount.traces(),
      Nutrient.fat: const Amount.traces(),
      Nutrient.carbohydrates: const Amount.traces(),
    }),
  ),
  (
    'Dry wine',
    'Trockener Wein',
    'Wytrawne wino',
    Nutrients({
      Nutrient.calories: Amount.known(64),
      Nutrient.protein: Amount.known(0.1),
      Nutrient.fat: Amount.known(0),
      Nutrient.carbohydrates: Amount.known(0.33),
      Nutrient.alcohol: Amount.known(8.68),
    }),
  ),
];

const _columns = [...example.columns, Nutrient.iron, Nutrient.alcohol];

/// [more] foods can be added, with their names. Nobody knows what a piece of
/// them weighs without [weights].
Future<FoodCatalogue> exampleFoods(
  String language, {
  Map<String, Nutrients> more = const {},
  KitchenWeights weights = KitchenWeights.none,
}) {
  final foods = [
    ..._foods,
    for (final MapEntry(key: name, value: nutrients) in more.entries)
      (name, name, name, nutrients),
  ];
  String value(Amount amount) => switch (amount) {
    KnownAmount(:final value) => '$value',
    AtLeastAmount(:final value) => '>=$value',
    TracesAmount() => 'tr',
    _ => '-',
  };
  const units = {
    NutrientUnit.kilocalorie: 'kcal',
    NutrientUnit.gram: 'g',
    NutrientUnit.milligram: 'mg',
    NutrientUnit.microgram: 'ug',
  };
  return FoodCatalogue.of(
    language,
    BasicFoods.parse(
      [
        'macromamba-foods\t1\t${foods.length}\tmade up',
        [
          'code',
          'name:de',
          'name:en',
          for (final it in _columns) '${it.code}[${units[it.unit]}]',
        ].join('\t'),
        for (final (i, (en, de, _, nutrients)) in foods.indexed)
          [
            _code(i),
            de,
            en,
            for (final it in _columns) value(nutrients[it]),
          ].join('\t'),
      ].join('\n'),
    ),
    EverydayNames.parse(
      [
        'macromamba-everyday-names\t1\t${foods.length}',
        'code\tde\ten\tpl',
        for (final (i, (en, de, pl, _)) in foods.indexed)
          '${_code(i)}\t$de\t$en\t$pl',
      ].join('\n'),
    ),
    kitchenWeights: weights,
  );
}

/// The same foods and butter, with weights that stay as they are here, whatever
/// the list of the app says. The jam and the tea have none.
Future<FoodCatalogue> kitchenFoods(String language) =>
    kitchenFoodsWith(language);

/// With other weights for the onion, as after a correction of our list.
Future<FoodCatalogue> kitchenFoodsWith(String language, {num onion = 80}) =>
    exampleFoods(
      language,
      more: {'Butter': butter},
      weights: KitchenWeights.parse(
        [
          'macromamba-kitchen-weights\t1\t5\tmade up',
          'code\tunit\tgrams\torigin',
          'X000001\tcan\t255\town',
          'X000003\tpiece\t$onion\town',
          'X000004\tteaspoon\t4.5\tfdc:1',
          'X000004\ttablespoon\t13.5\tfdc:1',
          'X000005\tcup\t200\tfdc:2',
          'X000009\ttablespoon\t14\tfdc:3',
          'X000009\tslice\t10\town',
          'X000009\tpack\t250\town',
        ].join('\n'),
      ),
    );

/// Foods whose list says more about them: which unit comes first, and what one
/// of it is.
Future<FoodCatalogue> notedFoods(String language) => exampleFoods(
  language,
  weights: KitchenWeights.parse(
    [
      'macromamba-kitchen-weights\t1\t3\tmade up',
      'code\tunit\tgrams\torigin\t-\t-\t-\t-\tnote',
      for (final (code, unit, grams, note) in const [
        ('X000000', 'piece', 125, 'shows: forOneBurger'),
        ('X000000', 'pack', 500, 'first'),
        ('X000003', 'piece', 1000, 'shows: whole, noPeel'),
        ('X000005', 'piece', 80, 'shows: likePita'),
        ('X000005', 'pack', 400, 'shows: largeLoaf'),
      ])
        '$code\t$unit\t$grams\town\t-\t-\t-\t-\t$note',
    ].join('\n'),
  ),
);

final butter = Nutrients({
  Nutrient.calories: Amount.known(741),
  Nutrient.protein: Amount.known(0.7),
  Nutrient.fat: Amount.known(82),
  Nutrient.carbohydrates: Amount.known(0.6),
});

String _code(int i) => 'X${'$i'.padLeft(6, '0')}';

/// The chili of section 6, in the order of its table.
const chili = {
  'Minced beef': 500,
  'Kidney beans': 255,
  'Tomatoes, tin': 400,
  'Onion': 160,
  'Oil': 20,
  'Rice, dry': 250,
};

/// The real store, whose changes can be made to fail or to take long.
class TestStore implements AppDatabase {
  TestStore(this.real);

  final AppDatabase real;
  var underWay = 0;

  /// How many changes were asked for.
  var writes = 0;

  /// How often something was read.
  var reads = 0;

  /// If set, a change fails at its very end, when all of it was written.
  StoreProblem? problem;

  /// How many changes still work before [problem] sets in.
  var problemAfter = 0;

  /// If set, nothing can be read.
  StoreProblem? readProblem;

  /// If set, only this table can't be read.
  String? unreadable;

  /// If set, the entries of this day are not in any format we know.
  String? brokenDay;

  /// If set, changes begin when this is completed.
  Completer<void>? slowly;

  Future<T> _watch<T>(Future<T> Function() action) async {
    underWay++;
    try {
      return await action();
    } finally {
      underWay--;
    }
  }

  @override
  Future<T> write<T>(Future<T> Function(Change change) action) async {
    writes++;
    await slowly?.future;
    return _watch(
      () => real.write((change) async {
        final result = await action(change);
        if (problem case final problem?) {
          if (problemAfter == 0) throw StoreException(problem);
          problemAfter--;
        }
        return result;
      }),
    );
  }

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) => _watch(() async {
    reads++;
    if (readProblem case final problem?) throw StoreException(problem);
    if (unreadable case final table? when sql.contains('FROM $table')) {
      throw const StoreException(StoreProblem.other);
    }
    final rows = await real.select(sql, arguments);
    final day = brokenDay;
    return day == null
        ? rows
        : [
            for (final row in rows)
              row['day'] == day
                  ? {...row, 'nutrients': '{"kcal":"many"}'}
                  : row,
          ];
  });

  @override
  Future<String?> readSetting(SettingKey key) =>
      _watch(() => real.readSetting(key));

  @override
  Future<void> writeSetting(SettingKey key, String value) =>
      _watch(() => real.writeSetting(key, value));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// The whole app with the real store in a real file, used by hand.
class CookingTester {
  CookingTester(this.tester)
    : folder = Directory.systemTemp.createTempSync('macromamba-cook') {
    addTearDown(() => folder.deleteSync(recursive: true));
    addTearDown(() => tester.runAsync(store.real.close));
  }

  final WidgetTester tester;
  final Directory folder;
  late TestStore store;

  /// For the camera, the list of products and the settings of the phone. A test
  /// that needs none of them has the real ones, which nothing asks.
  OpenScan openScan = ScanPages.new;

  /// The phone's clock.
  DateTime Function() now = DateTime.now;

  /// How often [tap] was used, to count how many taps something takes.
  var taps = 0;

  Future<void> start({
    OpenFoods openFoods = exampleFoods,
    Size size = pictureScreen,
    double text = 1,
    String language = 'en',
    void Function(TestStore store)? prepare,
  }) async {
    setScreen(tester, size: size, text: text);
    setPhoneLanguages(tester, [Locale(language)]);
    store = TestStore((await tester.runAsync(() => openStore(folder)))!);
    prepare?.call(store);
    await tester.pumpWidget(
      MacromambaApp(
        key: UniqueKey(),
        openFoods: openFoods,
        openScan: openScan,
        now: now,
        openStore: ({WhenLost whenLost = WhenLost.report}) async => store,
      ),
    );
    await finish();
  }

  /// The app is gone without a word, as when Android kills it, and opened anew.
  Future<void> restart({
    OpenFoods openFoods = exampleFoods,
    Size size = pictureScreen,
    double text = 1,
    String language = 'en',
    void Function(TestStore store)? prepare,
  }) async {
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(store.real.close);
    await start(
      openFoods: openFoods,
      size: size,
      text: text,
      language: language,
      prepare: prepare,
    );
  }

  /// Files are read and written outside the test's own clock, so both have to
  /// run in turn until nothing is under way.
  Future<void> finish() async {
    for (var i = 0; i < 2000 && (i < 3 || store.underWay > 0); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
    expect(store.underWay, 0);
    await tester.pumpAndSettle();
  }

  /// Not in haste: pages ignore the second of two quick taps.
  Future<void> tap(Finder what) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(what);
    await tester.pumpAndSettle();
    await tester.tap(what);
    taps++;
    await finish();
  }

  Future<void> tapText(String text) => tap(find.text(text));

  /// The tab with this [name], which stands on one line.
  Future<void> tapTab(String name) =>
      tap(find.text(name.replaceAll(' ', '\u00a0')).last);

  /// [first], and 200 ms after it was done [second], which came under the
  /// finger only then.
  Future<void> tapTwice(Finder first, Finder second) async {
    await tester.pump(const Duration(milliseconds: 500));
    await tester.ensureVisible(first);
    await tester.pumpAndSettle();
    await tester.tap(first);
    for (var i = 0; i < 2000 && (i < 10 || store.underWay > 0); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(second);
    await finish();
  }

  Future<void> tapLabel(String label) => tap(find.bySemanticsLabel(label));

  /// Types into the only field of the page in front, or the one [named].
  Future<void> type(String text, {Finder? into}) async {
    await tester.enterText(into ?? find.byType(TextField), text);
    await finish();
  }

  /// The key at the lower right of the keyboard.
  Future<void> enter() async {
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await finish();
  }

  Future<void> systemBack() async {
    await tester.binding.handlePopRoute();
    await finish();
  }

  /// From an open search page to the one for the amount.
  Future<void> choose(String food) async {
    await type(food);
    // The first one is what was typed.
    await tap(find.text(food).last);
  }

  /// From an open search page to the meal, weighed.
  Future<void> pick(String food, num grams) async {
    await choose(food);
    // A food with kitchen weights may open with something else.
    if (find.text('Grams').evaluate().isNotEmpty) await tapText('Grams');
    await type('$grams');
    await tapText('Put it in the pot');
  }

  Future<void> cook(Map<String, num> foods) async {
    var isFirst = true;
    for (final MapEntry(key: food, value: grams) in foods.entries) {
      if (isFirst) {
        await tapLabel('Search for a food');
      } else {
        await tapText('Add a food');
      }
      isFirst = false;
      await pick(food, grams);
    }
  }

  Future<void> setPortions(int portions) async {
    await type('$portions', into: find.byType(TextField));
  }

  /// What is stored, apart from the app: food, grams and whether in the bin.
  Future<List<String>> stored() async => (await tester.runAsync(() async {
    final rows = await store.real.select('''
SELECT i.food_name, i.grams, i.deleted_at IS NOT NULL AS is_out,
    r.deleted_at IS NOT NULL AS is_away, r.portions
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  ORDER BY r.change_no, i.position''');
    return [
      for (final row in rows)
        if (row['is_away'] == 0)
          '${row['food_name']} ${(row['grams']! as num).round()}'
              '${row['is_out'] == 1 ? ' out' : ''}',
    ];
  }))!;

  /// Every ingredient in use as it was entered: of the unfinished meal, of all
  /// recipes and of their copies.
  Future<List<String>> storedAmounts() async => (await tester.runAsync(
    () async => [
      for (final row in await store.real.select('''
SELECT i.food_name, i.amount, i.unit, i.grams
  FROM recipe_ingredient i JOIN recipe r ON r.id = i.recipe_id
  WHERE i.deleted_at IS NULL AND r.deleted_at IS NULL
  ORDER BY r.change_no, r.id, i.position'''))
        '${row['food_name']}: ${row['amount']} ${row['unit']} = '
            '${row['grams']} g',
    ],
  ))!;

  Future<List<num>> storedPortions() async => (await tester.runAsync(
    () async => [
      for (final row in await store.real.select(
        "SELECT portions FROM recipe WHERE kind = 'draft' AND deleted_at IS NULL",
      ))
        row['portions']! as num,
    ],
  ))!;
}
