// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/day_store.dart';
import '../domain/calendar.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/navigation.dart';
import 'saving.dart';

/// When something was eaten. Without a [value] it is now, whenever it is stored.
class EatenAt extends ValueNotifier<DayTime?> {
  EatenAt(this.now, [super.value]);

  /// The phone's clock.
  final DateTime Function() now;
}

/// What the button says that logs something [at] a time.
String addButton(AppTexts texts, EatenAt at) => switch (at.value) {
  (:final day, time: _) when day != dayTimeOf(at.now()).day =>
    texts.addToThisDay,
  _ => texts.addToMyDay,
};

/// Such as "Today, 15:30".
String dayTimeText(AppTexts texts, DayTime at, {required DateTime today}) =>
    '${texts.recentDay(dateOf(at.day), today: today)}, ${at.time}';

/// Says when it was eaten, and leads to another time.
class WhenRow extends StatelessWidget {
  const WhenRow(this.at, {super.key, required this.isSaving});

  final EatenAt at;
  final ValueGetter<bool> isSaving;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return ValueListenableBuilder(
      valueListenable: at,
      builder: (context, value, _) => AppRow(
        texts.when,
        text: value == null
            ? texts.now
            : dayTimeText(texts, value, today: at.now().toLocal()),
        changeLabel: texts.change,
        isLast: true,
        onTap: () {
          if (!isSaving()) unawaited(openPage(context, WhenPage(at: at)));
        },
      ),
    );
  }
}

/// Sets the day and the time of [at].
class WhenPage extends StatefulWidget {
  const WhenPage({super.key, required this.at});

  final EatenAt at;

  @override
  State<WhenPage> createState() => _WhenPageState();
}

class _WhenPageState extends State<WhenPage> {
  /// Whoever logs a meal later most likely means one of these.
  static const _hours = [1, 2, 3];

  /// A guess of the time is not more exact than this.
  static const _step = 5;

  final _haste = Haste();

  /// Only what is not known yet can be "an hour ago": a time that was set stays
  /// what it is.
  late final _isNow = widget.at.value == null;
  late final _first = widget.at.value ?? dayTimeOf(widget.at.now());
  late var _wantedDay = _first.day;

  /// Not one to come, also if the clock was ahead when it was logged: that is
  /// what somebody opens this page for then.
  String _dayAt(DayTime now) =>
      _wantedDay.compareTo(now.day) > 0 ? now.day : _wantedDay;

  /// Since midnight, as the user wants it. It is not lost by going to a day that
  /// is not that late yet.
  late var _wanted = _minutesOf(_first.time);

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

  void _take(DayTime? at) {
    if (_haste.isActive) return;
    widget.at.value = at;
    closePage(context);
  }

  static int _minutesOf(String time) => switch (time.split(':')) {
    [final hour, final minute] => int.parse(hour) * 60 + int.parse(minute),
    _ => 0,
  };

  /// The last minute of the day that is over or running: nobody has eaten
  /// something later. One that is later already, after the clock was put back,
  /// can stay.
  int _latest(DayTime now, String day) => switch (now) {
    _ when day.compareTo(now.day) < 0 => 24 * 60 - 1,
    (:final time, day: _) => math.max(
      _minutesOf(time),
      day == _first.day ? _minutesOf(_first.time) : 0,
    ),
  };

  static String _two(int number) => '$number'.padLeft(2, '0');

  /// The day has only the hours that it has: both ends stop, and a minute more
  /// than 12:58 is in the next hour.
  void _goTo(int minutes, int latest) {
    if (_haste.isActive) return;
    setState(() => _wanted = minutes.clamp(0, latest));
  }

  void _goToDay(String day) {
    if (_haste.isActive) return;
    setState(() => _wantedDay = day);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final now = dayTimeOf(widget.at.now());
    final today = dateOf(now.day);
    final shown = _dayAt(now);
    final latest = _latest(now, shown);
    final minutes = math.min(_wanted, latest);
    final hour = _two(minutes ~/ 60), minute = _two(minutes % 60);
    final time = '$hour:$minute';
    final day = dateOf(shown);
    SwitchStepper stepper(
      String label,
      String value, {
      (AppIcons, AppIcons) icons = (AppIcons.minus, AppIcons.plus),
      required String lessLabel,
      required String moreLabel,
      required VoidCallback? onLess,
      required VoidCallback? onMore,
    }) => SwitchStepper(
      [
        (label, AppTextStyle.note, isMuted: true),
        (value, AppTextStyle.smallStepperNumber, isMuted: false),
      ],
      icons: icons,
      lessLabel: lessLabel,
      moreLabel: moreLabel,
      onLess: onLess,
      onMore: onMore,
    );
    return AppPage(
      title: texts.whenEaten,
      onBack: () => closePage(context),
      isCentered: true,
      foot: [
        AppButton(
          texts.takeDayTime(day, time, today: today),
          onTap: () => _take((day: shown, time: time)),
        ),
      ],
      children: [
        if (_isNow)
          Wrap(
            spacing: AppSizes.smallGap,
            runSpacing: AppSizes.smallGap,
            children: [
              AppChip(texts.now, isSelected: null, onTap: () => _take(null)),
              for (final hours in _hours)
                AppChip(
                  texts.hoursAgo(hours),
                  isSelected: null,
                  // Shortly after midnight that is on the day before.
                  onTap: () => _take(
                    dayTimeOf(widget.at.now().subtract(Duration(hours: hours))),
                  ),
                ),
            ],
          ),
        stepper(
          texts.whenDay,
          texts.shortDay(day, today: today),
          icons: (AppIcons.back, AppIcons.next),
          lessLabel: texts.dayBefore,
          moreLabel: texts.dayAfter,
          onLess: shown.compareTo(firstDay) > 0
              ? () => _goToDay(dayAfter(shown, -1))
              : null,
          onMore: shown.compareTo(now.day) < 0
              ? () => _goToDay(dayAfter(shown))
              : null,
        ),
        stepper(
          texts.hour,
          hour,
          lessLabel: texts.less(texts.hour),
          moreLabel: texts.more(texts.hour),
          onLess: () => _goTo(minutes - 60, latest),
          onMore: () => _goTo(minutes + 60, latest),
        ),
        stepper(
          texts.minute,
          minute,
          lessLabel: texts.less(texts.minute),
          moreLabel: texts.more(texts.minute),
          onLess: () => _goTo(((minutes / _step).ceil() - 1) * _step, latest),
          onMore: () => _goTo((minutes ~/ _step + 1) * _step, latest),
        ),
      ],
    );
  }
}
