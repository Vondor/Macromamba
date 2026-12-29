// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/database_file.dart';
import '../data/store_exception.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';

/// Why the user's data can't be opened, and what to do next. If they are
/// damaged or lost, the two ways on of docs/DATA_FORMAT.md, "Migrations".
class StoreProblemPage extends StatefulWidget {
  const StoreProblemPage({
    super.key,
    required this.problem,
    this.hasNoCopy = false,
    this.mayHaveChanged = false,
    required this.onOpen,
  });

  final StoreProblem problem;

  /// The user wanted the copy back, but there is no good one.
  final bool hasNoCopy;

  /// Since the start of the app something was tried that changes files. The
  /// page then does not say that nothing was changed.
  final bool mayHaveChanged;
  final ValueChanged<WhenLost> onOpen;

  @override
  State<StoreProblemPage> createState() => _StoreProblemPageState();
}

class _StoreProblemPageState extends State<StoreProblemPage> {
  /// The user wants to start without data and is asked once more.
  var _asksAgain = false;

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_asksAgain,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) setState(() => _asksAgain = false);
    },
    child: _asksAgain ? _question(context) : _statement(context),
  );

  Widget _statement(BuildContext context) {
    final texts = AppTexts.of(context);
    final (title, text) = switch (widget.problem) {
      StoreProblem.newerApp => (
        texts.problemNewerTitle,
        texts.problemNewerText,
      ),
      StoreProblem.diskFull => (texts.problemFullTitle, texts.problemFullText),
      StoreProblem.damaged => (
        texts.problemDamagedTitle,
        texts.problemDamagedText,
      ),
      StoreProblem.lost => (texts.problemLostTitle, texts.problemLostText),
      StoreProblem.copyFailed => (
        texts.problemCopyFailedTitle,
        texts.problemCopyFailedText,
      ),
      StoreProblem.migrationFailed => (
        texts.problemMigrationTitle,
        texts.problemMigrationText,
      ),
      StoreProblem.other => (texts.problemOtherTitle, texts.problemOtherText),
    };
    final isMissing =
        widget.problem == StoreProblem.damaged ||
        widget.problem == StoreProblem.lost;
    // Only what is certain. If the file is gone, nobody knows why. The phone
    // can also be full just after the file was created or updated.
    final isUnchanged =
        !widget.mayHaveChanged &&
        switch (widget.problem) {
          StoreProblem.newerApp ||
          StoreProblem.damaged ||
          StoreProblem.copyFailed ||
          StoreProblem.migrationFailed => true,
          StoreProblem.diskFull ||
          StoreProblem.lost ||
          StoreProblem.other => false,
        };
    final tryAgain = texts.tryAgain;
    void open() => widget.onOpen(WhenLost.report);
    return AppPage(
      key: const ValueKey('statement'),
      isCentered: true,
      foot: [
        if (isMissing) ...[
          if (!widget.hasNoCopy)
            AppButton(
              texts.getCopyBack,
              onTap: () => widget.onOpen(WhenLost.putCopyBack),
            ),
          AppButton(
            texts.startWithoutData,
            kind: ButtonKind.secondary,
            onTap: () => setState(() => _asksAgain = true),
          ),
          AppButton(tryAgain, kind: ButtonKind.quiet, onTap: open),
        ] else
          AppButton(tryAgain, onTap: open),
      ],
      children: [
        AppIcon(
          AppIcons.warning,
          size: AppSizes.bigIcon,
          color: context.colors.warning,
        ),
        AppHeading(title, style: AppTextStyle.title),
        AppText(text, AppTextStyle.lead),
        if (isMissing)
          AppText(
            widget.hasNoCopy ? texts.problemNoCopy : texts.problemCopyHint,
            AppTextStyle.lead,
          ),
        if (isUnchanged)
          AppText(
            texts.nothingChanged,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
      ],
    );
  }

  Widget _question(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      key: const ValueKey('question'),
      isCentered: true,
      foot: [
        AppButton(
          texts.cancel,
          onTap: () => setState(() => _asksAgain = false),
        ),
        AppButton(
          texts.startWithoutData,
          kind: ButtonKind.secondary,
          isWarning: true,
          onTap: () => widget.onOpen(WhenLost.startEmpty),
        ),
      ],
      children: [
        AppHeading(texts.startWithoutDataTitle, style: AppTextStyle.title),
        AppText(texts.startWithoutDataText, AppTextStyle.lead),
      ],
    );
  }
}
