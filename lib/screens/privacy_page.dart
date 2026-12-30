// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../platform/privacy_text.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';

/// Where users can ask in private. In docs/privacy.md too.
const contactAddress = 'dev@serpentsoftware.de';

/// What happens to the user's data in this version, in short. Whoever changes
/// what the app stores or sends changes this page and docs/privacy.md. The
/// button "Delete everything" comes with the rest of step M8.1.
class PrivacyPage extends StatefulWidget {
  const PrivacyPage({super.key});

  @override
  State<PrivacyPage> createState() => _PrivacyPageState();
}

class _PrivacyPageState extends State<PrivacyPage> {
  final _note = GlobalKey();
  var _isOpening = false;
  var _hasFailed = false;

  bool get _isGerman => Localizations.localeOf(context).languageCode == 'de';

  Future<void> _open() async {
    if (_isOpening) return;
    _isOpening = true;
    setState(() => _hasFailed = false);
    final isOpen = await openPrivacyText(isGerman: _isGerman);
    _isOpening = false;
    if (isOpen || !mounted) return;
    setState(() => _hasFailed = true);
    // With large text it would stand below the screen.
    await WidgetsBinding.instance.endOfFrame;
    if (_note.currentContext case final note? when note.mounted) {
      await Scrollable.ensureVisible(note, alignment: 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.privacyTitle,
      onBack: () => closePage(context),
      children: [
        AppText(texts.privacyLead, AppTextStyle.lead),
        Column(
          children: [
            AppRow(texts.privacyData, text: texts.privacyDataText),
            AppRow(texts.privacyNoAccount, text: texts.privacyNoAccountText),
            AppRow(texts.privacyFiles, text: texts.privacyFilesText),
            AppRow(texts.privacyDelete, text: texts.privacyDeleteText),
            AppRow(texts.privacyAsk, text: contactAddress, isLast: true),
          ],
        ),
        AppButton(
          texts.fullPrivacyText,
          kind: ButtonKind.secondary,
          isAccent: true,
          onTap: () => unawaited(_open()),
        ),
        if (_hasFailed)
          Semantics(
            key: _note,
            liveRegion: true,
            child: AppNote(
              '${texts.noBrowser}\n${privacyTextAddress(isGerman: _isGerman)}',
              icon: AppIcons.warning,
              isWarning: true,
            ),
          )
        else
          AppText(
            texts.fullPrivacyTextOpens,
            AppTextStyle.note,
            color: context.colors.muted,
          ),
      ],
    );
  }
}
