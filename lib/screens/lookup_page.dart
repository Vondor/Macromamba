// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/open_food_facts.dart';
import '../data/product_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/nutrient_names.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/foods_credit.dart';
import 'saving.dart';
import 'scan_page.dart';
import 'scan_pages.dart';

/// Asks Open Food Facts about a barcode as soon as it opens, and then the user
/// whether the answer is right. Whatever the answer, there is a way on.
class LookupPage extends StatefulWidget {
  const LookupPage(
    this.scanning, {
    super.key,
    required this.barcode,
    required this.isTyped,
  });

  final Scanning scanning;

  /// As it is stored.
  final String barcode;

  /// Then the page below still has the number.
  final bool isTyped;

  @override
  State<LookupPage> createState() => _LookupPageState();
}

class _LookupPageState extends State<LookupPage> with Saving {
  /// Null while the app waits.
  Lookup? _answer;

  @override
  void initState() {
    super.initState();
    unawaited(_ask());
  }

  Future<void> _ask() async {
    final answer = await widget.scanning.pages.list.lookUp(widget.barcode);
    if (!mounted) return;
    beginHasty();
    setState(() => _answer = answer);
  }

  void _askAgain() {
    if (isHasty || _answer == null) return;
    setState(() => _answer = null);
    unawaited(_ask());
  }

  /// Only now the values count, and are stored.
  Future<void> _accept(ListedProduct product, String name) async {
    if (isHasty) return;
    late final Product kept;
    final isKept = await save(
      () async => kept = await widget.scanning.pages.ownFoods.foods.keepProduct(
        product,
        name,
      ),
    );
    if (isKept && mounted) widget.scanning.finish(context, kept);
  }

  void _correct(ListedProduct product, String name) {
    if (isHasty || isSaving) return;
    widget.scanning.pages.ownFoods.openCorrection(
      context,
      product,
      name,
      barcode: product.barcode,
      onSaved: (food) {
        if (mounted) widget.scanning.finish(context, food);
      },
    );
  }

  void _typeIn() {
    if (isHasty) return;
    widget.scanning.pages.ownFoods.openNew(
      context,
      barcode: widget.barcode,
      onSaved: (food) {
        if (mounted) widget.scanning.finish(context, food);
      },
    );
  }

  void _search() {
    if (!isHasty) widget.scanning.search(context);
  }

  /// For the day, when nobody has the numbers of the package at hand.
  Widget? _justNumber(AppTexts texts) => widget.scanning.takesJustNumber
      ? AppButton(
          texts.justGuessCalories,
          kind: ButtonKind.quiet,
          onTap: () {
            if (!isHasty) widget.scanning.justNumber(context);
          },
        )
      : null;

