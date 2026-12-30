// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/pots.dart';
import '../app/theme.dart';
import '../data/pot_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/pot.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/portions_bar.dart';
import '../widgets/waiting_page.dart';
import 'meal_pages.dart';
import 'pot_page.dart';
import 'saving.dart';

/// What was cooked ahead and how much of it is left, the oldest in front.
class PotsPage extends StatefulWidget {
  const PotsPage({super.key, required this.pots, required this.pages});

  /// The name of its route, for the way back to it.
  static const name = 'pots';

  final Pots pots;
  final MealPages pages;

  @override
  State<PotsPage> createState() => _PotsPageState();
}

class _PotsPageState extends State<PotsPage> with Saving {
  /// The pot that [saveProblem] is about.
  String? _tried;
  var _showsEmpty = false;

  Pots get _pots => widget.pots;

  @override
  void dispose() {
    _pots.forgetRecent();
    super.dispose();
  }

  Future<void> _change(Pot pot, Future<void> Function() change) async {
    if (isSaving || isHasty) return;
    _tried = pot.id;
    await save(change);
    // A second quick tap would take another one.
    if (mounted) beginHasty();
  }

  void _eatOne(Pot pot) {
    if (isSaving || isHasty) return;
    if (Portions.one > pot.left) {
      return openPage(
        context,
        MoreThanLeftPage(
          pot: pot,
          pots: _pots,
          kind: PotChangeKind.eaten,
          portions: Portions.one,
        ),
      );
    }
    unawaited(
      _change(pot, () => _pots.take(pot, PotChangeKind.eaten, Portions.one)),
    );
  }

  void _open(Pot pot) {
    if (isSaving || isHasty) return;
    // What did not work here is over once something else is done.
    setState(() => saveProblem = null);
    openPage(
      context,
      PotPage(id: pot.id, pots: _pots, openFoods: widget.pages.openFoods),
    );
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: _pots,
      builder: (context, _) => _pots.isLoaded
          ? _page(context)
          : WaitingPage(
              title: AppTexts.of(context).cookedAhead,
              onBack: goBack,
            ),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    // One that has just become empty stays, or its "Undo" would go with it.
    bool isShown(Pot it) => _showsEmpty || !it.isEmpty || _pots.isRecent(it);
    // The old numbers may be wrong if reading failed after a change. Whoever
    // sees them would count the same portion twice.
    final all = _pots.problem == null ? _pots.all : const <Pot>[];
    final shown = [...all.where(isShown)];
    final hidden = all.length - shown.length;
    return AppPage(
      title: texts.cookedAhead,
      onBack: goBack,
      list: SliverList.separated(
        itemCount: shown.length,
        separatorBuilder: (_, _) => const SizedBox(height: AppSizes.gap),
        itemBuilder: (context, i) => _PotBox(
          shown[i],
          key: ValueKey(shown[i].id),
          recent: _pots.recentOf(shown[i]),
          onEatOne: () => _eatOne(shown[i]),
          onOther: () => _open(shown[i]),
          onUndo: (change) =>
              unawaited(_change(shown[i], () => _pots.undo(shown[i], change))),
          problem: switch (saveProblem) {
            final problem? when _tried == shown[i].id => NotSavedNote(problem),
            _ => null,
          },
        ),
      ),
      foot: [
        if (hidden > 0)
          AppButton(
            texts.showEmptyPots(hidden),
            kind: ButtonKind.quiet,
            onTap: () => setState(() => _showsEmpty = true),
          ),
      ],
      children: [
        if (_pots.problem != null) ...[
          AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_pots.load()),
          ),
        ] else if (shown.isEmpty) ...[
          const SizedBox(height: AppSizes.page),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.pot,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          AppHeading(texts.nothingAhead),
          AppText(texts.nothingAheadText, AppTextStyle.lead),
        ],
      ],
    );
  }
}

class _PotBox extends StatelessWidget {
  const _PotBox(
    this.pot, {
    super.key,
    required this.recent,
    required this.onEatOne,
    required this.onOther,
    required this.onUndo,
    required this.problem,
  });

  final Pot pot;

  /// What was just done with it.
  final PotChange? recent;
  final VoidCallback onEatOne;
  final VoidCallback onOther;
  final void Function(PotChange change) onUndo;
  final Widget? problem;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final day = texts.recentDay(pot.cookedOn, today: DateTime.now());
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(pot.name, AppTextStyle.switchTitle),
        AppText(
          [
            day,
            // Not read for one that is empty.
            if (pot.meal case final meal?)
              switch (roundForDisplay(
                meal.portion[Nutrient.calories],
                Nutrient.calories,
                ShownFor.serving,
              )) {
                ShownUnknown() => texts.caloriesUnknown,
                final shown => texts.caloriesPerPortion(
                  texts.shownAmount(shown, Nutrient.calories.unit),
                ),
              },
          ].join('\n'),
          AppTextStyle.note,
          color: colors.muted,
        ),
      ],
    );
    final left = Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: context.hasLargeText
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          AppText(
            pot.isEmpty ? texts.nothingLeft : texts.leftCount(pot.left.number),
            AppTextStyle.switchTitle,
            align: context.hasLargeText ? TextAlign.start : TextAlign.end,
          ),
          if (pot.daysLeft case final days? when days > 0)
            AppText(
              texts.enoughForDays(days),
              AppTextStyle.label,
              color: colors.accent,
              align: context.hasLargeText ? TextAlign.start : TextAlign.end,
            ),
        ],
      ),
    );
    final other = AppButton(
      texts.otherChange,
      label: texts.otherChangeOf(pot.name),
      kind: ButtonKind.secondary,
      onTap: onOther,
    );
    return AppBox(
      children: [
        if (context.hasLargeText) ...[
          head,
          left,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: head),
              const SizedBox(width: AppSizes.gap),
              Expanded(
                flex: 2,
                child: Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: left,
                ),
              ),
            ],
          ),
        PortionsBar(
          left: pot.left,
          all: pot.portions,
          label: pot.left > pot.portions
              ? texts.portionsLeft(pot.left.number)
              : texts.portionsLeftOf(pot.left.number, pot.portions.number),
        ),
        const SizedBox.shrink(),
        if (pot.isEmpty)
          other
        else
          ButtonPair(
            AppButton(
              texts.ateOne,
              label: texts.ateOneOf(pot.name),
              onTap: onEatOne,
            ),
            other,
          ),
        if (recent case final change?)
          Tappable(
            onTap: () => onUndo(change),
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
          ),
        ?problem,
      ],
    );
  }
}
