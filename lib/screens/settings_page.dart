// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/settings.dart';
import '../data/store_exception.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';

/// The switch for the gym view comes with step M3.6.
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
          Column(
            children: [
              AppRow(
                texts.languageTitle,
                text: _languageName(texts, settings.language),
                onTap: () => open(LanguagePage(settings: settings)),
              ),
              AppRow(
                texts.lookTitle,
                text: _lookName(texts, settings.look),
                isLast: true,
                onTap: () => open(LookPage(settings: settings)),
              ),
            ],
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

class _ChoicePage<T> extends StatelessWidget {
  const _ChoicePage({
    required this.title,
    required this.settings,
    required this.choices,
    required this.selected,
    required this.name,
    required this.onChosen,
  });

  final String title;
  final AppSettings settings;
  final List<T> choices;
  final T Function() selected;
  final String Function(AppTexts texts, T choice) name;
  final Future<void> Function(T choice) onChosen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: settings,
    builder: (context, _) => AppPage(
      title: title,
      onBack: () => Navigator.of(context).pop(),
      children: [
        Column(
          children: [
            for (final choice in choices)
              ChoiceRow(
                name(AppTexts.of(context), choice),
                isSelected: choice == selected(),
                onTap: () => _choose(context, choice),
              ),
          ],
        ),
      ],
    ),
  );

  Future<void> _choose(BuildContext context, T choice) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await onChosen(choice);
      if (messenger.mounted) hideNotice(messenger);
    } on StoreException catch (error) {
      // If the user has chosen something else by now, that one counts.
      if (!messenger.mounted || choice != selected()) return;
      showNotice(
        messenger,
        (texts) => error.problem == StoreProblem.diskFull
            ? texts.settingNotSavedFull
            : texts.settingNotSaved,
      );
    }
  }
}

String _languageName(AppTexts texts, AppLanguage language) =>
    switch (language) {
      AppLanguage.phone => texts.sameAsPhone,
      AppLanguage.de => texts.languageGerman,
      AppLanguage.en => texts.languageEnglish,
      AppLanguage.pl => texts.languagePolish,
    };

String _lookName(AppTexts texts, AppLook look) => switch (look) {
  AppLook.phone => texts.sameAsPhone,
  AppLook.light => texts.lookLight,
  AppLook.dark => texts.lookDark,
};
