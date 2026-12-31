// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/meal_chart.dart';
import '../app/settings.dart';
import '../app/start_tab.dart';
import '../app/theme.dart';
import '../data/store_exception.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/energy_shares.dart';
import '../l10n/generated/app_texts.dart';
import '../domain/units.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_box.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/meal_chart_view.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    void open(Widget page) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => page));
    return ListenableBuilder(
      listenable: settings,
      builder: (context, _) => AppPage(
        title: texts.settingsTitle,
        onBack: () => Navigator.of(context).pop(),
        children: [
          SwitchBox(
            texts.gymTitle,
            text: texts.aboutGym,
            isOn: settings.isGymView,
            onChanged: (isOn) =>
                _save(context, settings, () => settings.setGymView(isOn)),
          ),
          Column(
            children: [
              AppRow(
                texts.languageTitle,
                text: _languageName(texts, settings.language),
                onTap: () => open(LanguagePage(settings: settings)),
              ),
              AppRow(
                texts.unitsTitle,
                text: _unitsName(texts, settings.units),
                onTap: () => open(UnitsPage(settings: settings)),
              ),
              AppRow(
                texts.lookTitle,
                text: _lookName(texts, settings.look),
                onTap: () => open(LookPage(settings: settings)),
              ),
              AppRow(
                texts.chartTitle,
                text: _chartName(texts, settings.chart),
                onTap: () => open(ChartPage(settings: settings)),
              ),
              AppRow(
                texts.startTabTitle,
                text: _startTabName(texts, settings.startTab),
                isLast: true,
                onTap: () => open(StartTabPage(settings: settings)),
              ),
            ],
          ),
          SwitchBox(
            texts.dailyTitle,
            text: texts.dailyText,
            isOn: settings.comparesWithDay,
            onChanged: (isOn) => _save(
              context,
              settings,
              () => settings.setComparesWithDay(isOn),
            ),
          ),
        ],
      ),
    );
  }
}

class LanguagePage extends StatelessWidget {
  const LanguagePage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => _ChoicePage(
    title: AppTexts.of(context).languageTitle,
    settings: settings,
    choices: AppLanguage.values,
    selected: () => settings.language,
    name: _languageName,
    onChosen: settings.setLanguage,
  );
}

/// Metric or US units (D-052). It says how large a US cup is, because the
/// British one is larger.
class UnitsPage extends StatelessWidget {
  const UnitsPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return _ChoicePage(
      title: texts.unitsTitle,
      settings: settings,
      choices: Units.values,
      selected: () => settings.units,
      name: _unitsName,
      about: (texts, units) => switch (units) {
        Units.metric => texts.unitsMetricText,
        Units.us => texts.unitsUsText,
      },
      notes: [texts.unitsCanChange, texts.unitsNutrients],
      onChosen: settings.setUnits,
    );
  }
}

class LookPage extends StatelessWidget {
  const LookPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => _ChoicePage(
    title: AppTexts.of(context).lookTitle,
    settings: settings,
    choices: AppLook.values,
    selected: () => settings.look,
    name: _lookName,
    onChosen: settings.setLook,
  );
}

class ChartPage extends StatelessWidget {
  const ChartPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => _ChoicePage(
    title: AppTexts.of(context).chartTitle,
    text: AppTexts.of(context).chartText,
    settings: settings,
    choices: MealChart.values,
    selected: () => settings.chart,
    name: _chartName,
    preview: _ChartPreview.new,
    onChosen: settings.setChart,
  );
}

class StartTabPage extends StatelessWidget {
  const StartTabPage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) => _ChoicePage(
    title: AppTexts.of(context).startTabTitle,
    text: AppTexts.of(context).startTabText,
    settings: settings,
    choices: StartTab.values,
    selected: () => settings.startTab,
    name: _startTabName,
    countsNow: false,
    onChosen: settings.setStartTab,
  );
}

/// The chart as a meal shows it on a phone of usual width, only smaller. A
/// picture, so its texts do not grow with the text size.
class _ChartPreview extends StatelessWidget {
  const _ChartPreview(this.chart);

