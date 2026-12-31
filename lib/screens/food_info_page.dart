// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/basic_foods.dart';
import '../domain/nutrition/nutrients.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/weights.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/foods_credit.dart';
import '../widgets/navigation.dart';

/// Says where the values of a basic food come from, and what a piece or a spoon
/// of it weighs.
class FoodInfoPage extends StatelessWidget {
  const FoodInfoPage({
    super.key,
    required this.name,
    required this.translation,
    required this.food,
    required this.per100Grams,
    this.weights,
    this.onCopy,
  });

  /// What the app calls it.
  final String name;

  /// The full name if software translated it, otherwise null.
  final String? translation;

  final BasicFood food;

  /// The values that count: those of the food, or an ingredient's own copy.
  final Nutrients per100Grams;

  /// What a piece or a spoon of it weighs ([FoodWeights]).
  final Widget? weights;

  /// Makes a food of the user's own from it. Gets the context of this page.
  final void Function(BuildContext context)? onCopy;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: name,
      subtitle: texts.whereFrom,
      onBack: () => closePage(context),
      children: [
        Per100GramsNumbers(
          per100Grams,
          label: texts.withOunces(texts.hundredGramsHave),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(texts.valuesAreFor, text: texts.ediblePart),
            AppRow(texts.valuesFrom, text: texts.valuesFromText),
            ?weights,
            if (translation case final name?)
              AppRow(
                texts.translatedName,
                text: '$name\n${texts.translatedBySoftware}',
              ),
            AppRow(texts.nameInDatabase, text: food.originalName),
            const FoodsCredit(),
          ],
        ),
        if (onCopy case final onCopy?) ...[
          AppText(
            texts.copyAndChangeText,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
          AppButton(
            texts.copyAndChange,
            kind: ButtonKind.secondary,
            onTap: () => onCopy(context),
          ),
        ],
      ],
    );
  }
}

/// Where the values of an own food come from.
sealed class FoodOrigin {
  const FoodOrigin();
}

final class TypedIn extends FoodOrigin {
  const TypedIn();
}

final class CopiedFrom extends FoodOrigin {
  const CopiedFrom(this.name, {required this.isChanged});

  /// Null if that food is no longer there.
  final String? name;

  /// Whether the values are others than those of that food.
  final bool isChanged;
}

/// From Open Food Facts, and corrected by the user.
final class Corrected extends FoodOrigin {
  const Corrected();
}

/// Packages of drinks have their values for 100 ml. If nobody has said which it
/// was, the page names both.
class _ForMillilitres extends StatelessWidget {
  const _ForMillilitres({required this.isSure});

  final bool isSure;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppRow(
      texts.valuesAreFor,
      text: isSure ? texts.millilitres : texts.gramsOrMillilitres,
    );
  }
}

String _hundredHave(AppTexts texts, bool? isPer100Millilitres) =>
    switch (isPer100Millilitres) {
      true => texts.hundredMillilitresHave,
      false => texts.withOunces(texts.hundredGramsHave),
      null => texts.withOunces(texts.hundredOfEitherHave),
    };

/// Says that the values of a product come from Open Food Facts, and leads to
/// correcting them.
class ProductInfoPage extends StatelessWidget {
  const ProductInfoPage({
    super.key,
    required this.name,
    required this.per100Grams,
    required this.isPer100Millilitres,
    this.weights,
    required this.onCorrect,
  });

  final String name;
  final Nutrients per100Grams;

  /// Null if it is not known.
  final bool? isPer100Millilitres;

  /// As in [FoodInfoPage].
  final Widget? weights;

  /// Gets the context of this page.
  final void Function(BuildContext context) onCorrect;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: name,
      subtitle: texts.whereFrom,
      onBack: () => closePage(context),
      children: [
        Per100GramsNumbers(
          per100Grams,
          label: _hundredHave(texts, isPer100Millilitres),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isPer100Millilitres != false)
              _ForMillilitres(isSure: isPer100Millilitres ?? false),
            AppRow(texts.valuesFrom, text: texts.fromOpenFoodFacts),
            ?weights,
            const OpenFoodFactsCredit(),
          ],
        ),
        AppText(
          texts.correctItText,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
        AppButton(
          texts.correctIt,
          kind: ButtonKind.secondary,
          onTap: () => onCorrect(context),
        ),
      ],
    );
  }
}

/// Says where the values of an own food come from, and leads to changing them.
class OwnFoodInfoPage extends StatelessWidget {
  const OwnFoodInfoPage({
    super.key,
    required this.name,
    required this.per100Grams,
    this.weights,
    required this.origin,
    this.isPer100Millilitres = false,
    required this.isFromBasicFood,
    required this.onChange,
  });

  final String name;
  final Nutrients per100Grams;

  /// As in [FoodInfoPage]. Null if the food is not there.
  final Widget? weights;

  /// Null if the food is not there: it was deleted, or was not in the file that
  /// brought the recipe. A meal keeps its copy.
  final FoodOrigin? origin;

  /// Null if they can be those of a package and nobody has said which.
  final bool? isPer100Millilitres;

  /// Then the source of the basic foods is credited here too.
  final bool isFromBasicFood;

  /// Gets the context of this page. Null if the food is not there.
  final void Function(BuildContext context)? onChange;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: name,
      subtitle: texts.whereFrom,
      onBack: () => closePage(context),
      children: [
        Per100GramsNumbers(
          per100Grams,
          label: _hundredHave(texts, isPer100Millilitres),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (isPer100Millilitres != false)
              _ForMillilitres(isSure: isPer100Millilitres ?? false),
            AppRow(
              origin == null ? texts.notInMyFoods : texts.yourOwnFood,
              text: switch (origin) {
                null => texts.foodIsGone,
                TypedIn() => texts.typedInByYou,
                Corrected() => texts.correctedByYou,
                CopiedFrom(name: null) => texts.copiedFromGone,
                CopiedFrom(:final name?, isChanged: false) => texts.copiedFrom(
                  name,
                ),
                CopiedFrom(:final name?) => texts.copiedAndChanged(name),
              },
              isLast:
                  !isFromBasicFood && origin is! Corrected && weights == null,
            ),
            ?weights,
            if (isFromBasicFood) const FoodsCredit(),
            if (origin is Corrected) const OpenFoodFactsCredit(),
          ],
        ),
        if (onChange case final onChange?)
          AppButton(
            texts.change,
            kind: ButtonKind.secondary,
            onTap: () => onChange(context),
          ),
      ],
    );
  }
}
