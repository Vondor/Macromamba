// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../domain/targets/daily_target.dart';
import '../domain/targets/energy_need.dart';
import '../domain/targets/target_numbers.dart';
import '../domain/target_sources.dart';
import '../domain/targets/target_suggestion.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/target_texts.dart';
import '../l10n/weights.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'meal_pages.dart';
import 'own_target_page.dart';
import 'saving.dart';
import 'target_pages.dart';
import 'target_parts.dart';

/// Shows the tab My day with the target that was just stored, and says from
/// when it counts.
void showTarget(BuildContext context, MealPages pages) {
  final messenger = ScaffoldMessenger.of(context);
  pages.onTargetSet?.call();
  closeToFirst(context);
  showNotice(messenger, (texts) => texts.targetCounts);
}

/// A suggested target with how it came about. Nothing is stored before "Take
/// it".
class TargetPage extends StatefulWidget {
  const TargetPage({
    super.key,
    required this.pages,
    required this.draft,
    required this.target,
  });

  final MealPages pages;
  final TargetDraft draft;
  final SuggestedTarget target;

  @override
  State<TargetPage> createState() => _TargetPageState();
}

class _TargetPageState extends State<TargetPage> with Saving {
  SuggestedTarget get _it => widget.target;
  TargetDraft get _draft => widget.draft;

  DailyTarget get _target =>
      DailyTarget.suggested(_it, perMeal: widget.pages.targets.current);

  Future<void> _take() async {
    if (isHasty) return;
    final isStored = await save(
      () => widget.pages.targets.set(_target, body: _draft.body),
    );
    if (isStored && mounted) showTarget(context, widget.pages);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isWeight = _it.goal == TargetGoal.weight;
    return stayWhileSaving(
      AppPage(
        title: isWeight ? texts.myTarget : texts.goalName(_it.goal),
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(texts.takeIt, onTap: () => unawaited(_take())),
          AppButton(
            isWeight ? texts.changeNumber : texts.changeNumbers,
            kind: ButtonKind.secondary,
            onTap: () {
              if (isSaving) return;
              openPage(
                context,
                OwnTargetPage(pages: widget.pages, before: _target),
              );
            },
          ),
        ],
        children: [
          ...isWeight ? _forWeight(texts) : _forTraining(texts),
          AppBox(
            children: [
              AppText(texts.howWeGotThere, AppTextStyle.sectionTitle),
              AppText(_how(texts), AppTextStyle.note),
              BoxLink(
                texts.whichStudies,
                onTap: () => openPage(context, const TargetSourcesPage()),
              ),
            ],
          ),
          AppNote(_notes(texts)),
        ],
      ),
    );
  }

  List<Widget> _forWeight(AppTexts texts) {
    final weight = texts.bodyWeight(_draft.wantedKg!);
    final calories = texts.span(_it.calories.from, _it.calories.to);
    return [
      TargetNumber(
        label: texts.forWeightAbout(weight),
        number: calories,
        unit: texts.kcalPerDay,
        spoken: '$calories ${texts.kcalPerDay}',
        style: AppTextStyle.heroNumber,
      ),
      AppBox(
        children: [
          AppText(texts.whatToExpect, AppTextStyle.sectionTitle),
          AppText(texts.whatToExpectText(weight), AppTextStyle.note),
        ],
      ),
    ];
  }

  List<Widget> _forTraining(AppTexts texts) {
    final protein = amountOf(_it.protein!);
    final calories = amountOf(_it.calories);
    return [
      TargetNumber(
        label: texts.proteinPerDay,
        number: texts.span(protein.from, protein.to),
        unit: 'g',
        spoken: texts.gramsOf(protein, isSpoken: true),
        style: AppTextStyle.stepperNumber,
      ),
      AppText(texts.kidneys, AppTextStyle.note, color: context.colors.muted),
      TargetNumber(
        label: texts.caloriesADay,
        number: texts.span(calories.from, calories.to),
        unit: 'kcal',
        spoken: texts.kcal(calories, isSpoken: true),
        style: AppTextStyle.targetCalories,
      ),
    ];
  }

  bool get _trains => _draft.training != Training.none;

  String _how(AppTexts texts) {
    final need = _it.need;
    if (_it.goal == TargetGoal.weight) {
      final rest = texts.aboutKcal(need.atRest);
      final day = texts.aboutKcal(need.fromTheDay);
      return _trains
          ? texts.howRestDayTraining(rest, day)
          : texts.howRestAndDay(rest, day);
    }
    final slimKg = _it.slimKg!;
    final slim = texts.slimForProtein(
      slimKg,
      typed: _draft.slimKg,
      todayKg: _draft.todayKg!,
    );
    if (_it.goal == TargetGoal.lean) {
      final wanted = texts.bodyWeight(_draft.wantedKg!);
      return [
        _trains ? texts.wouldUseTraining(wanted) : texts.wouldUse(wanted),
        texts.proteinForLean(
          texts.grams(texts.number(TargetNumbers.proteinTo, decimals: 1)),
          slim,
        ),
      ].join(' ');
    }
    final use = texts.aboutKcal(need.perDay);
    return [
      _trains ? texts.youUseTraining(use) : texts.youUse(use),
      switch (_it.noSurplus) {
        NoSurplus.noTraining => texts.nothingAddedTraining,
        NoSurplus.bodyFat => texts.nothingAddedBody,
        null => texts.growingNeeds(
          texts.kilocalories(
            texts.span(
              TargetNumbers.surplusFrom,
              TargetNumbers.surplusTo,
              isSpoken: true,
            ),
          ),
        ),
      },
      texts.proteinPerKg(
        texts.grams(
          texts.span(
            TargetNumbers.proteinFrom,
            TargetNumbers.proteinTo,
            isSpoken: true,
            decimals: 1,
          ),
        ),
        slim,
      ),
    ].join(' ');
  }

  /// That it is an estimate, and what makes this one less certain.
  String _notes(AppTexts texts) {
    final cautions = _it.cautions;
    return [
      _it.goal == TargetGoal.weight ? texts.estimateLong : texts.estimateShort,
      if (cautions.contains(TargetCaution.trainedPeople))
        texts.lessExactTraining,
      if (cautions.contains(TargetCaution.ageOutsideFormula))
        texts.lessExactAge(
          '${TargetNumbers.formulaFromAge}',
          '${TargetNumbers.formulaToAge}',
        ),
      if (cautions.contains(TargetCaution.surplusMaybeNotNeeded))
        texts.maybeNoExtra,
      if (_it.goal == TargetGoal.muscle) texts.weeksTell,
      if (_it.goal == TargetGoal.lean) texts.timeDiffers,
      if (cautions.contains(TargetCaution.largeStep))
        texts.largeStep(
          texts.kcal((
            from: TargetNumbers.largeGap,
            to: TargetNumbers.largeGap,
          )),
        ),
    ].join(' ');
  }
}

