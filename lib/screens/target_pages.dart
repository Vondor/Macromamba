// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/targets.dart';
import '../app/theme.dart';
import '../domain/targets/daily_target.dart';
import '../domain/targets/energy_need.dart';
import '../domain/targets/target_suggestion.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/target_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_stepper.dart' show focusField;
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'meal_pages.dart';
import 'own_target_page.dart';
import 'target_parts.dart';
import 'target_result_pages.dart';
import 'target_weight_pages.dart';

/// The answers on the way to a target. Going back keeps them, and leaving the
/// pages forgets them: nothing is stored before somebody takes a target, and
/// never whether they are pregnant.
class TargetDraft {
  TargetDraft(BodyData body)
    : age = body.age,
      heightCm = body.heightCm,
      formula = body.formula,
      activity = body.activity,
      training = body.training,
      todayKg = body.weightKg,
      wantedKg = body.wantedKg,
      slimKg = body.slimKg;

  TargetGoal goal = TargetGoal.weight;
  int? age;
  double? heightCm;
  EnergyFormula? formula;
  bool? isPregnant;
  DailyActivity? activity;
  Training? training;
  double? todayKg;
  double? wantedKg;

  /// Only one that somebody typed.
  double? slimKg;

  /// Whether the page of [TargetGoal.weight] asks for today's weight, because
  /// the rules want to know it. Before, an old one does not count unseen.
  var asksToday = false;

  /// Also with the other formula if somebody has said yes: the answer counts, so
  /// it can be seen.
  bool get asksPregnancy =>
      formula == EnergyFormula.women || (isPregnant ?? false);

  AboutYou get you => AboutYou(
    age: age,
    heightCm: heightCm,
    formula: formula,
    activity: activity,
    isPregnantOrBreastfeeding: isPregnant,
  );

  TargetAnswer get answer => switch (goal) {
    TargetGoal.weight => suggestForWeight(
      you,
      wantedKg: wantedKg,
      training: training,
      todayKg: asksToday ? todayKg : null,
    ),
    TargetGoal.muscle => suggestForMuscle(
      you,
      todayKg: todayKg,
      training: training,
      slimKg: slimKg,
    ),
    TargetGoal.lean => suggestForLean(
      you,
      todayKg: todayKg,
      wantedKg: wantedKg,
      training: training,
      slimKg: slimKg,
    ),
  };

  BodyData get body => BodyData(
    age: age,
    formula: formula,
    heightCm: heightCm,
    weightKg: todayKg,
    wantedKg: wantedKg,
    slimKg: slimKg,
    activity: activity,
    training: training,
  );
}

/// Asks for the [fields] that have no answer yet.
String missingText(AppTexts texts, Set<BodyField> fields) => texts.pleaseFillIn(
  [
    for (final field in BodyField.values)
      if (fields.contains(field))
        switch (field) {
          BodyField.age => texts.missingAge,
          BodyField.height => texts.missingHeight,
          BodyField.formula => texts.missingFormula,
          BodyField.activity => texts.missingDay,
          BodyField.pregnancy => texts.missingPregnancy,
          BodyField.weightToday => texts.missingToday,
          BodyField.weightWanted => texts.missingWanted,
          BodyField.training => texts.missingTraining,
          // Never missing: the app suggests one.
          BodyField.slimWeight => texts.slimWeight,
        },
  ].join(', '),
);

/// The words for a refusal that a page shows below its fields, or null if it
/// has a page of its own.
String? refusalOnPage(AppTexts texts, NoSuggestion it) => switch (it) {
  MissingAnswers(:final fields) => missingText(texts, fields),
  UnlikelyAnswer(:final field, :final lowest, :final highest) =>
    switch (field) {
      BodyField.age => texts.slipAge,
      BodyField.height => texts.slipHeight,
      _ => texts.slipWeight,
    }(texts.number(lowest), texts.number(highest)),
  WantedAboveToday() => texts.wantedAboveToday,
  SlimWeightTooHigh(:final highest, limit: SlimLimit.today) =>
    texts.slimAboveToday(texts.kg(highest)),
  SlimWeightTooHigh(:final highest, limit: SlimLimit.height) =>
    texts.slimAboveHeight(texts.kg(highest)),
  TooYoung() ||
  PregnantOrBreastfeeding() ||
  WeightTooLow() ||
  ProteinDoesNotFit() ||
  TooFewCalories() => null,
};

