// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app.dart';
import 'package:macromamba/app/gym_view.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/app/settings.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/database_file.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/screens/settings_page.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_tabs.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';

void main() {
  setUpAll(loadFont);

  Future<void> start(WidgetTester tester, FakeStore store) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MacromambaApp(
        openFoods: noFoods,
        openStore: ({WhenLost whenLost = WhenLost.report}) async => store,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  Brightness look(WidgetTester tester) =>
      Theme.of(tester.element(find.byType(Scaffold).last)).brightness;

  testWidgets('the language changes at once', (tester) async {
    setPhoneLanguages(tester, [const Locale('en', 'US')]);
    final store = FakeStore();
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Language');

    await tap(tester, 'Polski');
    expect(find.text('Język'), findsOneWidget);
    expect(store.settings[SettingKey.language], 'pl');

    await tap(tester, 'Deutsch');
    expect(find.text('Sprache'), findsOneWidget);
    expect(find.text('Wie auf dem Handy'), findsOneWidget);
    expect(store.settings[SettingKey.language], 'de');

    // The page below has it too.
    await tester.tap(find.bySemanticsLabel('Zurück'));
    await tester.pumpAndSettle();
    expect(find.text('Einstellungen'), findsOneWidget);
    expect(find.text('Deutsch'), findsOneWidget);
  });

  testWidgets('US units have to be chosen, whatever the phone speaks', (
    tester,
  ) async {
    setPhoneLanguages(tester, [const Locale('en', 'US')]);
    final store = FakeStore();
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    expect(find.text('Metric'), findsOneWidget);
    await tap(tester, 'Units');

    await tap(tester, 'US units');
    expect(store.settings[SettingKey.units], 'us');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('US units'), findsOneWidget);

    // A later version may know more of them.
    store.settings[SettingKey.units] = 'other';
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    expect(find.text('Metric'), findsOneWidget);
  });

  testWidgets('the look changes at once', (tester) async {
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final store = FakeStore();
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Look');
    expect(look(tester), Brightness.light);

    await tester.tap(find.text('Dark'));
    // One frame, no slow change.
    await tester.pump();
    expect(look(tester), Brightness.dark);
    expect(store.settings[SettingKey.look], 'dark');

    await tap(tester, 'Same as the phone');
    expect(look(tester), Brightness.light);
    expect(store.settings[SettingKey.look], 'phone');
  });

  for (final (phone, title) in [
    ([const Locale('fr', 'FR')], 'What are you cooking?'),
    ([const Locale('de', 'AT')], 'Was kochst du?'),
    ([const Locale('pl')], 'Co gotujesz?'),
    // The second language of the phone is better than one never chosen.
    ([const Locale('fr'), const Locale('pl')], 'Co gotujesz?'),
  ]) {
    testWidgets('same as a phone in $phone: $title', (tester) async {
      setPhoneLanguages(tester, phone);
      await start(tester, FakeStore());
      expect(find.text(title), findsOneWidget);
    });
  }

  testWidgets('a value from another version counts as none', (tester) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    final store = FakeStore()
      ..settings[SettingKey.language] = 'fr'
      ..settings[SettingKey.look] = 'pink';
    await start(tester, store);
    expect(find.text('What are you cooking?'), findsOneWidget);
  });

  test(
    'the bar counts without a choice, or with one from another version',
    () async {
      for (final (stored, chart) in [
        (null, MealChart.bar),
        ('', MealChart.bar),
        ('pie', MealChart.bar),
        ('bar', MealChart.bar),
        ('plate', MealChart.plate),
        ('bowl', MealChart.bowl),
        ('snake', MealChart.snake),
      ]) {
        final store = FakeStore();
        if (stored != null) store.settings[SettingKey.chart] = stored;
        final settings = AppSettings();
        addTearDown(settings.dispose);
        await settings.load(store);
        expect(settings.chart, chart, reason: '$stored');
      }
    },
  );

  AppTabs tabs(WidgetTester tester) => tester.widget(find.byType(AppTabs));

  testWidgets('the app opens with the chosen tab, from the next start', (
    tester,
  ) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    final store = FakeStore();
    await start(tester, store);
    expect(tabs(tester).selected, 0);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'App opens with');
    await tap(tester, 'Recipes');
    expect(store.settings[SettingKey.start], 'recipes');
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.bySemanticsLabel('Back'));
      await tester.pumpAndSettle();
    }
    // Nothing jumps now, and the way back is still the old one.
    expect(tabs(tester).selected, 3);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tabs(tester).selected, 0);

    await start(tester, store);
    expect(tabs(tester).selected, 1);
  });

  for (final (stored, index) in [
    (null, 0),
    ('', 0),
    ('more', 0),
    ('cook', 0),
    ('recipes', 1),
    ('day', 2),
  ]) {
    testWidgets('opens with tab $index if "$stored" is stored, and the way '
        'back leads there', (tester) async {
      setPhoneLanguages(tester, [const Locale('en')]);
      final store = FakeStore();
      if (stored != null) store.settings[SettingKey.start] = stored;
      await start(tester, store);
      expect(tabs(tester).selected, index);
      // Android closes the app from here.
      expect(
        tester
            .widgetList<PopScope>(
              find.byWidgetPredicate((widget) => widget is PopScope),
            )
            .every((scope) => scope.canPop),
        isTrue,
      );
      await tap(tester, 'More');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tabs(tester).selected, index);
    });
  }

  testWidgets('a start tab that cannot be saved has to be chosen again', (
    tester,
  ) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    final store = FakeStore()..problem = StoreProblem.other;
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'App opens with');
    await tap(tester, 'Recipes');
    expect(find.textContaining('Please choose it again'), findsOneWidget);
    expect(find.textContaining('only counts until'), findsNothing);
  });

  testWidgets('a choice that cannot be saved counts, and the user is told', (
    tester,
  ) async {
    final store = FakeStore()..problem = StoreProblem.diskFull;
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Language');
    await tester.tap(find.text('Deutsch'));
    await tester.pumpAndSettle();
    expect(find.text('Sprache'), findsOneWidget);
    expect(find.textContaining('Dein Handy ist voll'), findsOneWidget);
  });

  testWidgets('the switch for the gym view is off, is stored, and says so if '
      'it cannot be saved', (tester) async {
    final store = FakeStore();
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    bool isOn() =>
        GymView.of(tester.element(find.text('I train and count exactly')));
    expect(isOn(), isFalse);
    expect(store.settings, isEmpty);
    await tap(tester, 'I train and count exactly');
    expect(isOn(), isTrue);
    expect(store.settings, {SettingKey.view: 'gym'});
    await tap(tester, 'I train and count exactly');
    expect(isOn(), isFalse);
    expect(store.settings, {SettingKey.view: 'simple'});
    store.problem = StoreProblem.diskFull;
    await tap(tester, 'I train and count exactly');
    expect(isOn(), isTrue);
    expect(find.textContaining('Your phone is full'), findsOneWidget);
  });

  testWidgets('the message goes away after a choice that is saved', (
    tester,
  ) async {
    final store = FakeStore()..problem = StoreProblem.other;
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Look');
    await tap(tester, 'Dark');
    expect(find.textContaining('We couldn’t save that'), findsOneWidget);
    store.problem = null;
    await tap(tester, 'Light');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the message stays while another setting is not saved', (
    tester,
  ) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    final store = FakeStore()..problem = StoreProblem.other;
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Look');
    await tap(tester, 'Dark');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    store.problem = null;
    await tap(tester, 'Language');
    await tap(tester, 'English');
    expect(store.settings, {SettingKey.language: 'en'});
    expect(find.textContaining('We couldn’t save that'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    await tap(tester, 'Look');
    await tap(tester, 'Dark');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a new message replaces the old one and goes after 8 seconds', (
    tester,
  ) async {
    await tester.pumpWidget(inApp(const AppPage(children: [])));
    final messenger = tester.state<ScaffoldMessengerState>(
      find.byType(ScaffoldMessenger),
    );
    for (final text in ['First', 'Second']) {
      showNotice(messenger, (_) => text);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget);
    }
    expect(find.text('First'), findsNothing);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(find.text('Second'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('the message follows the look and the language', (tester) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    final store = FakeStore()..problem = StoreProblem.other;
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Look');
    await tap(tester, 'Same as the phone');

    void isReadable(String text) {
      final pair = colorPairs(tester).entries
          .singleWhere((pair) => pair.value.startsWith(text))
          .key;
      expect(contrast(pair.front, pair.back), greaterThanOrEqualTo(4.5));
    }

    isReadable('We couldn’t save that');
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(look(tester), Brightness.dark);
    isReadable('We couldn’t save that');
    setPhoneLanguages(tester, [const Locale('de')]);
    await tester.pumpAndSettle();
    isReadable('Das konnten wir nicht speichern');
  });

  for (final pagesBack in [1, 2]) {
    testWidgets('the message comes $pagesBack pages further back too', (
      tester,
    ) async {
      final store = FakeStore()
        ..problem = StoreProblem.other
        ..slowly = Completer();
      await start(tester, store);
      await tap(tester, 'More');
      await tap(tester, 'Settings');
      await tap(tester, 'Look');
      await tap(tester, 'Dark');
      for (var i = 0; i < pagesBack; i++) {
        await tester.tap(find.bySemanticsLabel('Back'));
        await tester.pumpAndSettle();
      }
      expect(find.byType(LookPage), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      store.slowly!.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('We couldn’t save that').hitTestable(),
        findsOneWidget,
      );
    });
  }

  testWidgets('a choice that no longer counts is not complained about', (
    tester,
  ) async {
    final store = FakeStore()
      ..problem = StoreProblem.other
      ..slowly = Completer();
    await start(tester, store);
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    await tap(tester, 'Look');
    await tap(tester, 'Dark');
    final first = store.slowly!;
    store.slowly = null;
    await tap(tester, 'Light');
    expect(find.byType(SnackBar), findsOneWidget);
    store.problem = null;
    await tap(tester, 'Light');
    store.problem = StoreProblem.other;
    first.complete();
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('one check mark, beside the choice that counts', (tester) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    await start(tester, FakeStore());
    await tap(tester, 'More');
    await tap(tester, 'Settings');
    Finder check() => find.byWidgetPredicate(
      (widget) => widget is AppIcon && widget.icon == AppIcons.check,
    );
    void expectCheckedIs(String choice) {
      expect(check(), findsOneWidget);
      expect(
        find.descendant(
          of: find.widgetWithText(ChoiceRow, choice),
          matching: check(),
        ),
        findsOneWidget,
      );
    }

    await tap(tester, 'Language');
    expectCheckedIs('Same as the phone');
    await tap(tester, 'English');
    expectCheckedIs('English');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    await tap(tester, 'Look');
    expectCheckedIs('Same as the phone');
    await tap(tester, 'Dark');
    expectCheckedIs('Dark');
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    setScreen(tester, size: const Size(390, 3000));
    await tap(tester, 'Calorie chart');
    expectCheckedIs('Bar');
    await tap(tester, 'Bowl');
    expectCheckedIs('Bowl');
    // The pictures say nothing, only the names.
    expect(
      tester.getSemantics(find.text('Bowl')),
      isSemantics(
        label: 'Bowl',
        isInMutuallyExclusiveGroup: true,
        hasCheckedState: true,
        isChecked: true,
        hasTapAction: true,
      ),
    );
    await tester.tap(find.bySemanticsLabel('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Bowl'), findsOneWidget);
  });

  for (final language in ['de', 'en', 'pl']) {
    testWidgets('the message at text 200 %, $language, 320 x 640', (
      tester,
    ) async {
      setScreen(tester, size: smallScreen, text: 2);
      setPhoneLanguages(tester, [Locale(language)]);
      for (final problem in [StoreProblem.other, StoreProblem.diskFull]) {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          inApp(const AppPage(children: []), language: language),
        );
        showNotice(
          tester.state(find.byType(ScaffoldMessenger)),
          (texts) => problem == StoreProblem.diskFull
              ? texts.settingNotSavedFull
              : texts.settingNotSaved,
        );
        await tester.pumpAndSettle();
        expectNothingCutOff(tester);
      }
    });
  }

  for (final language in ['de', 'en', 'pl']) {
    for (final text in [1.0, 2.0]) {
      testWidgets('all pages, text ${(text * 100).round()} %, $language, '
          '320 x 640', (tester) async {
        setScreen(tester, size: smallScreen, text: text);
        setPhoneLanguages(tester, [Locale(language)]);
        await start(tester, FakeStore());
        void check() {
          expectNothingCutOff(tester);
          expectTouchAreasAndNames(tester);
        }

        Future<void> open(String label) async {
          final row = find.bySemanticsLabel(RegExp('^$label')).last;
          await tester.ensureVisible(row);
          await tester.pumpAndSettle();
          await tester.tap(row);
          await tester.pumpAndSettle();
          check();
        }

        check();
        final words = switch (language) {
          'de' => ('Mehr', 'Einst', 'Sprache', 'Aus', 'Zur', 'Kal', 'App'),
          'pl' => (
            'Więcej',
            'Ust',
            'Język',
            'Wyg',
            'Wstecz',
            'Wykres',
            'Zakładka na',
          ),
          _ => ('More', 'Sett', 'Language', 'Look', 'Back', 'Cal', 'App'),
        };
        await open(words.$1);
        // High enough for all rows: one that the screen cuts in two would
        // count as too low.
        setScreen(tester, size: const Size(320, 3000), text: text);
        await open(words.$2);
        setScreen(tester, size: smallScreen, text: text);
        await tester.pumpAndSettle();
        expectNothingCutOff(tester);
        setScreen(tester, size: const Size(320, 3000), text: text);
        await tester.pumpAndSettle();
        for (final page in [words.$3, words.$4]) {
          await open(page);
          setScreen(tester, size: smallScreen, text: text);
          await tester.pumpAndSettle();
          check();
          setScreen(tester, size: const Size(320, 3000), text: text);
          await tester.pumpAndSettle();
          await open(words.$5);
        }
        // Still high enough, now for all four pictures.
        await open(words.$6);
        await open(words.$5);
        await open(words.$7);
      });
    }
  }

  testWidgets('tabs say and show which one is open', (tester) async {
    setPhoneLanguages(tester, [const Locale('en')]);
    await start(tester, FakeStore());
    void expectOnlyColoured(String open) {
      final colors = tester.element(find.byType(AppTabs)).colors;
      for (final name in ['Cook', 'Recipes', 'My\u00a0day', 'More']) {
        final tab = find.descendant(
          of: find.byType(AppTabs),
          matching: find.widgetWithText(Tappable, name),
        );
        expect(colorsIn(tester, tab), {
          name == open ? colors.accent : colors.muted,
        }, reason: '$name, open is $open');
      }
    }

    expectOnlyColoured('Cook');
    expect(
      tester.getSemantics(find.text('More')),
      isSemantics(
        label: 'More',
        hint: 'Tab 4 of 4',
        isButton: true,
        hasSelectedState: true,
        isSelected: false,
        hasTapAction: true,
      ),
    );
    await tap(tester, 'More');
    expect(
      tester.getSemantics(find.text('More').last),
      isSemantics(label: 'More', hasSelectedState: true, isSelected: true),
    );
    expectOnlyColoured('More');
  });

  testWidgets('going back leads to the first tab', (tester) async {
    await start(tester, FakeStore());
    await tap(tester, 'More');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('What are you cooking?'), findsOneWidget);
  });
}