/// Says why there is no suggestion. A number of one's own is always one tap
/// away.
class NoTargetPage extends StatelessWidget {
  const NoTargetPage({
    super.key,
    required this.pages,
    required this.draft,
    required this.refusal,
  });

  final MealPages pages;
  final TargetDraft draft;
  final NoSuggestion refusal;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // The lowest weight that is taken, a whole number in the chosen units.
    double lowest(WeightTooLow it) => texts.units.kilogramsOf(
      texts.units.bodyWeightFrom(it.rangeFromKg).toDouble(),
    );
    void own() => openPage(context, OwnTargetPage(pages: pages));
    // Other numbers would lead to a target, so the way back is offered.
    final change = AppButton(
      texts.changeAnswers,
      kind: ButtonKind.secondary,
      onTap: () => closePage(context),
    );
    final close = AppButton(
      texts.closeIt,
      kind: ButtonKind.secondary,
      onTap: () => closeToFirst(context),
    );
    final typeOwn = AppButton(texts.typeOwn, onTap: own);
    final (heading, text, more, foot) = switch (refusal) {
      final WeightTooLow it when it.field == BodyField.weightWanted => (
        texts.noSuggestionWeight,
        [
          texts.weightTooLow(
            texts.bodyWeight(draft.wantedKg!),
            texts.height(draft.heightCm!),
          ),
          // Another answer may be in the way, so that it would be refused too.
          if (_with(lowest(it), texts.units) != null)
            texts.weightTooLowFrom(texts.ourWeight(lowest(it))),
        ].join(' '),
        texts.weightTooLowMore,
        [
          if (_with(lowest(it), texts.units) case final target?)
            AppButton(
              texts.calculateFor(texts.ourWeight(lowest(it))),
              onTap: () {
                draft.wantedKg = lowest(it);
                replacePage(
                  context,
                  TargetPage(pages: pages, draft: draft, target: target),
                );
              },
            ),
          AppButton(
            texts.anotherWeight,
            kind: ButtonKind.secondary,
            onTap: () => closePage(context),
          ),
          AppButton(texts.typeOwn, kind: ButtonKind.link, onTap: own),
        ],
      ),
      WeightTooLow() => (
        texts.noSuggestion,
        texts.noSuggestionToday,
        texts.stillOwn,
        [typeOwn, change],
      ),
      TooFewCalories(:final leastCalories) => (
        texts.noSuggestion,
        texts.noSuggestionFew(
          texts.kcal((from: leastCalories, to: leastCalories)),
        ),
        texts.stillOwn,
        [typeOwn, change],
      ),
      ProteinDoesNotFit() => (
        texts.noSuggestion,
        texts.noSuggestionProtein,
        texts.stillOwn,
        [typeOwn, change],
      ),
      TooYoung() => (
        texts.noSuggestion,
        texts.noSuggestionYoung,
        texts.stillOwn,
        [typeOwn, close],
      ),
      PregnantOrBreastfeeding() => (
        texts.noSuggestion,
        texts.noSuggestionPregnant,
        texts.stillOwn,
        [typeOwn, close],
      ),
      // They stand on the page with the fields.
      MissingAnswers() ||
      UnlikelyAnswer() ||
      WantedAboveToday() ||
      SlimWeightTooHigh() => (
        texts.noSuggestion,
        refusalOnPage(texts, refusal, draft)!,
        texts.stillOwn,
        [typeOwn, change],
      ),
    };
    return AppPage(
      title: draft.goal == TargetGoal.weight
          ? texts.myTarget
          : texts.goalName(draft.goal),
      onBack: () => closePage(context),
      isCentered: true,
      foot: foot,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppIcon(
            AppIcons.info,
            size: AppSizes.bigIcon,
            color: context.colors.accent,
          ),
        ),
        AppHeading(heading, style: AppTextStyle.title),
        AppText(text, AppTextStyle.lead),
        AppText(more, AppTextStyle.body, color: context.colors.muted),
      ],
    );
  }

  /// The answer for another wanted weight, if it is a target.
  SuggestedTarget? _with(double wantedKg, Units units) {
    final before = draft.wantedKg;
    draft.wantedKg = wantedKg;
    final answer = draft.answerIn(units);
    draft.wantedKg = before;
    return answer is SuggestedTarget ? answer : null;
  }
}

