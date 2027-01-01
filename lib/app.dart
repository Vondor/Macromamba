// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app/daily_comparison.dart';
import 'app/gym_view.dart';
import 'app/meal_chart.dart';
import 'app/settings.dart';
import 'app/start_page.dart';
import 'app/theme.dart';
import 'data/app_store.dart';
import 'data/food_catalogue.dart';
import 'l10n/generated/app_texts.dart';
import 'l10n/weights.dart';
import 'screens/scan_pages.dart';

/// The whole app: its look and its language. What it shows first is
/// [StartPage].
class MacromambaApp extends StatefulWidget {
  const MacromambaApp({
    super.key,
    this.openStore = openAppDatabase,
    this.openFoods = openFoodCatalogue,
    this.openScan = ScanPages.new,
    this.now = DateTime.now,
  });

  final OpenStore openStore;
  final OpenFoods openFoods;
  final OpenScan openScan;

  /// The phone's clock, which a test sets by hand.
  final DateTime Function() now;

  @override
  State<MacromambaApp> createState() => _MacromambaAppState();
}

class _MacromambaAppState extends State<MacromambaApp> {
  final _settings = AppSettings();

  @override
  void dispose() {
    _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _settings,
    builder: (context, _) => MaterialApp(
      // A name, so it is not translated.
      title: 'Macromamba',
      debugShowCheckedModeBanner: false,
      theme: appTheme(AppColors.light),
      darkTheme: appTheme(AppColors.dark),
      themeMode: switch (_settings.look) {
        AppLook.phone => ThemeMode.system,
        AppLook.light => ThemeMode.light,
        AppLook.dark => ThemeMode.dark,
      },
      themeAnimationStyle: AnimationStyle.noAnimation,
      locale: _settings.language.locale,
      supportedLocales: AppTexts.supportedLocales,
      localeListResolutionCallback: appLocale,
      // Not AppTexts.localizationsDelegates: those bring the texts for
      // Flutter's own material parts, while the app uses material_ui.
      localizationsDelegates: [
        TextsInUnits(_settings.units),
        ...GlobalMaterialLocalizations.delegates,
      ],
      builder: (context, page) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: systemBars(context.colors),
        child: MealChartChoice(
          _settings.chart,
          child: DailyComparison(
            _settings.comparesWithDay,
            child: GymView(_settings.isGymView, child: page!),
          ),
        ),
      ),
      home: StartPage(
        settings: _settings,
        openStore: widget.openStore,
        openFoods: widget.openFoods,
        openScan: widget.openScan,
        now: widget.now,
      ),
    ),
  );
}
