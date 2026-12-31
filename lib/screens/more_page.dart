// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/pots.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/foods_credit.dart';
import '../widgets/navigation.dart';
import 'data_file_pages.dart';
import 'own_food_pages.dart';
import 'privacy_page.dart';
import 'settings_page.dart';

/// The number of this build, put in by tools/build-apk.sh. Empty in a build made
/// without it; tools/check-apk.sh refuses such an APK.
const _builtVersion = String.fromEnvironment('MACROMAMBA_VERSION');

/// Everything that is not cooking, recipes or the day. A row is added by the
/// step that builds what it leads to.
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.settings,
    this.pots,
    this.onOpenPots,
    this.ownFoods,
    this.dataFiles,
    this.onOpenBin,
    this.version = _builtVersion,
  });

  final AppSettings settings;
  final Pots? pots;
  final void Function(BuildContext from)? onOpenPots;
  final OwnFoodPages? ownFoods;
  final DataFilePages? dataFiles;
  final void Function(BuildContext from)? onOpenBin;

  /// Such as "0.261229.4".
  final String version;

  @override
  // The whole page, because an empty part would leave a gap between the rows.
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([pots]),
    builder: (context, _) => _page(context),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.tabMore,
      children: [
        // Also with empty ones only, which nothing else leads to.
        if ((pots, onOpenPots) case (final pots?, final onOpen?)
            when pots.all.isNotEmpty)
          AppRow(
            texts.cookedAhead,
            icon: AppIcons.pot,
            value: switch (pots.all.where((it) => !it.isEmpty).length) {
              0 => null,
              final count => texts.number(count),
            },
            onTap: () => onOpen(context),
          ),
        if (ownFoods case final pages?)
          ListenableBuilder(
            listenable: pages.foods,
            builder: (context, _) => AppRow(
              texts.myFoods,
              icon: AppIcons.apple,
              value: pages.foods.count == 0
                  ? null
                  : texts.number(pages.foods.count),
              onTap: () => pages.openList(context),
            ),
          ),
        if (dataFiles case final pages?)
          AppRow(
            texts.saveOrGetData,
            text: texts.withAFile,
            icon: AppIcons.share,
            onTap: () => pages.openSave(context),
          ),
        if (onOpenBin case final onOpen?)
          AppRow(
            texts.bin,
            text: texts.binText,
            icon: AppIcons.bin,
            onTap: () => onOpen(context),
          ),
        AppRow(
          texts.settingsTitle,
          icon: AppIcons.gear,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SettingsPage(settings: settings),
            ),
          ),
        ),
        AppRow(
          texts.privacyTitle,
          icon: AppIcons.lock,
          onTap: () => openPage(context, const PrivacyPage()),
        ),
        // Moves to a page of its own in step M8.1.
        AppHeading(texts.whereFrom, style: AppTextStyle.sectionTitle),
        const FoodsCredit(),
        const WeightsCredit(),
        AppText(
          texts.appVersion(version.isEmpty ? texts.unknown : version),
          AppTextStyle.note,
          color: context.colors.muted,
        ),
      ],
    );
  }
}