enum _Tag { solid, likely, own }

/// What each step of a suggestion rests on (docs/RESEARCH.md).
class TargetSourcesPage extends StatelessWidget {
  const TargetSourcesPage({super.key});

  Future<void> _copy(BuildContext context, List<String> addresses) async {
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: addresses.join('\n')));
    if (context.mounted) {
      showNotice(messenger, (texts) => texts.addressCopied);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final all = <(String, String, _Tag, List<String>)>[
      (
        texts.sourceRest,
        texts.sourceRestText,
        _Tag.solid,
        [TargetSources.mifflin],
      ),
      (
        texts.sourceSpread,
        texts.sourceSpreadText,
        _Tag.solid,
        [TargetSources.frankenfield],
      ),
      (
        texts.sourceDay,
        texts.sourceDayText,
        _Tag.likely,
        [TargetSources.efsa, TargetSources.dgeEnergy],
      ),
      (
        texts.sourceTraining,
        texts.sourceTrainingText,
        _Tag.likely,
        [TargetSources.dgeEnergy],
      ),
      (texts.sourceWanted, texts.sourceWantedText, _Tag.own, const []),
      (
        texts.sourceTime,
        texts.sourceTimeText,
        _Tag.likely,
        [TargetSources.hall],
      ),
      (
        texts.sourceSurplus,
        texts.sourceSurplusText,
        _Tag.likely,
        [TargetSources.slater],
      ),
      (
        texts.sourceProtein,
        texts.sourceProteinText,
        _Tag.solid,
        [TargetSources.morton],
      ),
      (texts.sourceLean, texts.sourceLeanText, _Tag.own, const []),
      (texts.sourceSlim, texts.sourceSlimText, _Tag.own, const []),
      (
        texts.sourceKidneys,
        texts.sourceKidneysText,
        _Tag.solid,
        [TargetSources.dgeProtein],
      ),
      (
        texts.sourceRange,
        texts.sourceRangeText,
        _Tag.solid,
        [TargetSources.who],
      ),
      (
        texts.sourceLeast,
        texts.sourceLeastText,
        _Tag.likely,
        [TargetSources.aha],
      ),
      (
        texts.sourceGrams,
        texts.sourceGramsText,
        _Tag.solid,
        [TargetSources.eu, TargetSources.efsa],
      ),
      (
        texts.sourcePregnant,
        texts.sourcePregnantText,
        _Tag.solid,
        [TargetSources.efsa],
      ),
    ];
    return AppPage(
      title: texts.targetSources,
      onBack: () => closePage(context),
      children: [
        AppText(
          texts.sourcesText,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (title, text, tag, addresses) in all)
              AppRow(
                title,
                text: text,
                trailing: AppTag(switch (tag) {
                  _Tag.solid => texts.tagSolid,
                  _Tag.likely => texts.tagLikely,
                  _Tag.own => texts.tagOwn,
                }),
                isLast: title == all.last.$1,
                onTap: addresses.isEmpty
                    ? null
                    : () => unawaited(_copy(context, addresses)),
              ),
          ],
        ),
      ],
    );
  }
}
