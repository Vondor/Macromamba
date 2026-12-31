// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/shown_day.dart';
import '../app/theme.dart';
import '../domain/calendar.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'meal_pages.dart';
import 'saving.dart';

/// Leads to any day: the days of a month, with a dot where something is logged.
class MonthPage extends StatefulWidget {
  const MonthPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<MonthPage> createState() => _MonthPageState();
}

class _MonthPageState extends State<MonthPage> {
  static const _days = 7;

  final _haste = Haste();
  late String _month = monthOf(_day.date);

  /// Those of [_month] on which something is logged, or null as long as that is
  /// not known.
  Set<String>? _logged;
  var _isUnread = false;

  ShownDay get _day => widget.pages.day;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
  }

  @override
  void dispose() {
    _haste.dispose();
    super.dispose();
  }

  Future<void> _read() async {
    final month = _month;
    Set<String>? logged;
    try {
      logged = await _day.readLogged(daysOfMonth(month));
    } catch (_) {
      // The page says so. Each day can be opened nevertheless.
    }
    if (!mounted || month != _month) return;
    setState(() {
      _logged = logged;
      _isUnread = logged == null;
    });
  }

  void _goTo(String month) {
    if (_haste.isActive) return;
    setState(() {
      _month = month;
      _logged = null;
      _isUnread = false;
    });
    unawaited(_read());
  }

  void _open(String day) {
    if (_haste.isActive) return;
    unawaited(_day.open(day, isFromWeeks: true, isToCome: _isLogged(day)));
    closeToFirst(context);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _day,
    builder: (context, _) => LayoutBuilder(
      builder: (context, place) {
        final texts = AppTexts.of(context);
        const least = _days * AppSizes.touch;
        // Seven days side by side matter more than the margin.
        final margin = place.maxWidth - 2 * AppSizes.page < least
            ? AppSizes.narrowPage
            : AppSizes.page;
        final isGrid =
            !context.hasLargeText && place.maxWidth - 2 * margin >= least;
        final today = _day.today;
        return AppPage(
          title: texts.goToDay,
          onBack: () => closePage(context),
          margin: isGrid ? margin : AppSizes.page,
          children: [
            SwitchStepper(
              [
                (
                  texts.month(dateOf(_month)),
                  AppTextStyle.boxTitle,
                  isMuted: false,
                ),
              ],
              lessLabel: texts.monthBefore,
              moreLabel: texts.monthAfter,
              onLess: _month.compareTo(firstDay) > 0
                  ? () => _goTo(monthAfter(_month, -1))
                  : null,
              onMore: _month.compareTo(monthOf(today)) < 0
                  ? () => _goTo(monthAfter(_month))
                  : null,
            ),
            if (_isUnread)
              Semantics(
                liveRegion: true,
                child: AppNote(
                  texts.monthUnread,
                  icon: AppIcons.warning,
                  isWarning: true,
                ),
              ),
            if (isGrid) ...[
              _grid(texts, today),
              Row(
                spacing: AppSizes.smallGap,
                children: [
                  const _Dot(),
                  Expanded(
                    child: AppText(
                      texts.somethingLogged,
                      AppTextStyle.rowText,
                      color: context.colors.muted,
                    ),
                  ),
                ],
              ),
            ] else
              _rows(texts, today),
          ],
        );
      },
    ),
  );

  bool _isLogged(String day) => _logged?.contains(day) ?? false;

  /// What a screen reader says for a day. It says nothing about what is logged
  /// as long as that is not known.
  String _spoken(AppTexts texts, String day) {
    final name = texts.weekdayAndDate(dateOf(day));
    if (_logged == null) return name;
    return _isLogged(day) ? texts.loggedDay(name) : texts.emptyDay(name);
  }

  Widget _grid(AppTexts texts, String today) {
    final days = daysOfMonth(_month);
    final cells = <Widget>[
      for (var i = daysBetween(weekOf(_month), _month); i > 0; i--)
        const SizedBox.shrink(),
      for (final day in days) _cell(texts, day, today),
    ];
    while (cells.length % _days != 0) {
      cells.add(const SizedBox.shrink());
    }
    Widget row(Iterable<Widget> cells) =>
        Row(children: [for (final it in cells) Expanded(child: it)]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Each day says its weekday itself.
        ExcludeSemantics(
          child: row([
            for (final day in daysOfWeek(weekOf(_month)))
              AppText(
                texts.shortWeekday(dateOf(day)),
                AppTextStyle.rowText,
                color: context.colors.muted,
                align: TextAlign.center,
              ),
          ]),
        ),
        const SizedBox(height: AppSizes.smallGap),
        for (var i = 0; i < cells.length; i += _days)
          row(cells.sublist(i, i + _days)),
      ],
    );
  }

  Widget _cell(AppTexts texts, String day, String today) {
    final isToday = day == today;
    final isToCome = day.compareTo(today) > 0;
    final number = Column(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 4,
      children: [
        AppText(
          texts.number(dateOf(day).day.toDouble()),
          isToday ? AppTextStyle.sectionTitle : AppTextStyle.note,
          color: isToCome ? context.colors.muted : null,
          align: TextAlign.center,
        ),
        // The number stands in the same place with and without it.
        Opacity(opacity: _isLogged(day) ? 1 : 0, child: const _Dot()),
      ],
    );
    return SizedBox(
      height: AppSizes.field,
      // One to come can have something if the phone's clock was ahead.
      child: isToCome && !_isLogged(day)
          ? ExcludeSemantics(child: number)
          : Tappable(
              onTap: () => _open(day),
              label: _spoken(texts, day),
              radius: AppSizes.fieldRadius,
              border: isToday ? context.colors.accent : null,
              child: number,
            ),
    );
  }

  /// Where seven days have no room side by side. The last one is in front: most
  /// people look for one that is not long ago.
  Widget _rows(AppTexts texts, String today) {
    final days = daysOfMonth(_month).reversed
        .where((it) => it.compareTo(today) <= 0 || _isLogged(it));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days)
          AppRow(
            '${texts.shortWeekday(dateOf(day))}, '
            '${texts.dayOfMonth(dateOf(day))}',
            text: _logged == null
                ? null
                : _isLogged(day)
                ? texts.somethingLogged
                : texts.nothingThatDay,
            isLast: day == _month,
            onTap: () => _open(day),
          ),
      ],
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.colors.accent,
      shape: BoxShape.circle,
    ),
    child: const SizedBox.square(dimension: 6),
  );
}
