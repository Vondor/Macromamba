// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/app_store.dart';
import 'package:macromamba/data/basic_foods.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/device_id.dart';
import 'package:macromamba/data/folder_store.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/migrations.dart';
import 'package:macromamba/data/nutrients.dart';
import 'package:macromamba/data/open_meal.dart';
import 'package:macromamba/data/own_food_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/product_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/nutrient.dart';
import 'package:macromamba/domain/nutrition/nutrients.dart';
import 'package:macromamba/domain/often_used.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/platform/no_backup_folder.dart';
import 'package:macromamba/platform/user_files.dart' show composed;
import 'package:macromamba/screens/meal_pages.dart';
import 'package:macromamba/screens/recipes_page.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/thing.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:sqflite/sqflite.dart';

/// An app of its own that tries the basic foods, the search and the store on a
/// real Android, whose SQLite is not the one of the tests. It prints one line, which
/// tools/store-check.sh waits for. tools/build-store-check.sh builds it;
/// tools/check-apk.sh refuses an APK with [marker] in it. It destroys the data
/// it finds.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox());
  if (await leaveWrite(Directory(await getDatabasesPath()))) {
    // tools/store-check.sh now ends this activity and starts another one.
    debugPrint('$marker, in the middle of a write');
    return;
  }
  debugPrint(
    await storeCheck(show: runApp, frame: _frame).timeout(
      const Duration(seconds: 80),
      onTimeout: () => '$marker FAILED: not finished after 80 seconds',
    ),
  );
}

const marker = 'STORE CHECK';

/// The next frame. The app's part of it is done then, the drawing may not be.
Future<void> _frame([Duration pause = Duration.zero]) async {
  if (pause > Duration.zero) await Future<void>.delayed(pause);
  return WidgetsBinding.instance.endOfFrame;
}

/// The line to print. With [show] and [frame] the search page is typed into as
/// well; without them only the search itself is measured.
Future<String> storeCheck({
  FutureOr<void> Function(Widget page)? show,
  Frame? frame,
  Duration limit = answerLimit,
}) async {
  try {
    await checkLeftWrite(Directory(await getDatabasesPath()));
    final foodsReady = await _checkFoods();
    final (searchReady, search) = await inTime(() => _checkSearch(limit));
    final page = show == null || frame == null
        ? null
        : await inTime(() => checkSearchPage(show, frame, limit: limit));
    await _check();
    await _checkOtherConnection();
    final recipes = show == null || frame == null
        ? null
        : await _checkRecipes(show, frame);
    return '$marker OK, foods ready after ${foodsReady.inMilliseconds} ms, '
        'search ready after ${searchReady.inMilliseconds} ms more, '
        'slowest search ${search.inMilliseconds} ms'
        '${page == null ? '' : ', $page'}'
        '${recipes == null ? '' : ', $recipes'}';
  } catch (error) {
    // All data here are made up, so the cause may be shown.
    final cause = error is StoreException ? ' (${error.cause})' : '';
    final reason = '$error$cause'.replaceAll(RegExp(r'\s+'), ' ');
    return '$marker FAILED: $reason';
  }
}

File _leftNote(Directory databases) => File('${databases.path}/left/note');

Future<AppDatabase> _openLeft(Directory databases) {
  final folder = _leftNote(databases).parent;
  return AppDatabase.open(
    factory: databaseFactory,
    path: '${folder.path}/left.db',
    idFile: DeviceIdFile(folder),
  );
}

/// At the first start, begins a write that never ends, notes the process, and
/// returns true. The process goes on when Android ends the activity.
Future<bool> leaveWrite(Directory databases) async {
  final note = _leftNote(databases);
  if (await note.exists()) return false;
  await note.parent.create(recursive: true);
  final store = await _openLeft(databases);
  await store.writeSetting(SettingKey.language, 'de');
  final hasWritten = Completer<void>();
  unawaited(
    store.write((change) async {
      await change.insert(SyncedTable.recipe, {
        'kind': 'saved',
        'name': 'Half',
        'portions': 1.0,
      });
      hasWritten.complete();
      await Completer<void>().future;
    }),
  );
  await hasWritten.future;
  await note.writeAsString('$pid', flush: true);
  return true;
}

/// The next start in the same process finds the store free, with everything but
/// the unfinished write (DatabaseOfEngine.kt).
Future<void> checkLeftWrite(Directory databases) async {
  final note = _leftNote(databases);
  if (!await note.exists()) return;
  final first = await note.readAsString();
  _expect(first == '$pid', 'process $pid is not the one of the write, $first');
  final store = await _openLeft(databases);
  _expect(
    await store.readSetting(SettingKey.language) == 'de',
    'what was stored before the unfinished write is gone',
  );
  final recipes = await store.select('SELECT name FROM recipe');
  _expect(recipes.isEmpty, 'half a write is there: $recipes');
  await store.close();
}

/// Something took longer than it may.
class TooSlow extends StateError {
  TooSlow(super.message);
}

/// Measures up to three times and is content with the first round in which
/// everything was in time. The emulators of CI share their processor, and other
/// work on it can only make a round slower, never faster. What is slow by itself
/// is slow in every round. Only [TooSlow] is tried again: a wrong answer fails
/// at once. Every round that was too slow is printed.
Future<T> inTime<T>(Future<T> Function() measure) async {
  for (var round = 1; ; round++) {
    try {
      return await measure();
    } on TooSlow catch (error) {
      debugPrint('$marker, round $round was too slow: ${error.message}');
      if (round == 3) rethrow;
    }
  }
}

