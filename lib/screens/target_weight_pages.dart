// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../domain/targets/target_numbers.dart';
import '../domain/targets/target_suggestion.dart';
import '../domain/targets/weight_outlook.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/target_texts.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'meal_pages.dart';
import 'own_target_page.dart';
import 'target_pages.dart';
import 'target_parts.dart';
import 'target_result_pages.dart';

/// What both pages with weights do with what was typed, and with the answer.
mixin _Weights<T extends StatefulWidget> on State<T> {
  MealPages get pages;
  TargetDraft get draft;

  /// Those that hold something that is no number.
  final _unclear = <FocusNode>{};
  String? _problem;
  var _isRefused = false;

  void change(void Function() change) => setState(() {
    change();
    _problem = null;
  });

  void typed(FocusNode field, TypedNumber typed, ValueChanged<double?> set) =>
      change(() {
        _unclear.remove(field);
        switch (typed) {
          case NumberTyped(:final value):
            set(value);
          case NothingTyped():
            set(null);
          default:
            set(null);
            _unclear.add(field);
        }
      });

  /// Where a refusal about this one leads back to.
  FocusNode? fieldOf(BodyField field);

  /// Somebody came back from a page above, which may have changed a weight.
  void returned() {}

  void _open(Widget page) => unawaited(
    openPage(context, page).then((_) {
      if (mounted) returned();
    }),
  );

  void show() {
    if (_unclear.isNotEmpty) return focusField(_unclear.first);
    final texts = AppTexts.of(context);
    final answer = draft.answer;
    switch (answer) {
      case final SuggestedTarget it:
        _open(TargetPage(pages: pages, draft: draft, target: it));
      case final NoSuggestion it:
        final text = refusalOnPage(texts, it);
        if (text == null) {
          return _open(NoTargetPage(pages: pages, draft: draft, refusal: it));
        }
        final isMissing = it is MissingAnswers;
        setState(() {
          _problem = text;
          _isRefused = !isMissing;
          if (it case MissingAnswers(:final fields)
              when draft.goal == TargetGoal.weight &&
                  fields.contains(BodyField.weightToday)) {
            draft.asksToday = true;
            _problem = texts.todayNeeded;
          }
        });
        final field = switch (it) {
          UnlikelyAnswer(:final field) => field,
          SlimWeightTooHigh() => BodyField.slimWeight,
          WantedAboveToday() => BodyField.weightWanted,
          _ => null,
        };
        if (field != null) {
          if (fieldOf(field) case final focus?) focusField(focus);
        }
    }
  }

  Widget? get notice => switch (_problem) {
    null => null,
    final it => TargetNotice(
      it,
      onOwn: _isRefused
          ? () => openPage(context, OwnTargetPage(pages: pages))
          : null,
    ),
  };
}

/// The weight that somebody wants to have.
class WishPage extends StatefulWidget {
  const WishPage({super.key, required this.pages, required this.draft});

  final MealPages pages;
  final TargetDraft draft;

  @override
  State<WishPage> createState() => _WishPageState();
}

class _WishPageState extends State<WishPage> with _Weights {
  TextEditingController? _controller;
  final _wanted = FocusNode();
  final _today = FocusNode();
  late TypedNumber _typed;

  @override
  MealPages get pages => widget.pages;
  @override
  TargetDraft get draft => widget.draft;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final wanted = draft.wantedKg;
    _controller = TextEditingController(
      text: wanted == null ? '' : AppTexts.of(context).fieldNumber(wanted),
    );
    _typed = TypedNumber.read(_controller!.text);
  }

  @override
  void dispose() {
    _controller?.dispose();
    _wanted.dispose();
    _today.dispose();
    super.dispose();
  }

  @override
  FocusNode? fieldOf(BodyField field) => switch (field) {
    BodyField.weightToday => _today,
    BodyField.weightWanted => _wanted,
    _ => null,
  };

  void _onTyped(String text) {
    _typed = TypedNumber.read(text, unit: 'kg');
    typed(_wanted, _typed, (value) => draft.wantedKg = value);
  }

  @override
  void returned() {
    if (draft.wantedKg case final kg? when _unclear.isEmpty) _set(kg);
  }

  /// From nothing it goes to the middle of the normal range, or to today's
  /// weight if somebody has typed that before: only a place to begin.
  void _step(int by) {
    final now = draft.wantedKg;
    final height = draft.heightCm!;
    final next = now == null
        ? (draft.todayKg ??
                  (weightAtBmi(TargetNumbers.lowestBmi, height) +
                          weightAtBmi(TargetNumbers.slimBmi, height)) /
                      2)
              .roundToDouble()
        : (by > 0 ? now.floor() + 1 : now.ceil() - 1).toDouble();
    final kg = next.clamp(
      TargetNumbers.lowestWeight,
      TargetNumbers.highestWeight,
    );
    _set(kg);
  }

  void _set(double kg) {
    final text = AppTexts.of(context).fieldNumber(kg);
    _controller!.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _onTyped(text);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.myTarget,
      onBack: () => closePage(context),
      foot: [
        ?notice,
        AppButton(texts.showMyTarget, onTap: show),
      ],
      children: [
        AppHeading(texts.whatWeight),
        AppStepper(
          texts.wantedWeight,
          value: '',
          unit: 'kg',
          field: StepperField(
            name: texts.weightWanted,
            controller: _controller!,
            focus: _wanted,
            hasDecimals: true,
            onChanged: _onTyped,
            onDone: _wanted.unfocus,
          ),
          onLess: () => _step(-1),
          onMore: () => _step(1),
        ),
        if (texts.numberProblem(_typed) case final problem?)
          Semantics(
            liveRegion: true,
            child: AppNote(problem, icon: AppIcons.warning, isWarning: true),
          ),
        if (draft.asksToday)
          NumberField(
            texts.weightToday,
            focus: _today,
            initialValue: draft.todayKg,
            unit: 'kg',
            most: 9999,
            onChanged: (it) =>
                typed(_today, it, (value) => draft.todayKg = value),
          ),
        AppBox(
          children: [
            AppText(texts.forThisWeight, AppTextStyle.boxTitle),
            AppText(
              texts.forThisWeightText,
              AppTextStyle.note,
              color: context.colors.muted,
            ),
          ],
        ),
      ],
    );
  }
}

