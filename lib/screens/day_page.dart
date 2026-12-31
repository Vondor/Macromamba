// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/eating.dart';
import '../app/pots.dart';
import '../app/theme.dart';
import '../app/today.dart';
import '../data/day_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/pot.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/steady_place.dart';
import '../widgets/waiting_page.dart';
import 'add_eaten_page.dart';
import 'eating_pages.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'saving.dart';

/// The tab with what was eaten today, added up. From here something is logged
/// and corrected. Nothing in the app asks anybody to come here.
class DayPage extends StatefulWidget {
  const DayPage({super.key, required this.pages, this.isShown = true});

  final MealPages pages;

  /// Whether its tab is the open one.
  final bool isShown;

  @override
  State<DayPage> createState() => _DayPageState();
}

class _DayPageState extends State<DayPage> with Saving {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  /// Goes up when the page may have another height.
  var _visit = 0;

  Today get _today => widget.pages.today;
  Eating get _eating => widget.pages.eating;
  Pots get _pots => widget.pages.pots;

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
  void didUpdateWidget(DayPage old) {
    super.didUpdateWidget(old);
    if (widget.isShown != old.isShown) _beginVisit();
  }

  /// Somebody looks at the page anew, or no longer: what was just done or did
  /// not work is over.
  void _beginVisit() {
    _pots.forgetRecent();
    _eating.forgetNews();
    saveProblem = null;
    _visit++;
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
    if (_today.isOver) {
      // "Undo" would take back something of a day that is no longer shown.
      setState(_beginVisit);
      _pots.beginDay();
      beginHasty();
      unawaited(_today.load());
    }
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

  /// Opens a page above this one. What was done before is over then: the page may
  /// undo or change the same. And what stands here may have another height when
  /// it comes back, as nothing is under the finger then.
  void _open(void Function() page) {
    if (isSaving || isHasty) return;
    setState(_beginVisit);
    page();
  }

  Future<void> _openPots() async {
    await widget.pages.openPots(context);
    // Its own changes have been told there.
    if (mounted) setState(_beginVisit);
  }

  Future<void> _undo(Future<void> Function() undo) async {
    if (isSaving || isHasty) return;
    await save(undo);
    if (mounted) beginHasty();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_today, _pots, _eating]),
    builder: (context, _) => _today.isLoaded && _pots.isLoaded
        ? _page(context)
        : WaitingPage(title: AppTexts.of(context).today),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final day = _today.day;
    return AppPage(
      title: texts.today,
      notice: _notice(),
      foot: [
        AppButton(
          texts.ateSomething,
          onTap: () => _open(() => widget.pages.openAddEaten(context)),
        ),
      ],
      children: [
        KeptHeight(
          key: ValueKey(_visit),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.gap,
            children: [
              if (day == null)
                ..._unread(texts.dayUnread, _today.load)
              else if (day.entries.isEmpty)
                ..._empty(texts, day)
              else ...[
                ValuesBox(
                  day.total,
                  chart: day.withoutNumbers,
                  label: texts.eatenSoFar,
                ),
                if (day.numbers.isNotEmpty)
                  AppNote(
                    day.numbers.length == 1
                        ? texts.withoutNumber(day.numbers.single.name)
                        : texts.withoutNumbers(day.numbers.length),
                  ),
                _entries(texts, day),
              ],
            ],
          ),
        ),
        // Only for somebody who has cooked ahead.
        if (_pots.problem != null || _pots.left > Portions.none)
          AppRow(
            texts.cookedAhead,
            icon: AppIcons.pot,
            text: _pots.problem == null
                ? texts.portionsLeft(_pots.left.number)
                : null,
            isLast: true,
            onTap: () => _open(() => unawaited(_openPots())),
          ),
      ],
    );
  }

  /// What was just done, with the way back. It moves nothing on the page.
  /// If "Undo" could not be stored, it stays for another try.
  Widget? _notice() {
    final problem = saveProblem;
    final news = switch (_eating.news) {
      final news? => _News(news, onUndo: (it) => unawaited(_undo(it))),
      null => null,
    };
    if (problem == null) return news;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [NotSavedNote(problem), ?news],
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

  List<Widget> _empty(AppTexts texts, Day day) => [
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
    AppText(texts.dayHow, AppTextStyle.body, color: context.colors.muted),
    if (day.hasOthers)
      AppText(
        texts.otherDaysStay,
        AppTextStyle.body,
        color: context.colors.muted,
      ),
  ];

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
          onTap: () => _open(() => widget.pages.openEntry(context, it)),
        ),
    ],
  );
}

/// When it was eaten, and how much of it.
String _origin(AppTexts texts, DayEntry entry) => [
  entry.time,
  if (entry.kind == DayEntryKind.number)
    texts.caloriesOnly
  else if (eatenAmount(texts, entry.eaten) case final amount?)
    entry.kind == DayEntryKind.pot ? texts.fromAhead(amount) : amount,
].join(', ');

/// Says what was just done with an entry. "Undo" stands beside it as long as it
/// can be taken back.
class _News extends StatelessWidget {
  const _News(this.news, {required this.onUndo});

  final DayNews news;
  final void Function(Future<void> Function() undo) onUndo;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final said = Semantics(
      liveRegion: true,
      child: AppText(switch (news.deed) {
        DayDeed.added => texts.newsAdded(news.name),
        DayDeed.removed => texts.newsRemoved(news.name),
        DayDeed.takenBack => texts.newsTakenBack(news.name),
        DayDeed.putBack => texts.newsPutBack(news.name),
      }, AppTextStyle.note),
    );
    final undo = news.undo;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.button),
      child: context.hasLargeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSizes.smallGap,
              children: [said, if (undo != null) _button(texts, undo)],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: said),
                if (undo != null) ...[
                  const SizedBox(width: AppSizes.gap),
                  Expanded(flex: 2, child: _button(texts, undo)),
                ],
              ],
            ),
    );
  }

  Widget _button(AppTexts texts, Future<void> Function() undo) => AppButton(
    texts.takeBack,
    kind: ButtonKind.link,
    onTap: () => onUndo(undo),
  );
}
