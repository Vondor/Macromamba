// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/data_file.dart';
import 'package:macromamba/data/data_file_store.dart';
import 'package:macromamba/data/day_store.dart';
import 'package:macromamba/data/pot_store.dart';
import 'package:macromamba/data/recipe_store.dart';
import 'package:macromamba/domain/pot.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import 'cook_harness.dart';
import 'file_harness.dart';
import 'receive_harness.dart';
import 'send_harness.dart';

const _place = 'content://files/1';

DayTime _at(int day) => (day: '2026-12-$day', time: '18:30');

/// Somebody with a pot, of which one portion was eaten.
Future<void> _fill(CookingTester it) async {
  await it.fillScanned();
  await it.tester.runAsync(() async {
    final recipes = RecipeStore(it.store.real);
    final id = (await recipes.readAll()).single.id;
    final pots = PotStore(it.store.real, now: () => DateTime(2026, 12, 20));
    final pot = await pots.cook((
      recipeId: id,
      name: 'Trifle',
      meal: (await recipes.read(id)).meal,
      division: (portions: 10, mealsPerDay: 1),
      cookedOn: DateTime(2026, 12, 20),
    ));
    await pots.take(pot, PotChangeKind.eaten, Portions.one, at: _at(20));
  });
}

Future<Pot> _pot(CookingTester it) async =>
    (await PotStore(it.store.real).readAll()).single;

Future<void> _takeTwo(CookingTester it) => it.tester.runAsync(
  () async => PotStore(
    it.store.real,
  ).take((await _pot(it)).id, PotChangeKind.eaten, Portions.two, at: _at(21)),
);

/// The first portion was one and a half after all.
Future<void> _correct(CookingTester it) => it.tester.runAsync(() async {
  final days = DayStore(it.store.real);
  final entry = (await days.read(_at(20).day)).entries.single;
  await days.change(entry, entry.eaten.inPortions(1.5), entry.at);
});

Future<void> _remove(CookingTester it, int day) => it.tester.runAsync(() async {
  final days = DayStore(it.store.real);
  final entry = (await days.read(_at(day).day)).entries.single;
  await days.remove(entry, backInPot: true);
});

Future<Uint8List> _bytesOf(
  WidgetTester tester,
  List<Future<void> Function(CookingTester)> steps,
) => sentBy(tester, (it) async {
  for (final step in steps) {
    await step(it);
  }
}, isWhole: true);