/// The weights for somebody who trains: today's, the wanted one if fat is to
/// go, and the slim one that protein is counted for.
class WeightsPage extends StatefulWidget {
  const WeightsPage({super.key, required this.pages, required this.draft});

  final MealPages pages;
  final TargetDraft draft;

  @override
  State<WeightsPage> createState() => _WeightsPageState();
}

class _WeightsPageState extends State<WeightsPage> with _Weights {
  final _today = FocusNode();
  final _wanted = FocusNode();
  final _slim = FocusNode();
  late var _isChangingSlim = draft.slimKg != null;

  /// Goes up when the field of the wanted weight has to show another one.
  var _anew = 0;

  @override
  MealPages get pages => widget.pages;
  @override
  TargetDraft get draft => widget.draft;

  @override
  void returned() => setState(() => _anew++);

  @override
  void dispose() {
    _today.dispose();
    _wanted.dispose();
    _slim.dispose();
    super.dispose();
  }

  @override
  FocusNode? fieldOf(BodyField field) => switch (field) {
    BodyField.weightToday => _today,
    BodyField.weightWanted => _wanted,
    BodyField.slimWeight => _slim,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final today = NumberField(
      texts.weightToday,
      focus: _today,
      initialValue: draft.todayKg,
      unit: 'kg',
      most: 9999,
      onChanged: (it) => typed(_today, it, (value) => draft.todayKg = value),
    );
    return AppPage(
      title: texts.goalName(draft.goal),
      onBack: () => closePage(context),
      foot: [
        ?notice,
        AppButton(texts.showMyTarget, onTap: show),
      ],
      children: [
        if (draft.goal == TargetGoal.lean)
          FieldPair(
            today,
            NumberField(
              texts.weightWanted,
              key: ValueKey(_anew),
              focus: _wanted,
              initialValue: draft.wantedKg,
              unit: 'kg',
              most: 9999,
              onChanged: (it) =>
                  typed(_wanted, it, (value) => draft.wantedKg = value),
            ),
          )
        else
          today,
        ?_slimBox(texts),
        AppNote(texts.slimNote),
      ],
    );
  }

  /// As soon as today's weight says what the app suggests.
  Widget? _slimBox(AppTexts texts) {
    final today = draft.todayKg;
    final height = draft.heightCm!;
    final suggested =
        today == null ||
            today > TargetNumbers.highestWeight ||
            isBelowBmi(today, height, TargetNumbers.lowestBmi)
        ? null
        : suggestedSlimWeight(todayKg: today, heightCm: height);
    // What somebody typed stays in sight whatever happens above it.
    if (suggested == null && !_isChangingSlim) return null;
    return AppBox(
      children: [
        AppText(texts.slimWeight, AppTextStyle.boxTitle),
        if (_isChangingSlim) ...[
          NumberField(
            texts.slimField,
            focus: _slim,
            initialValue: draft.slimKg,
            hint: suggested == null ? null : texts.number(suggested),
            unit: 'kg',
            most: 9999,
            onChanged: (it) =>
                typed(_slim, it, (value) => draft.slimKg = value),
          ),
          if (suggested != null)
            BoxLink(
              texts.slimSuggested(texts.kg(suggested)),
              onTap: () => change(() {
                _unclear.remove(_slim);
                draft.slimKg = null;
                _isChangingSlim = false;
              }),
            ),
        ] else if (suggested != null) ...[
          MergeSemantics(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              children: [
                AppText(texts.kg(suggested), AppTextStyle.gymCalories),
                AppText(
                  suggested == today!.round()
                      ? texts.slimSame
                      : texts.slimTop(texts.fieldNumber(height)),
                  AppTextStyle.rowText,
                  color: context.colors.muted,
                ),
              ],
            ),
          ),
          if (draft.goal == TargetGoal.lean)
            AppText(
              texts.slimMuscle,
              AppTextStyle.note,
              color: context.colors.muted,
            ),
          BoxLink(
            texts.changeIt,
            label: '${texts.slimWeight}: ${texts.changeIt}',
            onTap: () {
              change(() => _isChangingSlim = true);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) focusField(_slim);
              });
            },
          ),
        ],
      ],
    );
  }
}
