// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';

/// Sets a password for a file that is about to be saved, or takes it away. Only
/// [onDone] gets it. The app keeps it nowhere.
class SetPasswordPage extends StatefulWidget {
  const SetPasswordPage({
    super.key,
    required this.onDone,
    this.isAskedAgain = false,
  });

  /// Gets null for "No password". Not called if the user goes back.
  final ValueChanged<String?> onDone;

  /// One was set, and is gone because Android closed the app in between.
  final bool isAskedAgain;

  @override
  State<SetPasswordPage> createState() => _SetPasswordPageState();
}

class _SetPasswordPageState extends State<SetPasswordPage> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  final _secondFocus = FocusNode();

  /// Whether the button was tapped with what stands there.
  var _isChecked = false;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _secondFocus.dispose();
    super.dispose();
  }

  void _typed(String _) {
    if (_isChecked) setState(() => _isChecked = false);
  }

  void _set() {
    final password = _first.text;
    if (password.isEmpty || password != _second.text) {
      setState(() => _isChecked = true);
      return;
    }
    _close(password);
  }

  void _close(String? password) {
    if (!ModalRoute.of(context)!.isCurrent) return;
    widget.onDone(password);
    closePage(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isEmpty = _first.text.isEmpty;
    return AppPage(
      title: texts.password,
      onBack: () => closePage(context),
      foot: [
        AppButton(texts.setPassword, onTap: _set),
        AppButton(
          texts.noPassword,
          kind: ButtonKind.secondary,
          onTap: () => _close(null),
        ),
      ],
      children: [
        if (widget.isAskedAgain)
          AppText(texts.passwordAskedAgain, AppTextStyle.lead),
        AppField(
          texts.password,
          controller: _first,
          isSecret: true,
          hasFocusAtFirst: true,
          action: TextInputAction.next,
          onDone: _secondFocus.requestFocus,
          onChanged: _typed,
          error: _isChecked && isEmpty ? texts.passwordMissing : null,
        ),
        AppField(
          texts.passwordAgain,
          controller: _second,
          isSecret: true,
          focus: _secondFocus,
          action: TextInputAction.done,
          onDone: _set,
          onChanged: _typed,
          error: _isChecked && !isEmpty ? texts.passwordsDiffer : null,
        ),
        AppBox(
          children: [
            Row(
              spacing: 10,
              children: [
                AppIcon(
                  AppIcons.warning,
                  size: AppSizes.rowIcon,
                  color: context.colors.warning,
                ),
                Expanded(
                  child: AppText(
                    texts.forgottenIsGone,
                    AppTextStyle.switchTitle,
                  ),
                ),
              ],
            ),
            AppText(texts.forgottenIsGoneText, AppTextStyle.body),
          ],
        ),
        AppText(
          texts.passwordNeededAgain,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
      ],
    );
  }
}

/// Asks for the password of a file. It is part of the page that reads the file.
class AskPasswordPage extends StatefulWidget {
  const AskPasswordPage({
    super.key,
    required this.isWrong,
    required this.onOpen,
    required this.onBack,
  });

  /// Whether the one before did not open it.
  final bool isWrong;
  final ValueChanged<String> onOpen;
  final VoidCallback onBack;

  @override
  State<AskPasswordPage> createState() => _AskPasswordPageState();
}

class _AskPasswordPageState extends State<AskPasswordPage> {
  final _password = TextEditingController();
  late var _isWrong = widget.isWrong;
  var _isMissing = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _open() {
    if (_password.text.isNotEmpty) return widget.onOpen(_password.text);
    setState(() {
      _isMissing = true;
      _isWrong = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.password,
      onBack: widget.onBack,
      foot: [
        AppButton(texts.openIt, onTap: _open),
        AppButton(
          texts.cancel,
          kind: ButtonKind.secondary,
          onTap: widget.onBack,
        ),
      ],
      children: [
        AppIcon(
          AppIcons.lock,
          size: AppSizes.bigIcon,
          color: context.colors.accent,
        ),
        AppHeading(texts.fileHasPassword, isLive: true),
        AppText(
          texts.fileHasPasswordText,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
        AppField(
          texts.password,
          controller: _password,
          isSecret: true,
          hasFocusAtFirst: true,
          action: TextInputAction.done,
          onDone: _open,
          onChanged: (_) {
            if (!_isWrong && !_isMissing) return;
            setState(() => _isWrong = _isMissing = false);
          },
          error: _isWrong
              ? texts.wrongPassword
              : _isMissing
              ? texts.passwordMissing
              : null,
        ),
        AppText(
          texts.wrongChangesNothing,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
      ],
    );
  }
}
