// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/targets.dart';
import '../app/theme.dart';
import '../domain/targets/daily_target.dart';
import '../domain/targets/own_numbers.dart';
import '../domain/targets/target_numbers.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/target_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart' show focusField;
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'meal_pages.dart';
import 'saving.dart';
import 'target_pages.dart';
import 'target_result_pages.dart';

/// Numbers of the user's own, per day and per meal. Nothing about the body is
/// asked, and they are open to everybody.
class OwnTargetPage extends StatefulWidget {
  const OwnTargetPage({super.key, required this.pages, this.before});

  final MealPages pages;

  /// What stands in the fields at first; the target that counts if it is null.
  final DailyTarget? before;

  @override
  State<OwnTargetPage> createState() => _OwnTargetPageState();
}

class _OwnTargetPageState extends State<OwnTargetPage> with Saving {
  late final _before = widget.before ?? widget.pages.targets.current;
  final _focus = {for (final it in OwnField.values) it: FocusNode()};
  late final _values = <OwnField, double?>{
    OwnField.calories: _before?.calories?.from,
    OwnField.protein: _before?.protein?.from,
    OwnField.mealCalories: _before?.mealCalories,
    OwnField.mealProtein: _before?.mealProtein,
  };

  /// Those that hold something that is no number.
  final _unclear = <OwnField>{};
  String? _problem;

  Targets get _targets => widget.pages.targets;

  OwnNumbers get _numbers => OwnNumbers(
    calories: _values[OwnField.calories],
    proteinGrams: _values[OwnField.protein],
    mealCalories: _values[OwnField.mealCalories],
    mealProteinGrams: _values[OwnField.mealProtein],
  );

  @override
  void dispose() {
    for (final it in _focus.values) {
      it.dispose();
    }
    super.dispose();
  }

  void _typed(OwnField field, TypedNumber typed) => setState(() {
    _problem = null;
    _unclear.remove(field);
    _values[field] = switch (typed) {
      NumberTyped(:final value) => value,
      _ => null,
    };
    if (typed is! NumberTyped && typed is! NothingTyped) _unclear.add(field);
  });

  Future<void> _save() async {
    if (isSaving || isHasty) return;
    if (_unclear.isNotEmpty) return focusField(_focus[_unclear.first]!);
    final texts = AppTexts.of(context);
    final numbers = _numbers;
    if (numbers.isEmpty) {
      return setState(() => _problem = texts.ownNothing);
    }
    // What would be shown as 0 is no target either.
    final wrong = OwnField.values
        .where(
          (it) => numbers.unlikely.contains(it) || _values[it]?.round() == 0,
        )
        .firstOrNull;
    if (wrong != null) {
      final isCalories =
          wrong == OwnField.calories || wrong == OwnField.mealCalories;
      setState(
        () => _problem = texts.ownSlip(
          isCalories
              ? texts.kcal(one(TargetNumbers.mostOwnCalories)!)
              : texts.gramsOf(one(TargetNumbers.mostOwnProtein)!),
        ),
      );
      return focusField(_focus[wrong]!);
    }
    final isStored = await save(
      () => _targets.set(DailyTarget.own(numbers, before: _before)),
    );
    if (isStored && mounted) showTarget(context, widget.pages);
  }

