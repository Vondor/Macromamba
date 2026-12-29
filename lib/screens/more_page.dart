// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/settings.dart';
import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/foods_credit.dart';
import 'settings_page.dart';

/// Everything that is not cooking, recipes or the day. A row is added by the
/// step that builds what it leads to.
class MorePage extends StatelessWidget {
  const MorePage({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.tabMore,
      children: [
        AppRow(
          texts.settingsTitle,
          icon: AppIcons.gear,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SettingsPage(settings: settings),
            ),
          ),
        ),
        // Moves to a page of its own in step M8.1.
        AppHeading(texts.whereFrom, style: AppTextStyle.sectionTitle),
        const FoodsCredit(),
      ],
    );
  }
}
