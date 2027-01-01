// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/gym_view.dart';
import '../app/shown_day.dart';
import '../app/theme.dart';
import '../data/week.dart';
import '../domain/calendar.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/average.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/targets/daily_target.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/target_texts.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/calorie_bars.dart';
import '../widgets/calories_number.dart';
import '../widgets/meal_bar.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'eating_pages.dart';
import 'meal_pages.dart';
import 'saving.dart';

/// How much was eaten per day: one week with its days, and the averages of those
/// before it. It says what was, never whether that is good.
class WeeksPage extends StatefulWidget {
  const WeeksPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<WeeksPage> createState() => _WeeksPageState();
}

class _WeeksPageState extends State<WeeksPage> {
  /// So many weeks before the one in front are in the list, and come with each
  /// "Show more".
  static const _step = 8;

  final _haste = Haste();

  /// The Monday of the week in front.
  late String _week = weekOf(_day.isToCome ? _day.today : _day.date);
  var _listed = _step;

  /// Goes up when a tap further down the page shows another week.
  var _topic = 0;

  /// Those that are read already, by their Monday.
  final _weeks = <String, Week>{};
  String? _first;

  /// Days after today on which something is logged.
  var _toCome = const <String>[];

  /// The day that was today when they were read.
  String? _readOn;
  var _isRead = false;
  var _isUnread = false;
  var _asked = 0;

  ShownDay get _day => widget.pages.day;
  String get _thisWeek => weekOf(_day.today);

  @override
  void initState() {
    super.initState();
    _day.addListener(_onDay);
    unawaited(_read());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
  }

  @override
  void dispose() {
    _day.removeListener(_onDay);
    _haste.dispose();
    super.dispose();
  }

  /// At midnight a day more counts.
  void _onDay() {
    // The clock was put back.
    if (_week.compareTo(_thisWeek) > 0) {
      setState(() {
        _week = _thisWeek;
        _listed = _step;
      });
    }
    if (_readOn != _day.today) unawaited(_read(isAnew: true));
  }

  /// The Mondays of the weeks in the list, the last one in front.
  List<String> get _before => [
    if (_first case final first?)
      for (
        var it = dayAfter(_week, -7);
        it.compareTo(weekOf(first)) >= 0;
        it = dayAfter(it, -7)
      )
        it,
  ];

  /// Reads the weeks that the page needs and does not have, or all it needs.
  Future<void> _read({bool isAnew = false}) async {
    final asked = ++_asked;
    final today = _day.today;
    try {
      final first = await _day.readFirst();
      final toCome = await _day.readToCome();
      final to = _week;
      // Not before the first one, unless it is that week which is open.
      var from = dayAfter(to, -7 * _listed);
      if (first != null && weekOf(first).compareTo(from) > 0) {
        from = weekOf(first);
      }
      if (from.compareTo(to) > 0) from = to;
      final isKnown =
          !isAnew && _weeks.containsKey(from) && _weeks.containsKey(to);
      final read = first == null || isKnown
          ? const <String, Week>{}
          : await _day.readWeeks(from, to);
      if (asked != _asked || !mounted) return;
      setState(() {
        _first = first;
        _toCome = toCome;
        if (isAnew) _weeks.clear();
        _weeks.addAll(read);
        _readOn = today;
        _isRead = true;
        _isUnread = false;
      });
    } catch (_) {
      if (asked != _asked || !mounted) return;
      setState(() {
        _isRead = true;
        _isUnread = true;
      });
    }
  }

  /// Not held up by haste: whoever goes back three weeks taps three times.
  void _goTo(String week, {bool isFurtherDown = false}) {
    setState(() {
      _week = week;
      _listed = _step;
      if (isFurtherDown) {
        _topic++;
        _haste.begin();
      }
    });
    unawaited(_read());
  }

  void _open(String day) {
    if (_haste.isActive) return;
    unawaited(
      _day.open(day, isFromWeeks: true, isToCome: _toCome.contains(day)),
    );
    closeToFirst(context);
  }

