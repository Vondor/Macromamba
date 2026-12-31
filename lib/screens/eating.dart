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
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/steady_place.dart';
import 'pot_page.dart';
import 'saving.dart';

/// "I ate one" and "Undo", for each page that has them beside a pot. They act
/// at once, one at a time.
mixin EatingFromPots<T extends StatefulWidget> on Saving<T> {
  Pots get pots;

  Future<void> _change(Future<void> Function() change) async {
    if (isSaving || isHasty) return;
    await save(change);
    // A second quick tap would take another one.
    if (mounted) beginHasty();
  }

  void eatOne(Pot pot) {
    if (isSaving || isHasty) return;
    if (Portions.one > pot.left) {
      unawaited(
        openPage(
          context,
          MoreThanLeftPage(
            pot: pot,
            pots: pots,
            kind: PotChangeKind.eaten,
            portions: Portions.one,
          ),
        ),
      );
      return;
    }
    unawaited(_change(() => pots.take(pot, PotChangeKind.eaten, Portions.one)));
  }

  void undo(Pot pot, PotChange change) =>
      unawaited(_change(() => pots.undo(pot, change)));

  /// Before something else is done: what did not work here is over then.
  void forgetProblem() => setState(() => saveProblem = null);

  /// For [AppPage.notice]: beside its pot it would move the others.
  Widget? get problemNote => switch (saveProblem) {
    final problem? => NotSavedNote(problem),
    null => null,
  };
}

/// The grey text of a pot. After something was done with the pot, that and the
/// way back stand in the place of its last part, so that no button of another
/// pot moves. Tapping any of it takes the change back.
class PotText extends StatelessWidget {
  const PotText(
    this.pot, {
    super.key,
    required this.style,
    required this.head,
    required this.rest,
    required this.recent,
    required this.onUndo,
  });

  final Pot pot;
  final AppTextStyle style;

  /// Stays.
  final String head;
  final String? rest;

  /// What was just done with it.
  final PotChange? recent;
  final void Function(PotChange change) onUndo;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    String eaten(num portions) => texts.eatenNote(texts.portions(portions));
    return SteadyPlace(
      others: [
        // What "I ate one" leads to.
        for (final portions in {
          1,
          if (!pot.isEmpty && pot.left < Portions.one) pot.left.number,
        })
          _undo(context, eaten(portions), null),
      ],
      child: switch (recent) {
        final change? => _undo(
          context,
          potChangeText(texts, change),
          () => onUndo(change),
        ),
        null => _atLeastTouch(
          key: const ValueKey('text'),
          Semantics(
            liveRegion: true,
            child: AppText(
              [head, ?rest].join('\n'),
              style,
              color: context.colors.muted,
            ),
          ),
        ),
      },
    );
  }

  Widget _undo(BuildContext context, String done, VoidCallback? onTap) {
    final colors = context.colors;
    return Tappable(
      key: ValueKey(done),
      onTap: onTap ?? () {},
      child: _atLeastTouch(
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppText(head, style, color: colors.muted),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                children: [
                  AppText(done, style, color: colors.muted),
                  AppText(
                    AppTexts.of(context).takeBack,
                    AppTextStyle.label,
                    color: colors.accent,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _atLeastTouch(Widget text, {Key? key}) => ConstrainedBox(
    key: key,
    constraints: const BoxConstraints(
      minHeight: AppSizes.touch,
      minWidth: AppSizes.touch,
    ),
    child: text,
  );
}

/// The button of [pot] that takes one portion. If that was the last one, its
/// place stays empty.
class EatOneButton extends StatelessWidget {
  const EatOneButton(
    this.pot, {
    super.key,
    this.kind = ButtonKind.primary,
    this.isAccent = false,
    this.isShown,
    required this.onTap,
  });

  final Pot pot;
  final ButtonKind kind;
  final bool isAccent;

  /// If null, it is there as long as something is left. For an earlier day the
  /// page decides.
  final bool? isShown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final button = AppButton(
      key: const ValueKey('button'),
      texts.ateOne,
      label: texts.ateOneOf(pot.name),
      kind: kind,
      isAccent: isAccent,
      onTap: onTap,
    );
    return SteadyPlace(
      others: [button],
      child: isShown ?? !pot.isEmpty
          ? button
          : const SizedBox.shrink(key: ValueKey('empty')),
    );
  }
}
