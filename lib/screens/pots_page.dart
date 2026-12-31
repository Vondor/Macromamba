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
import '../widgets/steady_place.dart';
import '../widgets/waiting_page.dart';
import 'eating.dart';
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

class _PotsPageState extends State<PotsPage> with Saving, EatingFromPots {
  var _showsEmpty = false;

  @override
  Pots get pots => widget.pots;

  void _open(Pot pot) {
    if (isSaving || isHasty) return;
    forgetProblem();
    openPage(
      context,
      PotPage(id: pot.id, pots: pots, openFoods: widget.pages.openFoods),
    );
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: pots,
      builder: (context, _) => pots.isLoaded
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
    bool isShown(Pot it) => _showsEmpty || !it.isEmpty || pots.isRecent(it);
    // The old numbers may be wrong if reading failed after a change. Whoever
    // sees them would count the same portion twice.
    final all = pots.problem == null ? pots.all : const <Pot>[];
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
          recent: pots.recentOf(shown[i]),
          isRecent: pots.isRecent(shown[i]),
          onEatOne: () => eatOne(shown[i]),
          onOther: () => _open(shown[i]),
          onUndo: (change) => undo(shown[i], change),
        ),
      ),
      notice: problemNote,
      foot: [
        if (hidden > 0)
          AppButton(
            texts.showEmptyPots(hidden),
            kind: ButtonKind.quiet,
            onTap: () => setState(() => _showsEmpty = true),
          ),
      ],
      children: [
        if (pots.problem != null) ...[
          AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(pots.load()),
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
    required this.isRecent,
    required this.onEatOne,
    required this.onOther,
    required this.onUndo,
  });

  final Pot pot;

  /// What was just done with it.
  final PotChange? recent;

  /// Whether something was done with it since the page is open.
  final bool isRecent;
  final VoidCallback onEatOne;
  final VoidCallback onOther;
  final void Function(PotChange change) onUndo;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final day = texts.recentDay(pot.cookedOn, today: DateTime.now());
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(pot.name, AppTextStyle.switchTitle),
        PotText(
          pot,
          style: AppTextStyle.note,
          head: day,
          // Not read for one that is empty.
          rest: switch (pot.meal) {
            null => null,
            final meal => switch (roundForDisplay(
              meal.portion[Nutrient.calories],
              Nutrient.calories,
              ShownFor.serving,
            )) {
              ShownUnknown() => texts.caloriesUnknown,
              final shown => texts.caloriesPerPortion(
                texts.shownAmount(shown, Nutrient.calories.unit),
              ),
            },
          },
          recent: recent,
          onUndo: onUndo,
        ),
      ],
    );
    final isLarge = context.hasLargeText;
    Widget count(String text, {int? days}) => Semantics(
      key: ValueKey((text, days)),
      liveRegion: true,
      child: Column(
        crossAxisAlignment: isLarge
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          AppText(
            text,
            AppTextStyle.switchTitle,
            align: isLarge ? TextAlign.start : TextAlign.end,
          ),
          if (days != null && days > 0)
            AppText(
              texts.enoughForDays(days),
              AppTextStyle.label,
              color: context.colors.accent,
              align: isLarge ? TextAlign.start : TextAlign.end,
            ),
        ],
      ),
    );
    final empty = count(texts.nothingLeft);
    final left = SteadyPlace(
      alignment: isLarge
          ? AlignmentDirectional.topStart
          : AlignmentDirectional.topEnd,
      others: [empty],
      child: pot.isEmpty
          ? empty
          : count(texts.leftCount(pot.left.number), days: pot.daysLeft),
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
        if (pot.isEmpty && !isRecent)
          other
        else
          ButtonPair(EatOneButton(pot, onTap: onEatOne), other),
      ],
    );
  }
}
