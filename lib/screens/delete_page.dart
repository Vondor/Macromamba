// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import 'saving.dart';

/// Asks before something goes to the bin.
class DeletePage extends StatefulWidget {
  const DeletePage({
    super.key,
    required this.title,
    required this.question,
    this.stays,
    this.note,
    this.button,
    required this.onDelete,
    required this.onDone,
  });

  /// What it is called.
  final String title;
  final String question;

  /// What does not go with it. The [note] has to say then how to get it back.
  final String? stays;

  /// What else happens then.
  final String? note;

  /// The text of the button, if it is not just "Delete".
  final String? button;
  final Future<void> Function() onDelete;

  /// Gets the context of this page once it is in the bin.
  final void Function(BuildContext from) onDone;

  @override
  State<DeletePage> createState() => _DeletePageState();
}

class _DeletePageState extends State<DeletePage> with Saving {
  Future<void> _delete() async {
    // "Delete" leads here, and stood about where it stands on this page.
    if (isHasty) return;
    final isDone = await save(widget.onDelete);
    if (isDone && mounted) widget.onDone(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      AppPage(
        title: widget.title,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            widget.button ?? texts.delete,
            onTap: () => unawaited(_delete()),
          ),
          AppButton(texts.keepIt, kind: ButtonKind.secondary, onTap: goBack),
        ],
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.bin,
              size: AppSizes.bigIcon,
              color: context.colors.warning,
            ),
          ),
          AppHeading(widget.question),
          if (widget.stays case final stays?)
            AppText(stays, AppTextStyle.button)
          else
            AppText(texts.inBinForWeeks, AppTextStyle.lead),
          if (widget.note case final note?)
            AppText(note, AppTextStyle.body, color: context.colors.muted),
        ],
      ),
    );
  }
}