void main() {
  setUpAll(loadFont);

  testWidgets('days and pots go to another phone, are named before and '
      'after, and are there at once', (tester) async {
    final files = PhoneFiles(tester);
    files.files[_place] = await _bytesOf(tester, [_fill, _takeTwo]);
    final app = CookingTester(tester)..now = () => DateTime(2026, 12, 21, 20);
    await app.start();
    await app.tapTab('More');
    await app.tapText('Save or get data');
    await app.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    expect(
      find.textContaining('1 cooked pot and 2 entries in “My day”'),
      findsOneWidget,
    );
    expect(find.textContaining('added to the days it belongs'), findsOne);
    expect(find.textContaining('If a cooked pot is on both phones'), findsOne);
    expect(find.textContaining('isn’t in the file'), findsNothing);
    await app.tapText('Add it');
    expect(
      find.textContaining('1 cooked pot and 2 entries in “My day”'),
      findsOneWidget,
    );
    await app.tapText('Show my recipes');
    await app.tapTab('My day');
    expect(find.textContaining('Trifle'), findsWidgets);
    expect(await tester.runAsync(() async => (await _pot(app)).left.number), 7);

    // Once more: nothing.
    final before = await everythingIn(app);
    await app.tapTab('More');
    await app.tapText('Save or get data');
    expect(find.text('Cooked ahead'), findsOneWidget);
    await app.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    await app.tapText('Add it');
    expect(find.text('Everything was already here'), findsOneWidget);
    expect(await everythingIn(app), before);
  });

  testWidgets('the page says what stayed as it was on this phone', (
    tester,
  ) async {
    final files = PhoneFiles(tester);
    final base = await _bytesOf(tester, [_fill]);
    Future<Uint8List> later(List<Future<void> Function(CookingTester)> steps) =>
        sentBy(tester, (it) async {
          await _get(it, base);
          for (final step in steps) {
            await step(it);
          }
        }, isWhole: true);

    final app = CookingTester(tester);
    await app.start();
    await _get(app, base);
    await _correct(app);
    await app.restart();
    await app.tapTab('More');
    await app.tapText('Save or get data');
    files.files[_place] = await later([_takeTwo]);
    await app.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    await app.tapText('Add it');
    expect(find.text('Done'), findsOneWidget);
    expect(
      find.textContaining('Portions taken from your cooked pots'),
      findsOneWidget,
    );
    expect(find.textContaining('are different in the file'), findsOneWidget);
    expect(find.textContaining('stays away'), findsNothing);
    expect(
      await tester.runAsync(() async => (await _pot(app)).left.number),
      6.5,
    );

    await _remove(app, 21);
    await app.systemBack();
    await app.tapAndWait(
      'Get data from a file',
      'Add it to what’s on this phone?',
    );
    await app.tapText('Add it');
    expect(find.text('Nothing was added'), findsOneWidget);
    expect(find.textContaining('stays away'), findsOneWidget);
    expect(find.textContaining('Portions taken from your'), findsNothing);
  });

  for (final brightness in Brightness.values) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name = '$language-${brightness.name}-${(text * 100).round()}';
        testWidgets('all pages fit 320 x 640, $name', (tester) async {
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final files = PhoneFiles(tester);
          final texts = lookupAppTexts(Locale(language));
          Future<void> check(String page) =>
              expectPageFits(tester, page, text: text);
          // The rows are built when they come near.
          Future<void> see(String text) async {
            final what = find.textContaining(text);
            for (var i = 0; i < 50 && what.evaluate().isEmpty; i++) {
              await tester.drag(
                find.byType(Scrollable).first,
                const Offset(0, -200),
              );
              await tester.pumpAndSettle();
            }
            expect(what, findsWidgets);
          }

          final base = await _bytesOf(tester, [_fill]);
          final more = await sentBy(tester, (it) async {
            await _get(it, base);
            await _takeTwo(it);
          }, isWhole: true);
          files.files[_place] = base;
          final app = CookingTester(tester);
          await app.start(size: smallScreen, text: text, language: language);
          await app.openFile(files, base, texts.addText);
          // Before "Add it" and without scrolling to the end of the list.
          expect(find.text(texts.wholeSavedFile), findsOneWidget);
          expect(find.textContaining(texts.entryCount(1)), findsWidgets);
          expect(find.text(texts.eatenGoesToDays), findsOneWidget);
          expect(find.text(texts.potsAreJoined), findsOneWidget);
          await check('01-opened');
          await app.systemBack();
          await app.tapText(texts.tabMore);
          await app.tapText(texts.saveOrGetData);
          await app.tapAndWait(texts.getFromFile, texts.addQuestion);
          expect(find.text(texts.eatenGoesToDays), findsOneWidget);
          expect(find.text(texts.potsAreJoined), findsOneWidget);
          await check('02-question');
          await app.tapText(texts.addIt);
          await check('03-added');
          await app.systemBack();
          expect(find.text(texts.entriesOfDays), findsOneWidget);
          await check('04-save');
          await app.tapAndWait(texts.saveTheFile, texts.fileSaved);
          await check('05-saved');
          await app.tapText(texts.ok);

          await _correct(app);
          await app.openFile(files, more, texts.addText);
          await see(texts.potGetsPortions);
          await check('06-opened-with-more');
          await app.systemBack();
          files.files[_place] = more;
          await app.tapText(texts.saveOrGetData);
          await app.tapAndWait(texts.getFromFile, texts.addQuestion);
          await app.tapText(texts.addIt);
          expect(find.text(texts.potsFilled), findsOneWidget);
          expect(find.text(texts.keptEaten), findsOneWidget);
          await check('07-joined');
          await app.systemBack();
          await _remove(app, 21);
          await tester.runAsync(
            () async => PotStore(app.store.real).delete((await _pot(app)).id),
          );
          await app.tapAndWait(texts.getFromFile, texts.addQuestion);
          await app.tapText(texts.addIt);
          expect(find.text(texts.removedStays), findsOneWidget);
          await check('08-removed');
          await app.systemBack();
          await app.openFile(files, more, texts.addText);
          await see(texts.staysRemoved);
          await check('09-opened-removed');
        });
      }
    }
  }
}

/// Adds a file to the store behind the pages.
Future<void> _get(CookingTester it, Uint8List bytes) => it.tester.runAsync(
  () => DataFileStore(it.store.real).add(decodeDataFile(bytes)),
);
