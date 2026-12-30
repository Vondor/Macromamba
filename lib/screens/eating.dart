// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/pots.dart';
import '../app/theme.dart';
import '../data/pot_store.dart';
import '../domain/pot.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'pot_page.dart';
import 'saving.dart';

/// "I ate one" and "Undo", for each page that has them beside a pot. They act
/// at once, one at a time.
mixin EatingFromPots<T extends StatefulWidget> on Saving<T> {
  /// The pot that [saveProblem] is about.
  String? _tried;

  Pots get pots;

  Future<void> _change(Pot pot, Future<void> Function() change) async {
    if (isSaving || isHasty) return;
    _tried = pot.id;
    await save(change);
    // A second quick tap would take another one.
    if (mounted) beginHasty();
  }

  void eatOne(Pot pot) {
    if (isSaving || isHasty) return;
    if (Portions.one > pot.left) {
      return openPage(
        context,
        MoreThanLeftPage(
          pot: pot,
          pots: pots,
          kind: PotChangeKind.eaten,
          portions: Portions.one,
        ),
      );
    }
    unawaited(
      _change(pot, () => pots.take(pot, PotChangeKind.eaten, Portions.one)),
    );
  }

  void undo(Pot pot, PotChange change) =>
      unawaited(_change(pot, () => pots.undo(pot, change)));

  /// Before something else is done: what did not work here is over then.
  void forgetProblem() => setState(() => saveProblem = null);

  /// Stands below the buttons of [pot].
  Widget? problemOf(Pot pot) => switch (saveProblem) {
    final problem? when _tried == pot.id => NotSavedNote(problem),
    _ => null,
  };
}

/// What was just done with a pot, and the way back.
class UndoRow extends StatelessWidget {
  const UndoRow(this.change, {super.key, required this.onTap});

  final PotChange change;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    return Tappable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.touch),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppSizes.gap,
                  children: [
                    AppText(
                      potChangeText(texts, change),
                      AppTextStyle.note,
                      color: colors.muted,
                    ),
                    AppText(
                      texts.takeBack,
                      AppTextStyle.label,
                      color: colors.accent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