/// Opens the foods for the first time, as the app does, and looks some up. That
/// has to be done within 3 seconds (docs/BUILD_PLAN.md, step M2.5). Then reads
/// every value of every food.
Future<Duration> _checkFoods() async {
  final watch = Stopwatch()..start();
  final foods = await openBasicFoods();
  for (final (code, name, kcal, iron) in [
    ('E111100', 'Hühnerei roh', 135.0, null),
    ('Q120000', 'Olivenöl', 899.0, null),
    ('S713000', 'Kakaopulver stark entölt', null, 52.789),
  ]) {
    final food = foods[code];
    _expect(food?.nameIn('de') == name, '$code is ${food?.nameIn('de')}');
    for (final (nutrient, value) in [
      (Nutrient.calories, kcal),
      (Nutrient.iron, iron),
    ]) {
      final found = food!.per100Grams[nutrient];
      _expect(
        value == null || found == Amount.known(value),
        '$code: $found $nutrient, not $value',
      );
    }
  }
  final salt = foods['K430100']?.per100Grams[Nutrient.salt];
  _expect(salt == const Amount.unknown(), 'unknown salt is $salt');
  final ready = watch.elapsed;
  _expect(
    ready <= const Duration(seconds: 3),
    'the foods were ready after ${ready.inMilliseconds} ms, not within 3000',
  );

  _expect(foods.all.length == 7140, '${foods.all.length} foods');
  for (final food in foods.all) {
    food.per100Grams;
  }
  return ready;
}

/// How long an answer may take after a key (docs/BUILD_PLAN.md, step M2.6). The
/// unit tests allow more, because they run without optimisation.
const answerLimit = Duration(milliseconds: 100);

/// What is typed letter by letter, also with mistakes, and what has to be the
/// first food after the last letter.
const _typed = {
  'de': [('zwibel', 'G480100'), ('butter', 'Q611000')],
  'pl': [('cebula', 'G480100'), ('maslo', 'Q611000')],
  'en': [('onions', 'G480100'), ('chiken brest', 'V4A6100')],
};

/// Searches in all languages. Returns how long the first one took to get
/// ready, and the slowest search of all.
Future<(Duration, Duration)> _checkSearch(Duration limit) async {
  Duration? ready;
  var slowest = Duration.zero;
  for (final MapEntry(key: language, value: texts) in _typed.entries) {
    final opening = Stopwatch()..start();
    final foods = await openFoodCatalogue(language);
    ready ??= opening.elapsed;
    for (final (text, code) in texts) {
      for (var end = 1; end <= text.length; end++) {
        final typed = text.substring(0, end);
        final watch = Stopwatch()..start();
        final found = foods.find(typed);
        slowest = _slower(
          slowest,
          watch.elapsed,
          limit,
          'the search for "$typed"',
        );
        if (end == text.length) {
          _expect(
            found.foods.first.code == code,
            '"$typed" found ${found.foods.first.originalName}',
          );
        }
      }
    }
  }
  return (ready!, slowest);
}

/// Waits for a pause if there is one, then for the next frame.
typedef Frame = Future<void> Function([Duration pause]);

/// The time of one key, or the longest of each part.
final class KeyTimes {
  /// The search, up to the wish for a new frame.
  Duration search = Duration.zero;

  /// Building and laying out the page and handing it over to be drawn.
  Duration page = Duration.zero;

  /// Until the phone began with the frame. Nothing of the app runs then.
  Duration waiting = Duration.zero;

  /// What the drawing thread did, or null if it is not known: only for all
  /// keys together, and not in the unit tests.
  Duration? drawing;

  /// From the key until the drawing begins.
  Duration get undrawn => search + page + waiting;

  @override
  String toString() =>
      'search ${search.inMilliseconds} ms, '
      'build and layout ${page.inMilliseconds} ms, '
      'waiting ${waiting.inMilliseconds} ms'
      '${drawing == null ? '' : ', drawing ${drawing!.inMilliseconds} ms'}';
}

/// Types into the search page itself. The slowest key up to the drawing and
/// the typical drawing together have to stay within [limit]. A single slow
/// drawing is only printed, because it is chance on an emulator:
/// docs/FOOD_DATA.md, "How fast it is".
///
/// It begins when the keyboard is up, and types one key after the other: a
/// person can't type before either.
Future<String> checkSearchPage(
  FutureOr<void> Function(Widget page) show,
  Frame frame, {
  Duration limit = answerLimit,
}) async {
  final foods = await openFoodCatalogue('en');
  final drawn = <FrameTiming>[];
  void add(List<FrameTiming> timings) => drawn.addAll(timings);
  SchedulerBinding.instance.addTimingsCallback(add);
  try {
    return await _typeIntoPage(show, frame, limit, foods, drawn);
  } finally {
    SchedulerBinding.instance.removeTimingsCallback(add);
    // Gone, so that the next round begins with a new page.
    await show(const SizedBox());
  }
}