/// What somebody wants: one of three goals, their own numbers, or nothing.
class GoalPage extends StatefulWidget {
  const GoalPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<GoalPage> createState() => _GoalPageState();
}

class _GoalPageState extends State<GoalPage> {
  late final _draft = TargetDraft(_targets.body)
    ..goal = _targets.current?.goal ?? TargetGoal.weight;

  Targets get _targets => widget.pages.targets;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final target = _targets.current;
    return AppPage(
      title: texts.myTarget,
      onBack: () => closePage(context),
      foot: [
        AppButton(
          texts.nextPage,
          onTap: () => openPage(
            context,
            AboutYouPage(pages: widget.pages, draft: _draft),
          ),
        ),
        if (target != null)
          AppButton(
            texts.removeTarget,
            kind: ButtonKind.secondary,
            onTap: () => openPage(context, RemoveTargetPage(targets: _targets)),
          )
        else if (!_targets.body.isEmpty)
          AppButton(
            texts.forgetBody,
            kind: ButtonKind.secondary,
            onTap: () => openPage(context, ForgetBodyPage(targets: _targets)),
          )
        else
          AppButton(
            texts.noTarget,
            kind: ButtonKind.secondary,
            onTap: () => closePage(context),
          ),
      ],
      children: [
        AppHeading(texts.whatDoYouWant),
        if (target != null)
          Semantics(
            label: texts.targetNow(texts.targetInShort(target, isSpoken: true)),
            child: ExcludeSemantics(
              child: AppText(
                texts.targetNow(texts.targetInShort(target)),
                AppTextStyle.note,
                color: context.colors.muted,
              ),
            ),
          ),
        for (final (goal, text) in [
          (TargetGoal.weight, texts.goalWeightText),
          (TargetGoal.muscle, texts.goalMuscleText),
          (TargetGoal.lean, texts.goalLeanText),
        ])
          _GoalBox(
            title: texts.goalName(goal),
            text: text,
            isPicked: _draft.goal == goal,
            onTap: () => setState(() => _draft.goal = goal),
          ),
        AppButton(
          texts.knowMyNumbers,
          kind: ButtonKind.link,
          onTap: () => openPage(context, OwnTargetPage(pages: widget.pages)),
        ),
      ],
    );
  }
}

class _GoalBox extends StatelessWidget {
  const _GoalBox({
    required this.title,
    required this.text,
    required this.isPicked,
    required this.onTap,
  });