  void _scanAgain() {
    if (isHasty) return;
    widget.isTyped ? goBack() : widget.scanning.scanAgain(context);
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(switch (_answer) {
    null => _waiting(context),
    ProductFound(:final product) => _check(context, product),
    ProductMissing() => _toTypeIn(
      (texts) => texts.notKnownYet,
      (texts) => texts.notKnownYetText,
    ),
    ProductWithoutValues() => _toTypeIn(
      (texts) => texts.withoutValues,
      (texts) => texts.withoutValuesText,
    ),
    LookupFailed(problem: LookupProblem.nonsense) => _toTypeIn(
      (texts) => texts.valuesImpossible,
      (texts) => texts.valuesImpossibleText,
      isWarning: true,
    ),
    LookupFailed(problem: LookupProblem.offline) => _failed(
      AppIcons.wifi,
      (texts) => texts.noInternet,
      (texts) => texts.noInternetText,
      triesFirst: false,
    ),
    LookupFailed(problem: LookupProblem.slow) => _failed(
      AppIcons.wifi,
      (texts) => texts.answerSlow,
      (texts) => texts.answerSlowText,
    ),
    LookupFailed(problem: LookupProblem.tooMany) => _failed(
      AppIcons.warning,
      (texts) => texts.tooManyLookups,
      (texts) => texts.tooManyLookupsText,
    ),
    LookupFailed(problem: LookupProblem.unavailable) => _failed(
      AppIcons.warning,
      (texts) => texts.listUnavailable,
      (texts) => texts.listUnavailableText,
    ),
  });

  Widget _waiting(BuildContext context) => AppPage(
    title: AppTexts.of(context).scanPackage,
    onBack: goBack,
    isCentered: true,
    children: [
      Semantics(
        liveRegion: true,
        child: AppText(
          AppTexts.of(context).lookingUp,
          AppTextStyle.lead,
          align: TextAlign.center,
        ),
      ),
    ],
  );

  /// The food can only come from the package itself.
  Widget _toTypeIn(
    String Function(AppTexts texts) title,
    String Function(AppTexts texts) text, {
    bool isWarning = false,
  }) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.scanPackage,
      onBack: goBack,
      isCentered: true,
      foot: [
        AppButton(texts.typeItIn, onTap: _typeIn),
        AppButton(
          widget.isTyped ? texts.checkTheNumber : texts.scanAgain,
          kind: ButtonKind.secondary,
          onTap: _scanAgain,
        ),
        ?_justNumber(texts),
      ],
      children: [
        ScanStatement(
          icon: isWarning ? AppIcons.warning : AppIcons.search,
          isWarning: isWarning,
          title: title(texts),
          text: text(texts),
        ),
      ],
    );
  }

  Widget _failed(
    AppIcons icon,
    String Function(AppTexts texts) title,
    String Function(AppTexts texts) text, {
    bool triesFirst = true,
  }) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.scanPackage,
      onBack: goBack,
      isCentered: true,
      foot: [
        if (triesFirst)
          AppButton(texts.tryAgain, onTap: _askAgain)
        else
          AppButton(texts.searchFoodList, onTap: _search),
        AppButton(
          texts.typeItInMyself,
          kind: ButtonKind.secondary,
          onTap: _typeIn,
        ),
        if (triesFirst)
          AppButton(
            texts.searchFoodList,
            kind: ButtonKind.quiet,
            onTap: _search,
          )
        else
          AppButton(texts.tryAgain, kind: ButtonKind.quiet, onTap: _askAgain),
        ?_justNumber(texts),
      ],
      children: [
        ScanStatement(
          icon: icon,
          isWarning: true,
          title: title(texts),
          text: text(texts),
        ),
      ],
    );
  }

  /// As on a package in the EU, and fibre.
  static const _order = [
    Nutrient.calories, Nutrient.fat, Nutrient.saturatedFat, //
    Nutrient.carbohydrates, Nutrient.sugar, Nutrient.fibre,
    Nutrient.protein, Nutrient.salt,
  ];

  Widget _check(BuildContext context, ListedProduct product) {
    final texts = AppTexts.of(context);
    final name = product.name ?? texts.productWithNumber(product.barcode);
    return AppPage(
      title: texts.isThisRight,
      onBack: goBack,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        AppButton(
          texts.yesThatsRight,
          onTap: () => unawaited(_accept(product, name)),
        ),
        AppButton(
          texts.correctIt,
          kind: ButtonKind.secondary,
          onTap: () => _correct(product, name),
        ),
      ],
      children: [
        AppHeading(
          [name, ?product.quantity].join(', '),
          style: AppTextStyle.pageTitle,
          isLive: true,
        ),
        AppText(
          texts.compareWithPackage,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
        if (product.hasDoubts)
          AppNote(texts.valuesLookOdd, icon: AppIcons.warning, isWarning: true),
        AppText(
          product.isPer100Millilitres
              ? texts.per100MillilitresFromList
              : texts.per100GramsFromList,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
        Column(
          children: [
            for (final it in _order)
              AppRow(
                texts.nutrientName(it),
                value: switch (roundForDisplay(
                  product.per100Grams[it],
                  it,
                  ShownFor.per100Grams,
                )) {
                  ShownUnknown() => texts.notInTheList,
                  final amount => texts.shownAmount(amount, it.unit),
                },
              ),
          ],
        ),
        const OpenFoodFactsCredit(),
      ],
    );
  }
}