Future<String> _typeIntoPage(
  FutureOr<void> Function(Widget page) show,
  Frame frame,
  Duration limit,
  FoodCatalogue foods,
  List<FrameTiming> drawn,
) async {
  await show(
    _inApp(
      SearchPage(
        openFoods: (_) => foods,
        oftenUsed: starterFoods,
        onPick: (_, _) {},
      ),
    ),
  );
  EditableTextState? field;
  for (var i = 0; i < 20 && field == null; i++) {
    await frame();
    field = _find((state) => state is EditableTextState);
  }
  _expect(field != null, 'the search page has no field');
  await frame(const Duration(seconds: 2));
  // The engine reports what it has drawn up to a second later.
  await frame(const Duration(milliseconds: 1200));
  drawn.clear();

  KeyTimes? first;
  final slowest = KeyTimes();
  var undrawn = Duration.zero;
  var keys = 0;
  for (final text in ['butter', 'chiken brest']) {
    for (var end = 1; end <= text.length; end++) {
      final typed = text.substring(0, end);
      final key = await _pressKey(field!, typed, frame);
      first ??= key;
      // The first key counts as well.
      _expectInTime(
        key.undrawn <= limit,
        '"$typed" took ${key.undrawn.inMilliseconds} ms before drawing, not '
        '${limit.inMilliseconds} ($key)',
      );
      keys++;
      undrawn = _longer(undrawn, key.undrawn);
      slowest
        ..search = _longer(slowest.search, key.search)
        ..page = _longer(slowest.page, key.page)
        ..waiting = _longer(slowest.waiting, key.waiting);
      // As long as a fast typist takes, so that the drawing of this key is not
      // counted for the next one.
      await frame(const Duration(milliseconds: 150));
    }
  }
  await frame(const Duration(milliseconds: 1200));
  // The blinking cursor is drawn as well, but fast: only as many of the
  // slowest drawings count as there were keys.
  final drawings = [for (final timing in drawn) timing.rasterDuration]
    ..sort((a, b) => b.compareTo(a));
  var typical = Duration.zero;
  if (drawings.isNotEmpty) {
    slowest.drawing = drawings.first;
    typical = drawings[(drawings.length < keys ? drawings.length : keys) ~/ 2];
  }
  final all = undrawn + typical;
  _expectInTime(
    all <= limit,
    'a key took ${all.inMilliseconds} ms with a typical drawing of '
    '${typical.inMilliseconds} ms, not ${limit.inMilliseconds} ($slowest)',
  );
  return 'first key: $first; slowest of all keys: $slowest; '
      'slowest key with a typical drawing: ${all.inMilliseconds} ms';
}

Future<KeyTimes> _pressKey(
  EditableTextState field,
  String typed,
  Frame frame,
) async {
  final times = KeyTimes();
  final watch = Stopwatch()..start();
  field.userUpdateTextEditingValue(
    TextEditingValue(
      text: typed,
      selection: TextSelection.collapsed(offset: typed.length),
    ),
    SelectionChangedCause.keyboard,
  );
  times.search = watch.elapsed;
  Duration? begin;
  SchedulerBinding.instance
    ..scheduleFrameCallback((_) => begin = watch.elapsed)
    ..addPostFrameCallback((_) => times.page = watch.elapsed - begin!);
  await frame();
  times.waiting = begin! - times.search;
  return times;
}

Duration _longer(Duration a, Duration b) => a > b ? a : b;

Duration _slower(Duration slowest, Duration time, Duration limit, String what) {
  _expectInTime(
    time <= limit,
    '$what took ${time.inMilliseconds} ms, not ${limit.inMilliseconds}',
  );
  return time > slowest ? time : slowest;
}

/// How many recipes the list has to manage, and how long it may take to open
/// (docs/BUILD_PLAN.md, step M3.3).
const manyRecipes = 1000;
const openingLimit = Duration(seconds: 1);

/// The part of the app in a typical frame while the list scrolls. There are 60
/// frames in a second.
const frameLimit = Duration(milliseconds: 16);

/// In a file of its own, so that the other checks know what is in theirs.
Future<String> _checkRecipes(
  FutureOr<void> Function(Widget page) show,
  Frame frame,
) async {
  final folder = Directory('${await getDatabasesPath()}/many-recipes');
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  final path = '${folder.path}/recipes.db';
  Future<AppDatabase> open() => AppDatabase.open(
    factory: databaseFactory,
    path: path,
    idFile: DeviceIdFile(folder),
  );
  await (await open()).close();
  await fillWithRecipes(path);
  final store = await open();
  try {
    final list = await inTime(() => checkRecipesPage(store, show, frame));
    await putInFolders(store);
    final folders = await inTime(() => checkFolders(store, show, frame));
    return '$list, $folders, ${await inTime(() => checkLockedFile(store))}';
  } finally {
    await store.close();
  }
}

/// How long a file with a password may take to open (docs/BUILD_PLAN.md, step
/// M4.8).
const unlockingLimit = Duration(seconds: 3);

/// Two words as some keyboards write them, each accent a sign of its own, and
/// as Android has to put them together.
const typedApart = 'Zaz\u{307}o\u{301}\u{142}c\u{301} u\u{308}ber \u{1F40D}';
const typedTogether = 'Za\u{17C}\u{F3}\u{142}\u{107} \u{FC}ber \u{1F40D}';

/// Locks everything in [store] with a password and opens it again, with the
/// optimised code of a release on the processor of the phone.
Future<String> checkLockedFile(
  AppDatabase store, {
  Duration limit = unlockingLimit,
}) async {
  final password = await composed(typedApart);
  _expect(password == typedTogether, 'the password became "$password"');
  final file = await DataFileStore(store).readAll(today: DateTime(2024, 2, 29));
  final plain = encodeDataFile(file);
  final locking = Stopwatch()..start();
  final locked = await encodeLockedDataFile(file, password);
  locking.stop();
  final opening = Stopwatch()..start();
  final opened = await decodeLockedDataFile(locked, password);
  opening.stop();
  _expect(
    listEquals(encodeDataFile(opened), plain),
    'what came out of the file with a password is not what went in',
  );
  FileProblem? problem;
  try {
    await decodeLockedDataFile(locked, typedApart);
  } on DataFileException catch (error) {
    problem = error.problem;
  }
  _expect(problem == FileProblem.wrongPassword, 'a wrong password: $problem');
  final times =
      '${plain.length} bytes locked in ${locking.elapsedMilliseconds} ms '
      'and opened in ${opening.elapsedMilliseconds} ms';
  if (opening.elapsed > limit) throw TooSlow(times);
  return times;
}