  final String title;
  final String text;
  final bool isPicked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tappable(
      onTap: onTap,
      isButton: false,
      isOneOfSeveral: true,
      isSelected: isPicked,
      color: colors.soft,
      border: isPicked ? colors.accent : colors.soft,
      radius: AppSizes.boxRadius,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
        child: Row(
          spacing: AppSizes.gap,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(title, AppTextStyle.switchTitle),
                  AppText(text, AppTextStyle.note, color: colors.muted),
                ],
              ),
            ),
            // Its place is kept, so that nothing moves.
            SizedBox.square(
              dimension: AppSizes.tick,
              child: isPicked
                  ? AppIcon(
                      AppIcons.check,
                      size: AppSizes.tick,
                      color: colors.accent,
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

/// What the formula needs, asked once for all three goals.
class AboutYouPage extends StatefulWidget {
  const AboutYouPage({super.key, required this.pages, required this.draft});

  final MealPages pages;
  final TargetDraft draft;

  @override
  State<AboutYouPage> createState() => _AboutYouPageState();
}

class _AboutYouPageState extends State<AboutYouPage> {
  final _age = FocusNode();
  final _height = FocusNode();

  /// The fields that hold something that is no number. They say so themselves.
  final _unclear = <FocusNode>{};

  /// Why it did not go on.
  String? _problem;

  /// Whether that is something else than a missing answer.
  var _isRefused = false;

  TargetDraft get _draft => widget.draft;

  @override
  void dispose() {
    _age.dispose();
    _height.dispose();
    super.dispose();
  }

  void _change(void Function() change) => setState(() {
    change();
    _problem = null;
  });

  void _typed(FocusNode field, TypedNumber typed, ValueChanged<double?> set) =>
      _change(() {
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

  void _next() {
    if (_unclear.isNotEmpty) return focusField(_unclear.first);
    final texts = AppTexts.of(context);
    final refusal = _draft.you.refusal;
    final missing = {
      if (refusal case MissingAnswers(:final fields)) ...fields,
      if (_draft.training == null) BodyField.training,
    };
    if (refusal != null && refusal is! MissingAnswers) {
      final text = refusalOnPage(texts, refusal);
      if (text == null) {
        openPage(
          context,
          NoTargetPage(pages: widget.pages, draft: _draft, refusal: refusal),
        );
        return;
      }
      setState(() {
        _problem = text;
        _isRefused = true;
      });
      if (refusal case UnlikelyAnswer(:final field)) {
        focusField(field == BodyField.age ? _age : _height);
      }
    } else if (missing.isNotEmpty) {
      setState(() {
        _problem = missingText(texts, missing);
        _isRefused = false;
      });
    } else {
      openPage(
        context,
        _draft.goal == TargetGoal.weight
            ? WishPage(pages: widget.pages, draft: _draft)
            : WeightsPage(pages: widget.pages, draft: _draft),
      );
    }
  }

  Widget? _notice(BuildContext context) => switch (_problem) {
    null => null,
    final it => TargetNotice(
      it,
      onOwn: _isRefused
          ? () => openPage(context, OwnTargetPage(pages: widget.pages))
          : null,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final fields = [
      NumberField(
        texts.ageField,
        focus: _age,
        initialValue: _draft.age?.toDouble(),
        most: 9999,
        // Nobody is 18 the day before the birthday.
        onChanged: (it) =>
            _typed(_age, it, (value) => _draft.age = value?.floor()),
      ),
      NumberField(
        texts.heightField,
        focus: _height,
        initialValue: _draft.heightCm,
        unit: 'cm',
        most: 9999,
        onChanged: (it) =>
            _typed(_height, it, (value) => _draft.heightCm = value),
      ),
    ];
    return AppPage(
      title: texts.aboutYou,
      onBack: () => closePage(context),
      foot: [
        ?_notice(context),
        AppButton(texts.nextPage, onTap: _next),
      ],
      children: [
        AppText(
          texts.aboutYouText,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        FieldPair(fields.first, fields.last),
        ChipQuestion(
          texts.formulaFor,
          answers: [
            (EnergyFormula.women, texts.formulaWomen, null),
            (EnergyFormula.men, texts.formulaMen, null),
          ],
          picked: _draft.formula,
          onPick: (it) => _change(() {
            _draft.formula = it;
            // A question that is no longer there is not answered either.
            if (!_draft.asksPregnancy) _draft.isPregnant = null;
          }),
        ),
        if (_draft.asksPregnancy)
          ChipQuestion(
            texts.pregnantQuestion,
            text: texts.pregnantNotSaved,
            answers: [(false, texts.no, null), (true, texts.yes, null)],
            picked: _draft.isPregnant,
            onPick: (it) => _change(() => _draft.isPregnant = it),
          ),
        ChipQuestion(
          texts.dayWithoutSport,
          answers: [
            (DailyActivity.sitting, texts.daySitting, null),
            (DailyActivity.standing, texts.dayStanding, null),
            (DailyActivity.physical, texts.dayPhysical, null),
          ],
          picked: _draft.activity,
          onPick: (it) => _change(() => _draft.activity = it),
        ),
        ChipQuestion(
          texts.trainingQuestion,
          text: texts.trainingText,
          answers: [
            (Training.none, texts.trainingNone, null),
            (Training.low, texts.span(1, 2), texts.span(1, 2, isSpoken: true)),
            (Training.medium, texts.number(3), null),
            (Training.high, texts.trainingHigh, null),
          ],
          picked: _draft.training,
          onPick: (it) => _change(() => _draft.training = it),
        ),
      ],
    );
  }
}

/// Two short fields side by side, or one below the other with large text.
class FieldPair extends StatelessWidget {
  const FieldPair(this.first, this.second, {super.key});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => context.hasLargeText
      ? Column(spacing: AppSizes.gap, children: [first, second])
      : Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: 12,
          children: [
            Expanded(child: first),
            Expanded(child: second),
          ],
        );
}
