// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/basic_foods.dart';
import '../data/kitchen_weights.dart';
import '../data/open_food_facts.dart';
import '../domain/nutrition/nutrient.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/weights.dart';
import 'app_rows.dart';

/// What the licence of the basic foods asks the app to say: whose they are,
/// under which licence, and what we changed (docs/THIRD_PARTY.md).
class FoodsCredit extends StatelessWidget {
  const FoodsCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppRow(texts.citation, text: basicFoodsCredit),
        AppRow(
          texts.licence,
          text: '$basicFoodsLicence\n$basicFoodsLicenceLink',
        ),
        AppRow(
          texts.whatWeChanged,
          text: texts.whatWeChangedText('${Nutrient.all.length}', '138'),
          isLast: true,
        ),
      ],
    );
  }
}

/// How the source of the kitchen weights asks to be named, and that not all of
/// them come from there (docs/THIRD_PARTY.md).
class WeightsCredit extends StatelessWidget {
  const WeightsCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppRow(
          texts.weightsFrom,
          text: '${texts.weightsFromText}\n${texts.aboutSpoons}',
        ),
        AppRow(texts.weightsCitation, text: kitchenWeightsCredit, isLast: true),
      ],
    );
  }
}

/// Whose the values of packaged products are, and under which licences
/// (docs/THIRD_PARTY.md). Stands wherever such values are shown.
class OpenFoodFactsCredit extends StatelessWidget {
  const OpenFoodFactsCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppRow(
          texts.citation,
          text: '$openFoodFactsName\n$openFoodFactsAddress',
        ),
        AppRow(
          texts.licence,
          text:
              '$openFoodFactsLicence\n$openFoodFactsLicenceLink\n'
              '$openFoodFactsContents\n$openFoodFactsContentsLink',
          isLast: true,
        ),
      ],
    );
  }
}
