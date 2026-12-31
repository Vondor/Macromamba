// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/day_store.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'saving.dart';

/// When something was eaten. Without a [value] it is now, whenever it is stored.
class EatenAt extends ValueNotifier<DayTime?> {
  EatenAt(this.now, [super.value]);

  /// The phone's clock.
  final DateTime Function() now;
}

/// Such as "Today, 15:30".
String dayTimeText(AppTexts texts, DayTime at, {required DateTime today}) =>
    '${texts.recentDay(DateTime.parse(at.day), today: today)}, ${at.time}';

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

/// Sets the time of day of [at].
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
  static const _minuteStep = 5;

  final _haste = Haste();

  /// Only what is not known yet can be "an hour ago": a time that was set stays
  /// what it is.
  late final _isNow = widget.at.value == null;
  late final _now = widget.at.now().toLocal();
  late final _day = (widget.at.value ?? dayTimeOf(_now)).day;
  late final _time = (widget.at.value ?? dayTimeOf(_now)).time;
  late var _hour = int.parse(_time.split(':').first);
  late var _minute = int.parse(_time.split(':').last);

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

  static String _two(int number) => '$number'.padLeft(2, '0');

  void _step({int hours = 0, int minutes = 0}) {
    if (_haste.isActive) return;
    setState(() {
      _hour = (_hour + hours) % 24;
      if (minutes > 0) {
        _minute = (_minute ~/ _minuteStep + 1) * _minuteStep % 60;
      } else if (minutes < 0) {
        _minute = ((_minute / _minuteStep).ceil() - 1) * _minuteStep % 60;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final time = '${_two(_hour)}:${_two(_minute)}';
    return AppPage(
      title: texts.whenEaten,
      onBack: () => closePage(context),
      foot: [
        AppButton(
          texts.takeTime(time),
          onTap: () => _take((day: _day, time: time)),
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
                // Not on the day before, which has a page of its own later
                // (step M5.4 of docs/BUILD_PLAN.md).
                if (dayTimeOf(_now.subtract(Duration(hours: hours)))
                    case final at when at.day == _day)
                  AppChip(
                    texts.hoursAgo(hours),
                    isSelected: null,
                    onTap: () => _take(at),
                  ),
            ],
          ),
        AppText(
          texts.recentDay(DateTime.parse(_day), today: _now),
          AppTextStyle.lead,
          color: context.colors.muted,
        ),
        AppStepper.small(
          texts.hour,
          value: _two(_hour),
          onLess: () => _step(hours: -1),
          onMore: () => _step(hours: 1),
        ),
        AppStepper.small(
          texts.minute,
          value: _two(_minute),
          onLess: () => _step(minutes: -1),
          onMore: () => _step(minutes: 1),
        ),
      ],
    );
  }
}
