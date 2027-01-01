// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/eating.dart';
import '../app/gym_view.dart';
import '../app/pots.dart';
import '../app/shown_day.dart';
import '../app/targets.dart';
import '../app/theme.dart';
import '../data/day_store.dart';
import '../domain/calendar.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/pot.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/steady_place.dart';
import '../widgets/target_box.dart';
import '../widgets/waiting_page.dart';
import 'add_eaten_page.dart';
import 'eating_pages.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'saving.dart';
import 'target_parts.dart';

/// The tab with what was eaten today, or on an earlier day, added up. From here
/// something is logged and corrected. Nothing in the app asks anybody to come here.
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

  /// The day that the page showed last.
  late String _date = _day.date;

  ShownDay get _day => widget.pages.day;
  Eating get _eating => widget.pages.eating;
  Pots get _pots => widget.pages.pots;
  Targets get _targets => widget.pages.targets;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onShow: _follow,
      onResume: _follow,
      onHide: () => _timer?.cancel(),
    );
    _day.addListener(_onDay);
    _wait();
  }

  @override
  void didUpdateWidget(DayPage old) {
    super.didUpdateWidget(old);
    if (widget.isShown != old.isShown) _beginVisit();
  }

  void _onDay() {
    if (_day.date == _date) return;
    _date = _day.date;
    // "Undo" would take back something of a day that is no longer shown.
    setState(_beginVisit);
    beginHasty();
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
    _day.removeListener(_onDay);
    _lifecycle.dispose();
    super.dispose();
  }

  /// "Today" becomes another day while the app is open, or while it was not in
  /// front.
  void _follow() {
    if (_day.follow()) _pots.beginDay();
    _wait();
  }

  /// Until midnight, but never longer than a minute: the clock can be put
  /// forward, and the phone can come into another time zone.
  void _wait() {
    _timer?.cancel();
    final now = _day.now().toLocal();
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

  /// Not held up by haste: whoever goes back three days taps three times.
  void _goTo(String day) {
    if (isSaving) return;
    unawaited(_day.open(day, isFromWeeks: _day.isFromWeeks));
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
    listenable: Listenable.merge([_day, _pots, _eating, _targets]),
    builder: (context, _) =>
        _day.wasLoaded && _pots.isLoaded && _targets.isLoaded
        ? _page(context)
        : WaitingPage(title: AppTexts.of(context).today),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final day = _day.day;
    final date = dateOf(_day.date), today = dateOf(_day.today);
    final isToday = _day.isToday;
    final isGym = GymView.of(context);
    final target = _targets.on(_day.date);
    return AppPage(
      title: isToday ? texts.today : texts.dayName(date, today: today),
      subtitle: texts.belowDayName(date, today: today),
      topic: _day.date,
      tools: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          StepButton(
            AppIcons.back,
            label: texts.dayBefore,
            onTap: _day.date.compareTo(firstDay) > 0
                ? () => _goTo(dayAfter(_day.date, -1))
                : null,
          ),
          const SizedBox(width: AppSizes.smallGap),
          StepButton(
            AppIcons.next,
            label: texts.dayAfter,
            onTap: isToday || _day.isToCome
                ? null
                : () => _goTo(dayAfter(_day.date)),
          ),
          IconAction(
            AppIcons.bars,
            label: texts.weeks,
            onTap: () => _open(() => widget.pages.openWeeks(context)),
          ),
        ],
      ),
      notice: _notice(),
      foot: isToday ? [_add(texts.ateSomething)] : _earlierFoot(texts),
      children: [
        KeptHeight(
          key: ValueKey(_visit),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppSizes.gap,
            children: [
              if (!_day.isLoaded)
                // The next moment it is. The title and its arrows stay.
                const SizedBox.shrink()
              else if (day == null)
                ..._unread(
                  isToday ? texts.dayUnread : texts.earlierUnread,
                  _day.load,
                )
              else if (day.entries.isEmpty)
                ...isToday ? _empty(texts, day) : _emptyEarlier(texts)
              else ...[
                if (_day.isToCome) AppNote(texts.dayToCome),
                if (target != null && target.hasDay)
                  DayTargetBox(
                    day.total,
                    protein: day.wholeOf(Nutrient.protein),
                    target: target,
                    isToday: isToday,
                  )
                else
                  ValuesBox(
                    isGym ? _gymTotal(day) : day.total,
                    chart: day.withoutNumbers,
                    label: isToday ? texts.eatenSoFar : texts.eatenOnDay,
                  ),
                if (day.numbers.isNotEmpty)
                  AppNote(
                    day.numbers.length == 1
                        ? texts.withoutNumber(day.numbers.single.name)
                        : texts.withoutNumbers(day.numbers.length),
                  ),
                _entries(texts, day, isGym: isGym),
              ],
            ],
          ),
        ),
        // Only for somebody who has cooked ahead, and not on an earlier day:
        // it is what is left now.
        if (isToday && (_pots.problem != null || _pots.left > Portions.none))
          AppRow(
            texts.cookedAhead,
            icon: AppIcons.pot,
            text: _pots.problem == null
                ? texts.portionsLeft(_pots.left.number)
                : null,
            onTap: () => _open(() => unawaited(_openPots())),
          ),
        if (isToday)
          TargetRow(
            _targets,
            isLast: true,
            onOpen: () => _open(() => widget.pages.openTarget(context)),
          )
        else if (_targets.problem != null)
          AppNote(texts.targetsUnread, icon: AppIcons.warning, isWarning: true),
      ],
    );
  }

  Widget _add(String text) => AppButton(
    text,
    onTap: () => _open(() => widget.pages.openAddEaten(context)),
  );

  List<Widget> _earlierFoot(AppTexts texts) {
    final back = AppButton(
      texts.today,
      kind: ButtonKind.secondary,
      onTap: () {
        if (!isSaving && !isHasty) unawaited(_day.openToday());
      },
    );
    if (_day.isToCome) return [back];
    final add = _add(texts.addToThisDay);
    if (context.hasLargeText) return [add, back];
    return [
      Row(
        spacing: AppSizes.smallGap,
        children: [
          Expanded(child: back),
          Expanded(flex: 2, child: add),
        ],
      ),
    ];
  }

  /// What was just done, with the way back. It moves nothing on the page.
  /// If "Undo" could not be stored, it stays for another try.
  Widget? _notice() {
    final problem = saveProblem;
    final news = switch (_eating.news) {
      final news? => _News(
        news,
        today: _day.today,
        onUndo: (it) => unawaited(_undo(it)),
      ),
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

  List<Widget> _emptyEarlier(AppTexts texts) => [
    const SizedBox(height: AppSizes.gap),
    AppHeading(texts.nothingThatDay),
    if (!_day.isToCome)
      AppText(
        texts.forgotSomething,
        AppTextStyle.body,
        color: context.colors.muted,
      ),
  ];

  Widget _entries(AppTexts texts, Day day, {required bool isGym}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppHeading(
        _day.isToday ? texts.eatenToday : texts.eatenThatDay,
        style: AppTextStyle.sectionTitle,
      ),
      for (final (i, it) in day.entries.indexed)
        AppRow(
          key: ValueKey(it.id),
          it.name,
          text: _origin(texts, it, isGym: isGym),
          trailing: ConstrainedBox(
            // Beside the name it takes no more than this.
            constraints: BoxConstraints(
              maxWidth: context.hasLargeText ? 1000 : 120,
            ),
            child: isGym && it.kind != DayEntryKind.number
                ? _GymEntry(it.nutrients)
                : AppText(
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

/// The sum in the gym view. Its first number has nothing beside it that says
/// what is left out, so the protein is "at least" as soon as an entry has
/// calories only.
Nutrients _gymTotal(Day day) => Nutrients({
  for (final it in day.total.nutrients) it: day.total[it],
  Nutrient.protein: day.wholeOf(Nutrient.protein),
});

/// Right of the name in the gym view.
class _GymEntry extends StatelessWidget {
  const _GymEntry(this.nutrients);

  final Nutrients nutrients;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isLarge = context.hasLargeText;
    final align = isLarge ? null : TextAlign.end;
    return Column(
      crossAxisAlignment: isLarge
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        AppText(
          toBeginningOfSentenceCase(texts.proteinIn(nutrients)),
          AppTextStyle.label,
          align: align,
        ),
        AppText(
          texts.values(nutrients, isGym: false),
          AppTextStyle.rowText,
          color: context.colors.muted,
          align: align,
        ),
      ],
    );
  }
}

/// When it was eaten, and how much of it.
String _origin(AppTexts texts, DayEntry entry, {required bool isGym}) => [
  entry.time,
  if (entry.kind == DayEntryKind.number)
    texts.caloriesOnly
  else if (eatenAmount(texts, entry.eaten, isGym: isGym) case final amount?)
    entry.kind == DayEntryKind.pot ? texts.fromAhead(amount) : amount,
].join(', ');

/// Says what was just done with an entry. "Undo" stands beside it as long as it
/// can be taken back.
class _News extends StatelessWidget {
  const _News(this.news, {required this.today, required this.onUndo});

  final DayNews news;

  /// The calendar day.
  final String today;
  final void Function(Future<void> Function() undo) onUndo;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final text = switch (news.deed) {
      DayDeed.added => texts.newsAdded(news.name),
      DayDeed.removed => texts.newsRemoved(news.name),
      DayDeed.takenBack => texts.newsTakenBack(news.name),
      DayDeed.putBack => texts.newsPutBack(news.name),
      DayDeed.moved => texts.newsMoved(news.name),
    };
    final said = Semantics(
      liveRegion: true,
      child: AppText(switch (news.day) {
        final day? => texts.newsOnDay(
          text,
          texts.shortDay(dateOf(day), today: dateOf(today)),
        ),
        null => text,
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
