// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/pots.dart';
import '../app/theme.dart';
import '../app/today.dart';
import '../data/day_store.dart';
import '../data/pot_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/pot.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/waiting_page.dart';
import 'eating.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'saving.dart';

/// The tab with what was eaten today, added up, and what is left of what was
/// cooked ahead. Nothing in the app asks anybody to come here.
class DayPage extends StatefulWidget {
  const DayPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<DayPage> with Saving, EatingFromPots {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  Today get _today => widget.pages.today;

  @override
  Pots get pots => widget.pages.pots;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: _follow,
      onResume: _follow,
      onHide: () => _timer?.cancel(),
    );
    _wait();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  /// "Today" becomes another day while the app is open, or while it was not in
  /// front.
  void _follow() {
    unawaited(_today.follow());
    _wait();
  }

  /// Until midnight, but never longer than a minute: the clock can be put
  /// forward, and the phone can come into another time zone.
  void _wait() {
    _timer?.cancel();
    final now = _today.now().toLocal();
    final left = DateTime(now.year, now.month, now.day + 1).difference(now);
    const longest = Duration(minutes: 1);
    _timer = Timer(left < longest ? left : longest, _follow);
  }

  void _openPots() {
    if (isSaving || isHasty) return;
    forgetProblem();
    widget.pages.openPots(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_today, pots]),
    builder: (context, _) => _today.isLoaded && pots.isLoaded
        ? _page(context)
        : WaitingPage(title: AppTexts.of(context).today),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final day = _today.day;
    // As on the page of all pots: one that has just become empty stays with its
    // "Undo", and old numbers are not shown if reading failed.
    final shown = pots.problem != null
        ? const <Pot>[]
        : [...pots.all.where((it) => !it.isEmpty || pots.isRecent(it))];
    return AppPage(
      title: texts.today,
      children: [
        if (day == null)
          ..._unread(texts.dayUnread, _today.load)
        else if (day.entries.isEmpty)
          ..._empty(texts, day, hasPots: shown.isNotEmpty)
        else
          ValuesBox(day.total, label: texts.eatenSoFar),
        if (pots.problem != null)
          ..._unread(texts.potsUnread, pots.load)
        else if (shown.isNotEmpty)
          _cookedAhead(texts, shown),
        if (day != null && day.entries.isNotEmpty) _entries(texts, day),
      ],
    );
  }

  List<Widget> _unread(String text, Future<void> Function() load) => [
    Semantics(
      liveRegion: true,
      child: AppNote(text, icon: AppIcons.warning, isWarning: true),
    ),
    AppButton(
      AppTexts.of(context).tryAgain,
      kind: ButtonKind.secondary,
      onTap: () => unawaited(load()),
    ),
  ];

  List<Widget> _empty(AppTexts texts, Day day, {required bool hasPots}) => [
    const SizedBox(height: AppSizes.gap),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: AppIcon(
        AppIcons.day,
        size: AppSizes.bigIcon,
        color: context.colors.accent,
      ),
    ),
    AppHeading(texts.nothingEaten),
    AppText(texts.dayNotNeeded, AppTextStyle.lead, color: context.colors.muted),
    AppText(
      hasPots ? texts.dayFromPots : texts.dayWithoutPots,
      AppTextStyle.body,
      color: context.colors.muted,
    ),
    if (day.hasOthers)
      AppText(
        texts.otherDaysStay,
        AppTextStyle.body,
        color: context.colors.muted,
      ),
  ];

  /// Above the entries: each portion adds an entry, and the buttons must not
  /// move away under the finger, or a tap would take from another pot.
  Widget _cookedAhead(AppTexts texts, List<Pot> shown) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppRow(
        texts.cookedAhead,
        icon: AppIcons.pot,
        text: pots.left > Portions.none
            ? texts.portionsLeft(pots.left.number)
            : texts.nothingLeft,
        onTap: _openPots,
      ),
      for (final pot in shown)
        _PotRow(
          pot,
          key: ValueKey(pot.id),
          onEatOne: () => eatOne(pot),
          recent: switch (pots.recentOf(pot)) {
            final change? => UndoRow(change, onTap: () => undo(pot, change)),
            null => null,
          },
          problem: problemOf(pot),
        ),
    ],
  );

  Widget _entries(AppTexts texts, Day day) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppHeading(texts.eatenToday, style: AppTextStyle.sectionTitle),
      for (final (i, it) in day.entries.indexed)
        AppRow(
          key: ValueKey(it.id),
          it.name,
          text: _origin(texts, it),
          trailing: ConstrainedBox(
            // Beside the name it takes no more than this.
            constraints: BoxConstraints(
              maxWidth: context.hasLargeText ? 1000 : 120,
            ),
            child: AppText(
              texts.shownServing(it.nutrients, Nutrient.calories),
              AppTextStyle.label,
              align: context.hasLargeText ? null : TextAlign.end,
            ),
          ),
          isLast: i == day.entries.length - 1,
        ),
    ],
  );
}

/// When it was eaten, and how much of what. Step M5.3 of docs/BUILD_PLAN.md adds
/// the words for what it lets people log.
String _origin(AppTexts texts, DayEntry entry) => switch (entry.kind) {
  DayEntryKind.pot when entry.unit == PotStore.portionUnit =>
    switch (entry.amount) {
      final amount? =>
        '${entry.time}, ${texts.fromAhead(texts.portions(amount))}',
      null => entry.time,
    },
  _ => entry.time,
};

/// A cooked pot in one row. Only the button takes a portion: whoever taps the
/// name may just want to look.
class _PotRow extends StatelessWidget {
  const _PotRow(
    this.pot, {
    super.key,
    required this.onEatOne,
    required this.recent,
    required this.problem,
  });

  final Pot pot;
  final VoidCallback onEatOne;
  final Widget? recent;
  final Widget? problem;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    final calories = switch (pot.meal) {
      final meal? => roundForDisplay(
        meal.portion[Nutrient.calories],
        Nutrient.calories,
        ShownFor.serving,
      ),
      // Not read for one that is empty.
      null => null,
    };
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppText(pot.name, AppTextStyle.rowTitle),
        Semantics(
          liveRegion: true,
          child: AppText(
            [
              pot.isEmpty
                  ? texts.nothingLeft
                  : texts.leftCount(pot.left.number),
              ?switch (calories) {
                null => null,
                ShownUnknown() => texts.caloriesUnknownInside,
                final shown => texts.caloriesPerPortion(
                  texts.shownAmount(shown, Nutrient.calories.unit),
                ),
              },
            ].join(', '),
            AppTextStyle.rowText,
            color: colors.muted,
          ),
        ),
      ],
    );
    final button = AppButton(
      texts.ateOne,
      label: texts.ateOneOf(pot.name),
      kind: ButtonKind.secondary,
      isAccent: true,
      onTap: onEatOne,
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.line, width: AppSizes.line),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.smallGap,
        children: [
          if (pot.isEmpty)
            head
          else if (context.hasLargeText) ...[
            head,
            button,
          ] else
            Row(
              children: [
                Expanded(flex: 3, child: head),
                const SizedBox(width: AppSizes.gap),
                Expanded(flex: 2, child: button),
              ],
            ),
          ?recent,
          ?problem,
        ],
      ),
    );
  }
}