  final MealChart chart;

  // A made-up meal.
  static const _calories = 616.0, _carbs = 64.0, _fat = 24.0, _protein = 36.0;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 262),
        child: FittedBox(
          child: SizedBox(
            width: 350,
            child: MediaQuery.withNoTextScaling(
              child: AppBox(
                isHero: true,
                children: [
                  MealChartView(
                    chart,
                    shares: EnergyShares.of(
                      calories: Amount.known(_calories),
                      carbs: Amount.known(_carbs),
                      fat: Amount.known(_fat),
                      protein: Amount.known(_protein),
                    ),
                    carbs: texts.grams(texts.number(_carbs)),
                    fat: texts.grams(texts.number(_fat)),
                    protein: texts.grams(texts.number(_protein)),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ChoicePage<T> extends StatelessWidget {
  const _ChoicePage({
    required this.title,
    this.text,
    required this.settings,
    required this.choices,
    required this.selected,
    required this.name,
    this.about,
    this.notes = const [],
    this.preview,
    this.countsNow = true,
    required this.onChosen,
  });

  final String title;

  /// What the choices are about, if the title and their names don't say it.
  final String? text;
  final AppSettings settings;
  final List<T> choices;
  final T Function() selected;
  final String Function(AppTexts texts, T choice) name;

  /// A smaller text below the name.
  final String Function(AppTexts texts, T choice)? about;

  /// Below all choices.
  final List<String> notes;
  final Widget Function(T choice)? preview;

  /// False if a choice has no effect before the next start of the app.
  final bool countsNow;
  final Future<void> Function(T choice) onChosen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => AppPage(
      title: title,
      onBack: () => Navigator.of(context).pop(),
      children: [
        if (text case final text?)
          AppText(text, AppTextStyle.body, color: context.colors.muted),
        Column(
          children: [
            for (final choice in choices)
              ChoiceRow(
                name(AppTexts.of(context), choice),
                text: about?.call(AppTexts.of(context), choice),
                preview: preview?.call(choice),
                isSelected: choice == selected(),
                onTap: () => _save(
                  context,
                  settings,
                  () => onChosen(choice),
                  countsNow: countsNow,
                ),
              ),
          ],
        ),
        for (final note in notes) AppNote(note),
      ],
    ),
  );
}

/// Waits for [save] and says so if the choice could not be stored.
Future<void> _save(
  BuildContext context,
  AppSettings settings,
  Future<void> Function() save, {
  bool countsNow = true,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await save();
    // The notice may be about another setting.
    if (messenger.mounted && !settings.hasUnsaved) hideNotice(messenger);
  } on StoreException catch (error) {
    if (!messenger.mounted) return;
    showNotice(
      messenger,
      (texts) => error.problem == StoreProblem.diskFull
          ? texts.settingNotSavedFull
          : countsNow
          ? texts.settingNotSaved
          : texts.settingNotSavedAgain,
    );
  }
}

String _languageName(AppTexts texts, AppLanguage language) =>
    switch (language) {
      AppLanguage.phone => texts.sameAsPhone,
      AppLanguage.de => texts.languageGerman,
      AppLanguage.en => texts.languageEnglish,
      AppLanguage.pl => texts.languagePolish,
    };

String _unitsName(AppTexts texts, Units units) => switch (units) {
  Units.metric => texts.unitsMetric,
  Units.us => texts.unitsUs,
};

String _lookName(AppTexts texts, AppLook look) => switch (look) {
  AppLook.phone => texts.sameAsPhone,
  AppLook.light => texts.lookLight,
  AppLook.dark => texts.lookDark,
};

String _chartName(AppTexts texts, MealChart chart) => switch (chart) {
  MealChart.bar => texts.chartBar,
  MealChart.plate => texts.chartPlate,
  MealChart.bowl => texts.chartBowl,
  MealChart.snake => texts.chartSnake,
};

String _startTabName(AppTexts texts, StartTab tab) => switch (tab) {
  StartTab.cook => texts.tabCook,
  StartTab.recipes => texts.tabRecipes,
  StartTab.day => texts.tabDay,
};
