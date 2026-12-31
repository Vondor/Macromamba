// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/settings.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/domain/often_used.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/more_page.dart';
import 'package:macromamba/screens/privacy_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/screens/settings_page.dart';
import 'package:macromamba/screens/store_problem_page.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';
import '../widgets/parts_page.dart';

void main() {
  setUpAll(loadFont);

  for (final colors in [AppColors.light, AppColors.dark]) {
    testWidgets('contrast of all pairs in use, ${colors.brightness.name}', (
      tester,
    ) async {
      setScreen(tester, size: const Size(390, 9000));
      final settings = AppSettings();
      addTearDown(settings.dispose);
      final pairs = <ColorPair, String>{};
      Future<void> collect(Widget page) async {
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(inApp(page, colors: colors));
        await tester.pumpAndSettle();
        pairs.addAll(colorPairs(tester));
      }

      await collect(const PartsPage());
      final foods = await tester.runAsync(() async => openFoodCatalogue('en'));
      await collect(CookPage(store: FakeStore(), openFoods: (_) => foods!));
      await collect(
        SearchPage(
          openFoods: (_) => foods!,
          oftenUsed: starterFoods,
          onPick: (_, _) {},
        ),
      );
      for (final text in ['butt', 'grandma’s jam']) {
        await tester.enterText(find.byType(TextField), text);
        await tester.pumpAndSettle();
        pairs.addAll(colorPairs(tester));
      }
      await collect(
        CookPage(
          store: FakeStore(),
          openFoods: (_) async => throw StateError('made up'),
        ),
      );
      await collect(MorePage(settings: settings));
      await collect(const PrivacyPage());
      await collect(SettingsPage(settings: settings));
      await collect(LanguagePage(settings: settings));
      await collect(LookPage(settings: settings));
      await collect(ChartPage(settings: settings));
      await collect(StartTabPage(settings: settings));
      for (final problem in StoreProblem.values) {
        await collect(StoreProblemPage(problem: problem, onOpen: (_) {}));
      }
      await collect(
        StoreProblemPage(problem: StoreProblem.lost, onOpen: (_) {}),
      );
      await tester.tap(find.text('Start without data'));
      await tester.pumpAndSettle();
      pairs.addAll(colorPairs(tester));
      await collect(const AppPage(children: []));
      showNotice(
        tester.state(find.byType(ScaffoldMessenger)),
        (_) => 'A notice',
      );
      await tester.pumpAndSettle();
      pairs.addAll(colorPairs(tester));

      // Every colour a text or icon can have has been seen.
      final fronts = {for (final pair in pairs.keys) pair.front};
      expect(
        fronts,
        containsAll(<Color>{
          colors.ink,
          colors.muted,
          colors.accent,
          colors.warning,
          colors.onButton,
          colors.onHero,
          colors.onHeroPart,
          colors.onHighlight,
        }),
      );
      for (final MapEntry(key: pair, value: where) in pairs.entries) {
        final ratio = contrast(pair.front, pair.back);
        final needed = pair.isLargeText || pair.isIcon ? 3 : 4.5;
        expect(ratio, greaterThanOrEqualTo(needed), reason: '$where: $pair');
      }
    });

    test('contrast of what is no text, ${colors.brightness.name}', () {
      for (final (front, back) in [
        (colors.switchOff, colors.soft),
        (colors.onSwitchOff, colors.switchOff),
        (colors.button, colors.soft),
        (colors.onButton, colors.button),
        // Fat and protein. The light yellow of carbs is told apart by its
        // place and by having no pattern.
        (colors.fat, colors.background),
        (colors.protein, colors.background),
        (colors.heroCarbs, colors.hero),
        (colors.heroFat, colors.hero),
        (colors.heroProtein, colors.hero),
        (colors.heroRest, colors.hero),
        // The parts lie on the plate, the frame of an empty bar around it.
        (colors.heroCarbs, colors.heroPlate),
        (colors.heroFat, colors.heroPlate),
        (colors.heroProtein, colors.heroPlate),
        (colors.heroRest, colors.heroPlate),
        (colors.onHero, colors.heroPlate),
      ]) {
        expect(
          contrast(front, back),
          greaterThanOrEqualTo(3),
          reason: '$front on $back',
        );
      }
    });
  }

  test('only the theme names colours and text sizes', () {
    final forbidden = RegExp(
      r'\bColors\.|\bColor(\(|\.from)|0x[fF]{2}[0-9a-fA-F]{6}|\bIcons?[.(]|fontSize: *[0-9]',
    );
    final found = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.path.endsWith('lib/app/theme.dart'))
          for (final (index, line) in file.readAsLinesSync().indexed)
            if (!line.trimLeft().startsWith('//') && forbidden.hasMatch(line))
              '${file.path}:${index + 1}: $line',
    ];
    expect(found, isEmpty);
  });

  test("Android's bars fit the look", () {
    expect(
      systemBars(AppColors.light).statusBarIconBrightness,
      Brightness.dark,
    );
    expect(
      systemBars(AppColors.dark).statusBarIconBrightness,
      Brightness.light,
    );
  });
}