  void _openMonth() {
    if (!_haste.isActive) widget.pages.openMonth(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.pages.targets,
    builder: (context, _) => LayoutBuilder(builder: _page),
  );

  Widget _page(BuildContext context, BoxConstraints place) {
    final texts = AppTexts.of(context);
    void back() => closePage(context);
    if (!_isRead) return WaitingPage(title: texts.weeks, onBack: back);
    final month = IconAction(
      AppIcons.day,
      label: texts.goToDay,
      onTap: _openMonth,
    );
    if (_first == null && !_isUnread) return _nothing(texts, month);
    const least = 7 * AppSizes.touch;
    final margin = place.maxWidth - 2 * AppSizes.page < least
        ? AppSizes.narrowPage
        : AppSizes.page;
    final hasColumns =
        !context.hasLargeText && place.maxWidth - 2 * margin >= least;
    final week = _weeks[_week];
    return AppPage(
      title: texts.weeks,
      onBack: back,
      action: month,
      topic: _topic,
      margin: hasColumns ? margin : AppSizes.page,
      children: [
        _arrows(texts),
        if (_isUnread) ...[
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.weeksUnread,
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_read()),
          ),
        ] else if (week != null) ...[
          _average(texts, week),
          _days(texts, week, hasColumns: hasColumns),
          if (_toCome.isNotEmpty) _daysToCome(texts),
          if (_before.isNotEmpty) _list(texts),
        ],
      ],
    );
  }

  /// Before the first entry: no empty chart and no 0.
  Widget _nothing(AppTexts texts, IconAction month) => AppPage(
    title: texts.weeks,
    onBack: () => closePage(context),
    action: month,
    isCentered: true,
    foot: [
      AppButton(
        texts.goToToday,
        onTap: () {
          if (_haste.isActive) return;
          unawaited(_day.openToday());
          closeToFirst(context);
        },
      ),
    ],
    children: [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: AppIcon(
          AppIcons.bars,
          size: AppSizes.bigIcon,
          color: context.colors.accent,
        ),
      ),
      AppHeading(texts.nothingEaten),
      AppText(texts.weeksLater, AppTextStyle.lead, color: context.colors.muted),
      AppText(texts.logNothing, AppTextStyle.lead, color: context.colors.muted),
      if (_toCome.isNotEmpty) _daysToCome(texts),
    ],
  );

  /// Somebody logged them while the phone's clock was ahead. No other page leads
  /// there.
  Widget _daysToCome(AppTexts texts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppHeading(texts.daysToCome, style: AppTextStyle.sectionTitle),
      const SizedBox(height: AppSizes.smallGap),
      AppNote(texts.daysToComeText),
      for (final day in _toCome)
        AppRow(
          texts.dayNameAndDate(dateOf(day), today: dateOf(_day.today)),
          isLast: day == _toCome.last,
          onTap: () => _open(day),
        ),
    ],
  );

  String _range(AppTexts texts, String week) =>
      texts.weekRange(dateOf(week), today: dateOf(_day.today));

  Widget _arrows(AppTexts texts) {
    final ago = daysBetween(_week, _thisWeek) ~/ 7;
    final range = _range(texts, _week);
    final (name, more) = switch (ago) {
      0 => (texts.thisWeek, range),
      1 => (texts.lastWeek, range),
      _ => (range, texts.weeksAgo(ago)),
    };
    final first = _first;
    return SwitchStepper(
      [
        (name, AppTextStyle.boxTitle, isMuted: false),
        (more, AppTextStyle.rowText, isMuted: true),
      ],
      lessLabel: texts.weekBefore,
      moreLabel: texts.weekAfter,
      onLess: first != null && _week.compareTo(weekOf(first)) > 0
          ? () => _goTo(dayAfter(_week, -7))
          : null,
      onMore: _week.compareTo(_thisWeek) < 0
          ? () => _goTo(dayAfter(_week, 7))
          : null,
    );
  }

  /// Over how many days, and whether that is all of them.
  String _over(AppTexts texts, DailyAverage average) => _week == _thisWeek
      ? texts.overDaysWithoutToday(average.days)
      : average.days == 7
      ? texts.overDays(7)
      : texts.overDaysOf(average.days, texts.number(7));

  /// The first number is the protein then, which can be over other days.
  String _overBoth(AppTexts texts, Week week, DailyAverage calories) {
    final protein = week.average(Nutrient.protein)!;
    return protein.days == calories.days
        ? _over(texts, calories)
        : [
            texts.macrosAll(protein.days, texts.protein),
            texts.macrosAll(calories.days, texts.calories),
          ].join('\n');
  }

  Widget _average(AppTexts texts, Week week) {
    final color = context.colors.onHero;
    final average = week.average(Nutrient.calories);
    if (average == null) {
      return AppBox(
        isHero: true,
        children: [
          AppText(texts.averagePerDay, AppTextStyle.note, color: color),
          Semantics(
            container: true,
            liveRegion: true,
            child: AppText(
              switch (week) {
                _ when week.isUnread => texts.noAverage,
                _ when week.monday != _thisWeek => texts.nothingThatDay,
                _ when week.hasToday => texts.averageTomorrow,
                _ => texts.nothingEaten,
              },
              AppTextStyle.pageTitle,
              color: color,
            ),
          ),
        ],
      );
    }
    final values = Nutrients({
      for (final it in [
        Nutrient.calories,
        Nutrient.carbohydrates,
        Nutrient.fat,
        Nutrient.protein,
      ])
        it: week.average(it)!.amount,
    });
    return AppBox(
      isHero: true,
      children: [
        CaloriesNumber(
          values,
          label: texts.averagePerDay,
          shownFor: ShownFor.serving,
          style: AppTextStyle.heroNumber,
          labelColor: color,
          color: color,
        ),
        MacroNumbers(
          carbs: texts.shownServing(values, Nutrient.carbohydrates),
          fat: texts.shownServing(values, Nutrient.fat),
          protein: texts.shownServing(values, Nutrient.protein),
          onHero: true,
        ),
        AppText(
          GymView.of(context)
              ? _overBoth(texts, week, average)
              : _over(texts, average),
          AppTextStyle.note,
          color: color,
        ),
      ],
    );
  }

  /// What of [amount] can be drawn.
  static double? _valueOf(Amount amount) => switch (amount) {
    KnownAmount(:final value) => value,
    AtLeastAmount(:final value) when value > 0 => value,
    TracesAmount() => 0,
    _ => null,
  };

  /// The number alone, as the heading says what it is.
  static String _number(AppTexts texts, Amount amount) =>
      switch (_rounded(amount)) {
        ShownNumber(roundedToZero: false, :final value) => texts.number(value),
        ShownUnknown() => '?',
        // Traces, or less than 1.
        _ => '<1',
      };

  static ShownAmount _rounded(Amount amount) =>
      roundForDisplay(amount, Nutrient.calories, ShownFor.serving);

  /// The same in words, such as "at least 2,310" or "unknown".
  static String _words(AppTexts texts, Amount amount) =>
      switch (_rounded(amount)) {
        ShownUnknown() => texts.unknown,
        ShownNumber(atLeast: true, :final value) => texts.atLeast(
          texts.number(value),
        ),
        _ => _number(texts, amount),
      };

  static String _spokenAmount(AppTexts texts, Amount amount) =>
      switch (_rounded(amount)) {
        ShownUnknown() => texts.caloriesUnknownInside,
        final shown => texts.shownAmount(shown, Nutrient.calories.unit),
      };

  /// The calories that somebody wanted to eat on that day, as it was then.
  TargetAmount? _targetOf(String day) => widget.pages.targets.on(day)?.calories;

  /// What the dashed line is, and from which day on it is another one.
  String? _targetWords(AppTexts texts, Week week) {
    final parts = <String>[];
    TargetAmount? before;
    for (final (i, it) in week.days.indexed) {
      final target = _targetOf(it.day);
      if (target == before) continue;
      final day = texts.shortWeekday(dateOf(it.day));
      parts.add(
        target == null
            ? texts.noTargetFromDay(day)
            : i == 0
            ? texts.kcal(target)
            : texts.targetFromDay(day, texts.kcal(target)),
      );
      before = target;
    }
    return parts.isEmpty ? null : texts.weekTarget(parts.join(', '));
  }

  BarDay _bar(AppTexts texts, Week week, WeekDay it) {
    final date = dateOf(it.day);
    final name = texts.weekdayAndDate(date);
    final value = _valueOf(it.calories);
    final hasEntries = it.state != DayState.today || week.hasToday;
    final (look, shown, words, spoken) = switch (it.state) {
      DayState.toCome => (BarLook.none, '', '', ''),
      DayState.nothing => (
        BarLook.none,
        '–',
        texts.nothingThatDay,
        texts.emptyDay(name),
      ),
      DayState.today when !hasEntries => (
        BarLook.none,
        '–',
        texts.nothingEaten,
        texts.emptyDay(texts.today),
      ),
      DayState.unread => (
        BarLook.none,
        '–',
        texts.notReadable,
        texts.dayAnd(name, texts.notReadable),
      ),
      DayState.today => (
        BarLook.open,
        _number(texts, it.calories),
        _words(texts, it.calories),
        texts.todayUntilNow(_spokenAmount(texts, it.calories)),
      ),
      DayState.complete => (
        BarLook.full,
        _number(texts, it.calories),
        _words(texts, it.calories),
        texts.dayAnd(name, _spokenAmount(texts, it.calories)),
      ),
      DayState.atLeast || DayState.unknown => (
        BarLook.striped,
        _number(texts, it.calories),
        _words(texts, it.calories),
        texts.dayAnd(name, _spokenAmount(texts, it.calories)),
      ),
    };
    final isToday = it.day == _day.today;
    final target = _targetOf(it.day);
    return (
      weekday: isToday ? texts.today : texts.shortWeekday(date),
      date: texts.dayOfMonth(date),
      value: shown,
      words: words,
      bar: (value: value, look: look),
      target: target,
      spoken: it.state == DayState.toCome || target == null
          ? spoken
          : '$spoken, '
                '${texts.spokenTarget(texts.kcal(target, isSpoken: true))}',
      isToday: isToday,
      onTap: it.state == DayState.toCome ? null : () => _open(it.day),
    );
  }

  Widget _days(AppTexts texts, Week week, {required bool hasColumns}) {
    final bars = [for (final it in week.days) _bar(texts, week, it)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.smallGap,
      children: [
        AppHeading(texts.caloriesEachDay, style: AppTextStyle.sectionTitle),
        if (hasColumns) WeekColumns(bars) else WeekRows(bars),
        ..._notes(texts, week),
        AppText(
          texts.tapDay,
          AppTextStyle.rowText,
          color: context.colors.muted,
        ),
      ],
    );
  }

  /// What the bars and the average don't say by themselves.
  List<Widget> _notes(AppTexts texts, Week week) {
    String names(Iterable<String> days) =>
        texts.shortWeekdays(days.map(dateOf));
    Iterable<String> having(DayState state) =>
        week.days.where((it) => it.state == state).map((it) => it.day);
    final open = [...week.incomplete(Nutrient.calories)];
    final nothing = [...having(DayState.nothing)];
    final unread = [...having(DayState.unread)];
    final average = week.average(Nutrient.calories);
    // If there is no complete day, all of them are in the average.
    final isLeftOut = switch (average?.amount) {
      KnownAmount() || TracesAmount() => true,
      _ => false,
    };
    // Those of the three that are counted over other days than the calories.
    final others = <({List<String> open, List<Nutrient> which})>[];
    if (average != null) {
      for (final it in [
        Nutrient.carbohydrates,
        Nutrient.fat,
        Nutrient.protein,
      ]) {
        final days = week.incomplete(it);
        if (listEquals(days, open)) continue;
        // All of it is known, on the same days as at least some calories.
        if (days.isEmpty && !isLeftOut) continue;
        final same = others.where((other) => listEquals(other.open, days));
        if (same.firstOrNull case final other?) {
          other.which.add(it);
        } else {
          others.add((open: days, which: [it]));
        }
      }
    }
    return [
      if (widget.pages.targets.problem != null)
        AppNote(texts.targetsUnread, icon: AppIcons.warning, isWarning: true),
      if (_targetWords(texts, week) case final words?) _Note(null, words),
      if (week.monday == _thisWeek && week.hasToday)
        _Note(BarLook.open, texts.todayNotOver),
      if (open.isNotEmpty)
        _Note(
          BarLook.striped,
          isLeftOut
              ? texts.daysLeftOut(open.length, names(open))
              : texts.daysNotComplete(names(open)),
        ),
      // Of a whole week without entries the box says it already.
      if (nothing.isNotEmpty && nothing.length < 7)
        _Note(BarLook.none, texts.daysNothing(names(nothing))),
      if (unread.isNotEmpty) ...[
        AppNote(
          texts.daysUnread(names(unread)),
          icon: AppIcons.warning,
          isWarning: true,
        ),
        AppButton(
          texts.tryAgain,
          kind: ButtonKind.secondary,
          onTap: () => unawaited(_read(isAnew: true)),
        ),
      ],
      for (final (:open, :which) in others)
        AppNote(_macros(texts, week, open, which)),
    ];
  }

  /// Over which days some of the three are counted, if not over the same as the
  /// calories.
  static String _macros(
    AppTexts texts,
    Week week,
    List<String> open,
    List<Nutrient> which,
  ) {
    final names = [
      for (final it in which)
        switch (it) {
          Nutrient.carbohydrates => texts.carbs,
          Nutrient.fat => texts.fat,
          _ => texts.protein,
        },
    ].join(', ');
    return switch (week.average(which.first)) {
      (amount: KnownAmount() || TracesAmount(), :final days)
          when open.isEmpty =>
        texts.macrosAll(days, names),
      (amount: KnownAmount() || TracesAmount(), :final days) =>
        texts.macrosOver(days, names, texts.shortWeekdays(open.map(dateOf))),
      _ => texts.macrosNotComplete(names),
    };
  }

  /// The average protein of a week in the list, with the number of days if it is
  /// not that of the [calories]. Null without an average.
  static String? _proteinOf(AppTexts texts, Week week, DailyAverage? calories) {
    if (calories == null) return null;
    final (:amount, :days) = week.average(Nutrient.protein)!;
    final shown = toBeginningOfSentenceCase(
      texts.proteinIn(Nutrients({Nutrient.protein: amount})),
    );
    return days == calories.days
        ? shown
        : [
            shown,
            // Inside of the line.
            texts
                .overDays(days)
                .replaceFirstMapped(RegExp('^.'), (it) => it[0]!.toLowerCase()),
          ].join(', ');
  }

  Widget _list(AppTexts texts) {
    final all = _before;
    final shown = all.take(_listed).toList();
    final weeks = [for (final it in shown) ?_weeks[it]];
    final averages = {
      for (final it in weeks) it.monday: it.average(Nutrient.calories),
    };
    final protein = {
      if (GymView.of(context))
        for (final it in weeks)
          it.monday: _proteinOf(texts, it, averages[it.monday]),
    };
    final top = topOf([
      for (final it in averages.values)
        if (it != null) _valueOf(it.amount),
    ]);
    final heading = AppHeading(
      texts.weeksBefore,
      style: AppTextStyle.sectionTitle,
    );
    final unit = AppText(
      texts.unitPerDay,
      AppTextStyle.rowText,
      color: context.colors.muted,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.hasLargeText) ...[
          heading,
          unit,
        ] else
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: heading),
              unit,
            ],
          ),
        for (final it in weeks)
          _WeekRow(
            range: _range(texts, it.monday),
            words: switch (averages[it.monday]) {
              final average? => _words(texts, average.amount),
              null => '–',
            },
            text: switch (averages[it.monday]) {
              final average? => [
                ?protein[it.monday],
                texts.overDays(average.days),
              ].join('\n'),
              null when it.isUnread => texts.notReadable,
              null => texts.nothingThatDay,
            },
            spoken: [
              _range(texts, it.monday),
              if (averages[it.monday] case final average?) ...[
                ?protein[it.monday],
                texts.perDayInside(_spokenAmount(texts, average.amount)),
                texts.overDays(average.days),
              ] else
                it.isUnread ? texts.notReadable : texts.nothingThatDay,
            ].join(', '),
            bar: switch (averages[it.monday]?.amount) {
              null => null,
              final amount => (
                value: _valueOf(amount),
                look: amount is KnownAmount || amount is TracesAmount
                    ? BarLook.full
                    : BarLook.striped,
              ),
            },
            top: top,
            isLast: it == weeks.last && shown.length == all.length,
            onTap: () {
              if (!_haste.isActive) _goTo(it.monday, isFurtherDown: true);
            },
          ),
        if (shown.length < all.length)
          AppRow(
            texts.showAllEaten,
            isLast: true,
            onTap: () {
              if (_haste.isActive) return;
              // The next week comes under the finger.
              _haste.begin();
              setState(() => _listed = math.min(_listed + _step, all.length));
              unawaited(_read());
            },
          ),
      ],
    );
  }
}