/// Puts [manyRecipes] with 10 real foods each into the closed store at [path].
/// Written with SQL: through the store it would take minutes on an emulator.
Future<void> fillWithRecipes(String path) async {
  final foods = (await openBasicFoods()).all.toList();
  final db = await openDatabase(path, singleInstance: false);
  await db.transaction((txn) async {
    final batch = txn.batch();
    for (var i = 0; i < manyRecipes; i++) {
      final id = '$i'.padLeft(32, '0');
      final synced = {'changed_by': 'a' * 32, 'change_no': 1, 'changed_at': 0};
      batch.insert('recipe', {
        ...synced,
        'id': id,
        'kind': 'saved',
        'name': 'Recipe ${'$i'.padLeft(4, '0')}',
        'portions': 4.0,
        'edited_by': 'a' * 32,
        'edited_no': 1,
        'edited_at': 0,
      });
      for (var position = 0; position < 10; position++) {
        final food = foods[(i * 10 + position) % foods.length];
        batch.insert('recipe_ingredient', {
          ...synced,
          'id': '$i-$position'.padLeft(32, '0'),
          'recipe_id': id,
          'position': position,
          'food_source': 'basic',
          'food_key': food.code,
          'food_name': food.originalName,
          'nutrients': encodeAmounts(food.per100Grams),
          'amount': 100.0,
          'unit': 'g',
          'grams': 100.0,
        });
      }
    }
    await batch.commit(noResult: true);
  });
  await db.close();
}

/// Opens the list of recipes and scrolls it from the first to the last one.
Future<String> checkRecipesPage(
  AppDatabase store,
  FutureOr<void> Function(Widget page) show,
  Frame frame, {
  Duration opening = openingLimit,
  Duration scrolling = frameLimit,
}) async {
  final foods = await openFoodCatalogue('en');
  final watch = Stopwatch()..start();
  // The app reads the list at its start already. Here that counts as well.
  final pages = MealPages(store: store, openFoods: (_) => foods);
  try {
    await show(_inApp(RecipesPage(pages: pages)));
    while (!_texts().any((text) => text.endsWith(' kcal per portion'))) {
      _expect(
        watch.elapsed < const Duration(seconds: 20),
        'no calories in the list of recipes: ${_texts().take(20)}',
      );
      await frame();
    }
    final opened = watch.elapsed;
    _expect(_texts().contains('Recipe 0000'), 'the first recipe is not there');
    _expectInTime(
      opened <= opening,
      'the list of $manyRecipes recipes opened after ${opened.inMilliseconds} '
      'ms, not ${opening.inMilliseconds}',
    );

    final place = _find<ScrollableState>(
      (state) => state is ScrollableState && state.axisDirection.name == 'down',
    )!.position;
    final times = <Duration>[];
    // A quick finger: a third of a screen in every frame.
    while (place.pixels < place.maxScrollExtent) {
      var begin = Duration.zero;
      final frameWatch = Stopwatch()..start();
      place.jumpTo(
        (place.pixels + place.viewportDimension / 3).clamp(
          0,
          place.maxScrollExtent,
        ),
      );
      SchedulerBinding.instance
        ..scheduleFrameCallback((_) => begin = frameWatch.elapsed)
        ..addPostFrameCallback((_) => times.add(frameWatch.elapsed - begin));
      await frame();
    }
    _expect(_texts().contains('Recipe 0999'), 'the last recipe is not there');
    times.sort();
    final typical = times[times.length ~/ 2];
    _expectInTime(
      typical <= scrolling,
      'a typical frame of the scrolling list took ${typical.inMicroseconds} '
      'µs, not ${scrolling.inMicroseconds}',
    );
    return '$manyRecipes recipes opened after ${opened.inMilliseconds} ms, '
        'build and layout of ${times.length} frames while scrolling: typical '
        '${typical.inMilliseconds} ms, slowest ${times.last.inMilliseconds} ms';
  } finally {
    await show(const SizedBox());
    pages.dispose();
  }
}

/// How many folders the [manyRecipes] are put in.
const manyFolders = 50;

/// Puts as many recipes into each of [manyFolders], and none beside them.
Future<void> putInFolders(AppDatabase store) async {
  const each = manyRecipes ~/ manyFolders;
  for (var i = 0; i < manyFolders; i++) {
    await FolderStore(store).make(
      'Folder ${'$i'.padLeft(2, '0')}',
      recipes: [
        for (var k = 0; k < each; k++) '${i * each + k}'.padLeft(32, '0'),
      ],
    );
  }
}

