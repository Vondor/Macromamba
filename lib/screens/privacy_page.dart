// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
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

  /// Runs while what was opened may not cover the app yet.
  Timer? _untilCovered;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_untilCovered != null) _allowOpening();
      },
    );
  }

  @override
  void dispose() {
    _untilCovered?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _allowOpening() {
    _untilCovered?.cancel();
    _untilCovered = null;
    _isOpening = false;
  }

  bool get _isGerman => Localizations.localeOf(context).languageCode == 'de';

  Future<void> _open() async {
    if (_isOpening) return;
    _isOpening = true;
    setState(() => _hasFailed = false);
    final isOpen = await openPrivacyText(isGerman: _isGerman);
    if (!mounted) return;
    if (isOpen) {
      // Android answers at once, and the second tap of two quick ones would
      // open it again.
      _untilCovered = Timer(const Duration(seconds: 1), _allowOpening);
      return;
    }
    _isOpening = false;
    setState(() => _hasFailed = true);
    // With large text it would stand below the screen.
    await WidgetsBinding.instance.endOfFrame;
    if (_note.currentContext case final note? when note.mounted) {
      await Scrollable.ensureVisible(note, alignment: 1);
    }
  }

  Future<void> _copy(String address) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: address));
    if (mounted) showNotice(messenger, (texts) => texts.addressCopied);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final textAddress = privacyTextAddress(isGerman: _isGerman);
    return AppPage(
      title: texts.privacyTitle,
      onBack: () => closePage(context),
      children: [
        AppText(texts.privacyLead, AppTextStyle.lead),
        Column(
          children: [
            AppRow(texts.privacyData, text: texts.privacyDataText),
            AppRow(texts.privacyBody, text: texts.privacyBodyText),
            AppRow(texts.privacyScan, text: texts.privacyScanText),
            AppRow(texts.privacyNoAccount, text: texts.privacyNoAccountText),
            AppRow(texts.privacyFiles, text: texts.privacyFilesText),
            AppRow(texts.privacySend, text: texts.privacySendText),
            AppRow(texts.privacyReceive, text: texts.privacyReceiveText),
            AppRow(texts.privacyBin, text: texts.privacyBinText),
            AppRow(texts.privacyDelete, text: texts.privacyDeleteText),
            AppRow(
              texts.privacyAsk,
              text: contactAddress,
              trailing: AppIcon(
                AppIcons.copy,
                color: context.colors.accent,
                label: texts.copyAddress,
              ),
              onTap: () => unawaited(_copy(contactAddress)),
              isLast: true,
            ),
          ],
        ),
        AppButton(
          texts.fullPrivacyText,
          kind: ButtonKind.secondary,
          isAccent: true,
          onTap: () => unawaited(_open()),
        ),
        if (_hasFailed)
          Column(
            key: _note,
            children: [
              Semantics(
                liveRegion: true,
                child: AppNote(
                  '${texts.noBrowser}\n$textAddress',
                  icon: AppIcons.warning,
                  isWarning: true,
                ),
              ),
              AppButton(
                texts.copyAddress,
                kind: ButtonKind.link,
                icon: AppIcons.copy,
                onTap: () => unawaited(_copy(textAddress)),
              ),
            ],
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
