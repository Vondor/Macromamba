// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/targets.dart';
import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/target_texts.dart';
import '../l10n/weights.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';

/// Leads to the target, and says which one counts today.
class TargetRow extends StatelessWidget {
  const TargetRow(
    this.targets, {
    super.key,
    required this.onOpen,
    this.isLast = false,
  });

  final Targets targets;
  final VoidCallback onOpen;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isUnread = targets.problem != null;
    final target = targets.current;
    String? shown({required bool isSpoken}) => isUnread
        ? texts.targetUnread
        : target == null
        ? texts.targetOptional
        : texts.targetInShort(target, isSpoken: isSpoken);
    void open() => isUnread ? unawaited(targets.load()) : onOpen();
    return Semantics(
      container: true,
      button: true,
      label: '${texts.myTarget}\n${shown(isSpoken: true)}',
      onTap: open,
      child: ExcludeSemantics(
        child: AppRow(
          texts.myTarget,
          icon: AppIcons.goal,
          text: shown(isSpoken: false),
          isLast: isLast,
          onTap: open,
        ),
      ),
    );
  }
}

/// A question with its answers side by side, of which one is picked, or none so
/// far.
class ChipQuestion<T> extends StatelessWidget {
  const ChipQuestion(
    this.question, {
    super.key,
    this.text,
    required this.answers,
    required this.picked,
    required this.onPick,
  });

  final String question;

  /// Below the [question].
  final String? text;

  /// Each with what stands on it, and what a screen reader says instead.
  final List<(T, String, String?)> answers;
  final T? picked;
  final ValueChanged<T> onPick;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    explicitChildNodes: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MergeSemantics(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppText(question, AppTextStyle.rowTitle),
              if (text case final text?)
                AppText(
                  text,
                  AppTextStyle.rowText,
                  color: context.colors.muted,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSizes.smallGap),
        Wrap(
          spacing: AppSizes.smallGap,
          runSpacing: AppSizes.smallGap,
          children: [
            for (final (answer, name, spoken) in answers)
              AppChip(
                name,
                label: spoken,
                isSelected: answer == picked,
                onTap: () => onPick(answer),
              ),
          ],
        ),
      ],
    ),
  );
}

/// Why a page can't go on, with the way that is always open.
class TargetNotice extends StatelessWidget {
  const TargetNotice(this.text, {super.key, this.onOwn});

  final String text;

  /// Null if there is nothing wrong but a missing answer.
  final VoidCallback? onOwn;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(liveRegion: true, child: AppNote(text)),
      if (onOwn case final onOwn?)
        AppButton(
          AppTexts.of(context).typeOwn,
          kind: ButtonKind.link,
          onTap: onOwn,
        ),
    ],
  );
}

/// A large number with its unit, below what it is. Read out as one.
class TargetNumber extends StatelessWidget {
  const TargetNumber({
    super.key,
    required this.label,
    required this.number,
    required this.unit,
    required this.spoken,
    required this.style,
  });

  final String label;
  final String number;
  final String unit;

  /// The number with its unit.
  final String spoken;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context) {
    final color = context.colors.muted;
    return Semantics(
      container: true,
      label: '${spokenIn(context, label) ?? label} $spoken',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppText(label, AppTextStyle.body, color: color),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSizes.smallGap,
              children: [
                AppText(number, style),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: AppText(unit, AppTextStyle.unit, color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A link inside of a box, at its left edge.
class BoxLink extends StatelessWidget {
  const BoxLink(this.text, {super.key, this.label, required this.onTap});

  final String text;

  /// The spoken name, if [text] alone does not say what it is about.
  final String? label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    label: label,
    child: ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: AppSizes.touch,
        minWidth: AppSizes.touch,
      ),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        widthFactor: 1,
        heightFactor: 1,
        child: AppText(text, AppTextStyle.label, color: context.colors.accent),
      ),
    ),
  );
}