/// Opens the page of the recipes when all of them are in folders.
Future<String> checkFolders(
  AppDatabase store,
  FutureOr<void> Function(Widget page) show,
  Frame frame, {
  Duration opening = openingLimit,
}) async {
  final foods = await openFoodCatalogue('en');
  final watch = Stopwatch()..start();
  final pages = MealPages(store: store, openFoods: (_) => foods);
  try {
    await show(_inApp(RecipesPage(pages: pages)));
    while (!_texts().contains('Folder 00')) {
      _expect(
        watch.elapsed < const Duration(seconds: 20),
        'no folder in the list of recipes: ${_texts().take(20)}',
      );
      await frame();
    }
    final opened = watch.elapsed;
    _expect(
      _texts().contains('${manyRecipes ~/ manyFolders} recipes'),
      'a folder does not say how many recipes are in it: ${_texts().take(20)}',
    );
    _expectInTime(
      opened <= opening,
      'the list of $manyFolders folders opened after '
      '${opened.inMilliseconds} ms, not ${opening.inMilliseconds}',
    );
    // The pages still read the pots and foods, and the store is closed next.
    for (var i = 0; i < 20; i++) {
      await frame();
    }
    return 'the same in $manyFolders folders after ${opened.inMilliseconds} ms';
  } finally {
    await show(const SizedBox());
    pages.dispose();
  }
}