  Widget _field(OwnField field, String label, String unit) => NumberField(
    label,
    focus: _focus[field],
    initialValue: _values[field],
    hint: AppTexts.of(context).ownHint,
    unit: unit,
    most: 999999,
    onChanged: (it) => _typed(field, it),
  );

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // A field shows one number, so it says that the range is still there.
    final ranges = [
      if (_before?.calories case final it?
          when it.from != it.to && _values[OwnField.calories] == it.from)
        texts.kcal(it),
      if (_before?.protein case final it?
          when it.from != it.to && _values[OwnField.protein] == it.from)
        texts.proteinOf(texts.gramsOf(it)),
    ];
    return stayWhileSaving(
      AppPage(
        title: texts.ownNumbers,
        onBack: goBack,
        foot: [
          if (_problem case final problem?)
            Semantics(liveRegion: true, child: AppNote(problem)),
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(texts.save, onTap: () => unawaited(_save())),
          if (_targets.current != null)
            AppButton(
              texts.removeTarget,
              kind: ButtonKind.secondary,
              onTap: () {
                if (isSaving) return;
                openPage(context, RemoveTargetPage(targets: _targets));
              },
            ),
        ],
        children: [
          FieldPair(
            _field(OwnField.calories, texts.caloriesADay, 'kcal'),
            _field(OwnField.protein, texts.ownProteinDay, 'g'),
          ),
          FieldPair(
            _field(OwnField.mealCalories, texts.ownCaloriesMeal, 'kcal'),
            _field(OwnField.mealProtein, texts.ownProteinMeal, 'g'),
          ),
          AppText(
            texts.ownText,
            AppTextStyle.note,
            color: context.colors.muted,
          ),
          if (ranges.isNotEmpty) AppNote(texts.ownRange(ranges.join(', '))),
          if (_numbers.isVeryLow)
            Semantics(
              liveRegion: true,
              child: AppNote(
                texts.ownVeryLow(
                  texts.kcal(one(TargetNumbers.veryFewCalories)!),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Asks before the target goes, and whether what the user said about the body
/// goes with it.
class RemoveTargetPage extends StatefulWidget {
  const RemoveTargetPage({super.key, required this.targets});

  final Targets targets;

  @override
  State<RemoveTargetPage> createState() => _RemoveTargetPageState();
}

class _RemoveTargetPageState extends State<RemoveTargetPage> with Saving {
  var _forgetsBody = false;

  Future<void> _remove() async {
    if (isHasty) return;
    final isDone = await save(
      () => widget.targets.remove(forgetsBody: _forgetsBody),
    );
    if (isDone && mounted) closeToFirst(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return _Asking(
      question: texts.removeTargetQuestion,
      text: texts.removeTargetText,
      button: texts.removeTarget,
      saving: this,
      onTap: () => unawaited(_remove()),
      more: widget.targets.body.isEmpty
          ? null
          : TickRow(
              texts.forgetBodyToo,
              text: texts.bodyDetails,
              isTicked: _forgetsBody,
              isLast: true,
              onTap: () {
                if (!isSaving) setState(() => _forgetsBody = !_forgetsBody);
              },
            ),
    );
  }
}

/// Asks before what the user said about the body goes, once there is no target.
class ForgetBodyPage extends StatefulWidget {
  const ForgetBodyPage({super.key, required this.targets});

  final Targets targets;

  @override
  State<ForgetBodyPage> createState() => _ForgetBodyPageState();
}

class _ForgetBodyPageState extends State<ForgetBodyPage> with Saving {
  Future<void> _forget() async {
    if (isHasty) return;
    final isDone = await save(widget.targets.forgetBody);
    if (isDone && mounted) closeToFirst(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return _Asking(
      question: texts.forgetBodyQuestion,
      text: texts.bodyDetails,
      muted: texts.forgetBodyText,
      button: texts.forgetBody,
      saving: this,
      onTap: () => unawaited(_forget()),
    );
  }
}

class _Asking extends StatelessWidget {
  const _Asking({
    required this.question,
    required this.text,
    this.muted,
    required this.button,
    required this.saving,
    required this.onTap,
    this.more,
  });

  final String question;
  final String text;
  final String? muted;
  final String button;
  final Saving saving;
  final VoidCallback onTap;
  final Widget? more;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return saving.stayWhileSaving(
      AppPage(
        title: texts.myTarget,
        onBack: saving.goBack,
        isCentered: true,
        foot: [
          if (saving.saveProblem case final problem?) NotSavedNote(problem),
          AppButton(button, onTap: onTap),
          AppButton(
            texts.keepIt,
            kind: ButtonKind.secondary,
            onTap: saving.goBack,
          ),
        ],
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.goal,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          AppHeading(question),
          AppText(text, AppTextStyle.lead),
          if (muted case final muted?)
            AppText(muted, AppTextStyle.body, color: context.colors.muted),
          ?more,
        ],
      ),
    );
  }
}