/// What a look of a bar means, with a piece of it, or the line of the target if
/// it is null.
class _Note extends StatelessWidget {
  const _Note(this.look, this.text);

  final BarLook? look;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: AppSizes.smallGap,
    children: [
      switch (look) {
        final look? => BarSample(look),
        null => const TargetSample(),
      },
      Expanded(
        child: AppText(text, AppTextStyle.rowText, color: context.colors.muted),
      ),
    ],
  );
}

/// One of the weeks before.
class _WeekRow extends StatelessWidget {
  const _WeekRow({
    required this.range,
    required this.words,
    required this.text,
    required this.spoken,
    required this.bar,
    required this.top,
    required this.isLast,
    required this.onTap,
  });

  final String range;
  final String words;

  /// Over how many days, or why there is no number.
  final String text;
  final String spoken;
  final CalorieBar? bar;
  final double top;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tappable(
    onTap: onTap,
    label: spoken,
    child: LinedRow(
      isLast: isLast,
      child: Row(
        spacing: AppSizes.gap,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                BarHead(range, words),
                if (bar case final bar?) FlatBar(bar, top: top),
                AppText(
                  text,
                  AppTextStyle.rowText,
                  color: context.colors.muted,
                ),
              ],
            ),
          ),
          AppIcon(
            AppIcons.next,
            size: AppSizes.chevron,
            color: context.colors.muted,
          ),
        ],
      ),
    ),
  );
}