Widget _inApp(Widget page) => MaterialApp(
  theme: appTheme(AppColors.light),
  locale: const Locale('en'),
  supportedLocales: AppTexts.supportedLocales,
  localizationsDelegates: const [
    AppTexts.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: page,
);

/// The state on the screen that [fits], or null.
T? _find<T extends State>(bool Function(State state) fits) {
  T? found;
  void look(Element element) {
    if (element is StatefulElement && fits(element.state)) {
      found = element.state as T;
    } else if (found == null) {
      element.visitChildren(look);
    }
  }

  WidgetsBinding.instance.rootElement!.visitChildren(look);
  return found;
}

/// All texts that are built, in and near the screen.
List<String> _texts() {
  final texts = <String>[];
  void look(Element element) {
    if (element.widget case final AppText text) {
      texts.add(text.text);
    } else {
      element.visitChildren(look);
    }
  }

  WidgetsBinding.instance.rootElement!.visitChildren(look);
  return texts;
}

/// Writes, changes and deletes a food of the user's own that is in a meal, as
/// the pages do.
Future<void> _checkOwnFoods(AppDatabase db) async {
  Nutrients values(double calories) =>
      Nutrients({Nutrient.calories: Amount.known(calories)});
  final foods = OwnFoodStore(db);
  final meals = OpenMealStore(db);
  final food = await foods.add('Example pasta', values(300));
  await meals.start((
    foodSource: food.source,
    foodKey: food.key,
    foodName: food.name,
    per100Grams: food.per100Grams,
    grams: 200,
  ));
  final users = await foods.usersOf(food);
  _expect(users.isInOpenMeal, 'nobody knows that the own food is in the meal');
  await foods.change(food, 'Example pasta, red', values(350));
  await foods.delete(food);
  _expect((await foods.readAll()).isEmpty, 'the own food was not deleted');
  final it = (await meals.read())!.ingredients.single;
  final calories = it.ingredient.per100Grams[Nutrient.calories];
  _expect(
    it.foodName == 'Example pasta, red' && calories == Amount.known(350),
    'the meal has ${it.foodName}, $calories',
  );
}

/// The recipe, its own food, a pot and what was eaten go through a file into
/// another store, once, and come out of it the same.
Future<void> _checkDataFile(AppDatabase db) async {
  final meal = (await OpenMealStore(db).read())!;
  await RecipeStore(db).save(meal.id, 'Example meal');
  await OwnFoodStore(db).add(
    'Example skyr',
    Nutrients({
      Nutrient.calories: Amount.known(62.7),
      Nutrient.fat: const Amount.traces(),
    }),
  );
  await ProductStore(db).keep(
    '2900000000018',
    'Example bar',
    Nutrients({Nutrient.calories: Amount.known(452)}),
    isPer100Millilitres: true,
  );
  final pots = PotStore(db);
  final pot = await pots.cook((
    recipeId: meal.id,
    name: 'Example meal',
    meal: meal,
    division: (portions: 4, mealsPerDay: 2),
    cookedOn: DateTime(2024, 2, 28),
  ));
  await pots.take(pot, PotChangeKind.eaten, Portions.one);
  await pots.count(pot, Portions.half);
  await FolderStore(db).make('Example folder', recipes: [meal.id]);
  final day = DateTime(2024, 2, 29);
  Future<String> content(AppDatabase store) async => String.fromCharCodes(
    encodeDataFile(await DataFileStore(store).readAll(today: day)),
  );
  final bytes = encodeDataFile(await DataFileStore(db).readAll(today: day));
  final file = decodeDataFile(bytes);
  final counts = (
    recipes: file.recipes.length,
    foods: file.foods.length,
    products: file.products.length,
    weights: file.weights.length,
    folders: file.folders.length,
    pots: file.pots.length,
    eaten: file.eaten.length,
  );
  const wanted = (
    recipes: 1,
    foods: 1,
    products: 1,
    weights: 0,
    folders: 1,
    pots: 1,
    eaten: 1,
  );
  _expect(counts == wanted, 'the file has $counts');
  _expect(file.recipes.single.folderId != null, 'the recipe is in no folder');

  final folder = Directory('${await getDatabasesPath()}/data-file');
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  final other = await AppDatabase.open(
    factory: databaseFactory,
    path: '${folder.path}/other.db',
    idFile: DeviceIdFile(folder),
  );
  const none = (
    recipes: 0,
    foods: 0,
    products: 0,
    weights: 0,
    folders: 0,
    pots: 0,
    eaten: 0,
  );
  try {
    for (final (store, expected) in [
      (db, none),
      (other, counts),
      (other, none),
    ]) {
      final added = (await DataFileStore(store).add(file)).added;
      _expect(added == expected, 'the file added $added, not $expected');
      _expect(
        await content(store) == String.fromCharCodes(bytes),
        'what came out of the file is not what went in',
      );
      final left = (await PotStore(store).readAll()).single.left;
      _expect(left == Portions.half, 'the pot has ${left.number} left');
    }
  } finally {
    await other.close();
  }
}

Future<void> _check() async {
  final path = '${await getDatabasesPath()}/macromamba.db';
  final idFile = DeviceIdFile(await noBackupFolder());
  Future<AppDatabase> reopen([
    List<Migration> more = const [],
    WhenLost whenLost = WhenLost.report,
  ]) => AppDatabase.open(
    factory: databaseFactory,
    path: path,
    idFile: idFile,
    migrations: [...migrations, ...more],
    whenLost: whenLost,
  );

  // As the app opens it, on a phone without data.
  var db = await openAppDatabase();
  final deviceId = db.deviceId;
  final written = await _writeAll(db);
  await _refusesImpossible(db);
  await _goesOnAfterFailure(db, written);
  await db.close();
  await _writeLocal(path, written);

  // openAppDatabase() keeps the store it has, so from here on without it.
  db = await reopen();
  _expect(db.deviceId == deviceId, 'the phone got a new id');
  await _compareAll(db, written);
  await _sharesAll(db);
  // What is known of each device stays, and is not one of the rows from above.
  final raw = await openDatabase(path, singleInstance: false);
  await raw.delete('sync_state', where: "area <> 'food'");
  await raw.close();
  await _compareAll(db, written);
  await db.close();

  await _expectProblem(
    StoreProblem.migrationFailed,
    () => reopen([
      (txn) async {
        await txn.execute('DROP TABLE day_entry');
        await txn.execute('no SQL');
      },
    ]),
  );
  db = await reopen();
  await _compareAll(db, written);
  await db.close();

  db = await reopen([
    (txn) async => txn.execute('CREATE TABLE made_up (id TEXT)'),
  ]);
  _expect(db.deviceId == deviceId, 'a migration gave the phone a new id');
  _expect(
    (await db.select('SELECT id FROM made_up')).isEmpty,
    'the migration did nothing',
  );
  await db.close();
  final copy = File('$path.v${migrations.length}.copy');
  _expect(await copy.exists(), 'no copy was made before the migration');

  // The file is now from a newer app, then damaged. Android deletes a damaged
  // file that is opened for writing.
  final file = File(path);
  await _staysAsItIs(file, StoreProblem.newerApp, reopen);
  final bytes = await copy.readAsBytes();
  bytes.fillRange(4096, bytes.length, 0x55);
  await file.writeAsBytes(bytes, flush: true);
  await _staysAsItIs(file, StoreProblem.damaged, reopen);

  // The ways on. What was there is set aside with a date.
  for (final (way, foods) in [
    (WhenLost.putCopyBack, 1),
    (WhenLost.startEmpty, 0),
  ]) {
    await file.writeAsBytes(bytes, flush: true);
    db = await reopen([], way);
    final found = await db.select('SELECT id FROM food');
    _expect(found.length == foods, '${way.name}: ${found.length} foods');
    if (way == WhenLost.startEmpty) {
      await _checkOwnFoods(db);
      await _checkDataFile(db);
    }
    await db.close();
  }
  final aside = [
    await for (final entry in file.parent.list())
      if (entry is File && entry.path.startsWith('$path.')) entry,
  ];
  // Android leaves a journal beside a closed database, and what is damaged is
  // set aside with its journal.
  final names = [for (final entry in aside) entry.path.substring(path.length)];
  final count = names.where((name) => !name.endsWith('-journal')).length;
  _expect(count == 3, '$count files are set aside, not 3: $names');
  for (final entry in aside) {
    final age = DateTime.now().difference(await entry.lastModified());
    _expect(age.abs() < const Duration(minutes: 5), 'a file has a wrong date');
  }
}

/// Another connection is in the middle of a write, as when the app is started
/// anew before its last engine is gone. On Android both share one thread: who
/// waits must let the other one finish (dontWaitInside() in
/// lib/data/exclusively.dart). Otherwise this takes more than two minutes.
Future<void> _checkOtherConnection() async {
  final folder = Directory('${await getDatabasesPath()}/other-connection');
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  final path = '${folder.path}/store.db';
  Future<AppDatabase> open() => AppDatabase.open(
    factory: databaseFactory,
    path: path,
    idFile: DeviceIdFile(folder),
  );
  final store = await open();
  final other = await openDatabase(path, singleInstance: false);
  for (final (what, action) in [
    ('reading', () => store.readSetting(SettingKey.language)),
    ('opening', () async => (await open()).close()),
  ]) {
    final hasBegun = Completer<void>();
    final writing = other.transaction((txn) async {
      await txn.insert('setting', {'name': what, 'value': '', 'set_at': 0});
      hasBegun.complete();
      await Future<void>.delayed(const Duration(seconds: 1));
    }, exclusive: true);
    await hasBegun.future;
    final watch = Stopwatch()..start();
    await action();
    _expect(
      watch.elapsed < const Duration(seconds: 15),
      '$what beside a write of one second took ${watch.elapsed}',
    );
    await writing;
  }
  final rows = await store.select('SELECT name FROM setting');
  _expect(rows.length == 2, 'the writes of the other connection: $rows');
  await other.close();
  await store.close();
}

/// A call that fails inside write() is undone alone. Android 7 and 8 would
/// undo the whole write if it were done in the usual way.
Future<void> _goesOnAfterFailure(AppDatabase db, _Written written) async {
  const day = {'valid_from': '2024-03-01', 'goal': 'none', 'is_own': 0};
  await db.write((change) async {
    final id = await change.insert(SyncedTable.target, day);
    await change.delete(SyncedTable.target, id);
  });
  await db.write((change) async {
    final id = written['device']!['id']! as String;
    await change.update(SyncedTable.device, id, {'name': 'before'});
    try {
      await change.insert(SyncedTable.target, {...day, 'is_own': 2});
      throw StateError('an impossible target was taken');
    } on DatabaseException {
      // As it should be.
    }
    await change.update(SyncedTable.device, id, {
      'name': written['device']!['name'],
    });
  });
  final rows = await db.select(
    "SELECT * FROM target WHERE id = 'target:2024-03-01' "
    'AND deleted_at IS NOT NULL',
  );
  _expect(rows.length == 1, 'a failed insert lost the row in the bin');
}

/// What own devices share is read and written back without loss, also a version
/// that is too long for Android to hand over at once.
Future<void> _sharesAll(AppDatabase db) => db.write((change) async {
  final data = await change.readShared();
  final (id, recipe) = data.all(SyncKind.recipe).single;
  final older = Version(
    (by: 'c' * 32, no: 1),
    at: 0,
    content: Content(
      const {'name': 'Long 🍲', 'portions': 4.0},
      parts: [
        for (var i = 0; i < 1500; i++) {'position': i, 'food_name': '🍲' * 500},
      ],
    ),
    passedAt: 0,
  );
  // Whoever has a version knows it, and still does when it is gone.
  final known = data.joinedWith(
    SharedData({
      SyncArea.kitchen: AreaData(knowledge: {older.id.by: older.id.no}),
    }),
  );
  final more = known.withThings({
    (SyncKind.recipe, id): recipe.changed(
      contents: {...recipe.contents, older.id: older},
    ),
  });
  await change.writeShared(more);
  _expect(await change.readShared() == more, 'the shared data have changed');
  await change.writeShared(known);
  _expect(await change.readShared() == known, 'a version did not go again');
});

/// The columns with their values, for each table.
typedef _Written = Map<String, Map<String, Object?>>;

final _nutrients = encodeNutrients({
  'NACL': const NutrientValue.exact(0),
  'PROT625': const NutrientValue.exact(0.7),
  'FE': NutrientValue.unknown,
  'VITD': NutrientValue.traces,
  'CHO': const NutrientValue.atLeast(3.2),
});

/// Writes a row with every column into every table that can be synced. Whole
/// numbers in decimal columns are handed over as such on purpose, and each of
/// "unknown", 0 and 0.7 is there.
Future<_Written> _writeAll(AppDatabase db) => db.write((change) async {
  final written = <String, Map<String, Object?>>{};
  Future<String> insert(SyncedTable table, Map<String, Object?> values) async {
    final id = await change.insert(table, values);
    written[table.sqlName] = {...values, 'id': id, 'deleted_at': null};
    return id;
  }

  await insert(SyncedTable.device, {'name': 'Test phone'});
  await insert(SyncedTable.food, {
    'name': 'Żółty ser, "mild" 🧀',
    'barcode': null,
    'copied_from_source': 'basic',
    'copied_from_key': 'X000000',
    'nutrients': _nutrients,
    'values_per': 'ml',
  });
  await insert(SyncedTable.product, {
    'barcode': '2900000000018',
    'name': 'Example bar',
    'source': 'example',
    'fetched_at': 0,
    'nutrients': _nutrients,
    'values_per': null,
  });
  await insert(SyncedTable.unitWeight, {
    'food_source': 'basic',
    'food_key': 'X000000',
    'unit': 'tablespoon',
    'grams': 12,
  });
  final folder = await insert(SyncedTable.folder, {'name': 'Zupy 🍲'});
  final recipe = await insert(SyncedTable.recipe, {
    'folder_id': folder,
    'folder_set_at': 1709247540000,
    'kind': 'saved',
    'origin_id': null,
    'name': 'Chili',
    'portions': 21,
    'meals_per_day': null,
    'finished_weight_g': null,
    'is_shared': 0,
    'begun_by': null,
    'begun_no': null,
    // The longest one, with four bytes for every two characters.
    'note': 'Żur\n${'🍲' * 4998}',
  });
  await insert(SyncedTable.recipeIngredient, {
    'recipe_id': recipe,
    'position': 0,
    'food_source': 'basic',
    'food_key': 'X000000',
    'food_name': 'Minced beef',
    'nutrients': _nutrients,
    'amount': 0,
    'unit': 'g',
    'grams': 0.7,
  });
  final pot = await insert(SyncedTable.pot, {
    'recipe_id': recipe,
    'name': 'Chili',
    'cooked_on': '2024-02-29',
    'portions': 21,
    'meals_per_day': 3,
    'finished_weight_g': 5200.5,
    'ingredients': '[]',
  });
  final correction = await insert(SyncedTable.potChange, {
    'pot_id': pot,
    'kind': 'corrected',
    'portions': -1,
    'day': '2024-02-29',
    'time': '23:59',
    'counted': 0,
    'counted_at': 1709247540000,
    'entry_id': null,
  });
  await insert(SyncedTable.dayEntry, {
    'day': '2024-02-29',
    'time': '00:00',
    'kind': 'pot',
    'source_key': pot,
    'pot_change_id': correction,
    'name': 'Chili',
    'amount': 0.7,
    'unit': 'portion',
    'grams': null,
    'nutrients': _nutrients,
    'whole_portions': 21,
    'whole_grams': null,
  });
  await insert(SyncedTable.target, {
    'valid_from': '2024-02-29',
    'goal': 'weight',
    'is_own': 1,
    'kcal_min': 0,
    'kcal_max': 1900,
    'protein_min_g': 0.7,
    'protein_max_g': null,
    'meal_kcal': null,
    'meal_protein_g': null,
  });
  await insert(SyncedTable.bodyData, {
    'age': 34,
    'sex': null,
    'height_cm': 168,
    'weight_kg': 70.7,
    'wanted_weight_kg': null,
    'slim_weight_kg': null,
    'activity': null,
    'training': null,
  });
  return written;
});

/// The tables that nothing in the app writes yet, and one more setting.
Future<void> _writeLocal(String path, _Written written) async {
  final rows = {
    'setting': {'name': 'view', 'value': 'simple', 'set_at': 0},
    'sync_state': {
      'device_id': 'a' * 32,
      'area': 'food',
      'change_no': 0,
      'last_success_at': null,
      'last_error': null,
    },
    'erased': {
      'id': 'b' * 32,
      'changed_by': 'a' * 32,
      'change_no': 1,
      'changed_at': 0,
      'deleted_at': 0,
      'table_name': 'food',
    },
    'version': {
      'table_name': 'food',
      'id': 'b' * 32,
      'part': 'content',
      'written_by': 'a' * 32,
      'written_no': 1,
      'written_at': 0,
      'is_in_row': 0,
      'content': null,
      'folder_id': null,
      'deleted_at': 0,
      'beaten_by': '[]',
      'passed_at': null,
      'is_erased': 1,
      'is_gone_with_pot': 0,
      'is_replaced': 0,
      'is_copy': 0,
      'knew': null,
    },
  };
  final db = await openDatabase(path, singleInstance: false);
  for (final MapEntry(key: table, value: row) in rows.entries) {
    await db.insert(table, row);
  }
  await db.close();
  written.addAll(rows);
}

/// Written by the store itself, and compared only for being there.
const _own = {...syncColumns, ...editColumns};

/// Tables with a row that the store writes when it is opened.
const _writtenAtOpening = {'own_device', 'clock'};

Future<void> _compareAll(AppDatabase db, _Written written) async {
  final tables = await db.select(
    "SELECT name FROM sqlite_master WHERE type = 'table' "
    "AND name NOT IN ('android_metadata', 'sqlite_sequence')",
  );
  for (final table in tables.map((row) => row['name']! as String)) {
    final expected = written[table];
    if (expected == null) {
      _expect(_writtenAtOpening.contains(table), 'no row for $table');
      _expect(
        (await db.select('SELECT * FROM $table')).length == 1,
        '$table has not one row',
      );
      continue;
    }
    final key = expected.containsKey('id') ? 'id' : expected.keys.first;
    final rows = await db.select('SELECT * FROM $table WHERE $key = ?', [
      expected[key],
    ]);
    _expect(rows.length == 1, '${rows.length} rows in $table');
    for (final MapEntry(key: column, :value) in rows.single.entries) {
      if (!expected.containsKey(column)) {
        _expect(_own.contains(column), '$table.$column was not written');
        _expect(value != null, '$table.$column is empty');
        continue;
      }
      final wanted = expected[column];
      final stored = decimalColumns.contains(column) && wanted is num
          ? wanted.toDouble()
          : wanted;
      _expect(
        value == stored && (value is double) == (stored is double),
        '$table.$column is $value, not $stored',
      );
    }
  }
}

/// Old versions of SQLite check a value before they convert it.
Future<void> _refusesImpossible(AppDatabase db) async {
  final target = {'goal': 'none', 'is_own': 0};
  for (final (table, values) in [
    (SyncedTable.recipe, {'kind': 'saved', 'portions': 0}),
    (SyncedTable.recipe, {'kind': 'other', 'portions': 1}),
    (SyncedTable.recipe, {'kind': 'saved', 'portions': 1, 'folder_id': 'x'}),
    (SyncedTable.bodyData, {'age': 151}),
    (SyncedTable.target, {...target, 'valid_from': '2026-02-30'}),
    (SyncedTable.target, {...target, 'valid_from': '2026-2-1'}),
  ]) {
    await _expectProblem(
      StoreProblem.other,
      () => db.write((change) => change.insert(table, values)),
      what: '${table.sqlName} $values',
    );
  }
}

Future<void> _staysAsItIs(
  File file,
  StoreProblem problem,
  Future<Object?> Function() open,
) async {
  final before = await file.readAsBytes();
  await _expectProblem(problem, open);
  final after = await file.readAsBytes();
  _expect(
    String.fromCharCodes(before) == String.fromCharCodes(after),
    'a file refused as ${problem.name} was changed',
  );
}

Future<void> _expectProblem(
  StoreProblem problem,
  Future<Object?> Function() action, {
  String what = 'opening',
}) async {
  try {
    await action();
  } on StoreException catch (error) {
    if (error.problem == problem) return;
    rethrow;
  }
  throw StateError('$what: ${problem.name} was expected, but it worked');
}

void _expectInTime(bool isTrue, String otherwise) {
  if (!isTrue) throw TooSlow(otherwise);
}

void _expect(bool isTrue, String otherwise) {
  if (!isTrue) throw StateError(otherwise);
}
