// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/food.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import 'saving.dart';
import 'scan_pages.dart';

/// Asks whoever scans a package that they have already whether its numbers are
/// for 100 g or for 100 ml, if the app does not know. The package is in their
/// hand, so nothing is looked up and nothing guessed.
class PerQuestionPage extends StatefulWidget {
  const PerQuestionPage(
    this.scanning, {
    super.key,
    required this.food,
    required this.name,
  });

  final Scanning scanning;
  final Food food;
  final String name;

  @override
  State<PerQuestionPage> createState() => _PerQuestionPageState();
}

class _PerQuestionPageState extends State<PerQuestionPage>
    with Saving<PerQuestionPage> {
  Future<void> _say({required bool isMillilitres}) async {
    if (isHasty) return;
    late final Food labelled;
    final isKept = await save(
      () async => labelled = await widget.scanning.pages.ownFoods.foods.label(
        widget.food,
        isPer100Millilitres: isMillilitres,
      ),
    );
    if (isKept && mounted) widget.scanning.finish(context, labelled);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      AppPage(
        title: widget.name,
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.perHundredGramsChoice,
            onTap: () => unawaited(_say(isMillilitres: false)),
          ),
          AppButton(
            texts.perHundredMillilitresChoice,
            onTap: () => unawaited(_say(isMillilitres: true)),
          ),
          AppButton(
            texts.dontKnow,
            kind: ButtonKind.quiet,
            onTap: () {
              if (!isHasty && !isSaving) {
                widget.scanning.finish(context, widget.food);
              }
            },
          ),
        ],
        children: [
          AppHeading(texts.whichOnPackage, isLive: true),
          AppText(texts.whichOnPackageText, AppTextStyle.lead),
          AppText(
            texts.millilitresAsGrams,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        ],
      ),
    );
  }
}
