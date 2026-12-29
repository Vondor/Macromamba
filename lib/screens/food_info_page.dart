// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/basic_foods.dart';
import '../domain/nutrition/nutrients.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/calories_number.dart';
import '../widgets/foods_credit.dart';
import '../widgets/navigation.dart';

/// Says where the values of a basic food come from. "Copy and change" comes
/// with step M4.3 of docs/BUILD_PLAN.md, the weight of a spoon with M3.2.
class FoodInfoPage extends StatelessWidget {
  const FoodInfoPage({
    super.key,
    required this.name,
    required this.translation,
    required this.food,
    required this.per100Grams,
  });

  /// What the app calls it.
  final String name;

  /// The full name if software translated it, otherwise null.
  final String? translation;

  final BasicFood food;

  /// The values that count: those of the food, or an ingredient's own copy.
  final Nutrients per100Grams;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: name,
      subtitle: texts.whereFrom,
      onBack: () => closePage(context),
      children: [
        Per100GramsNumbers(per100Grams, label: texts.hundredGramsHave),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(texts.valuesAreFor, text: texts.ediblePart),
            AppRow(texts.valuesFrom, text: texts.valuesFromText),
            if (translation case final name?)
              AppRow(
                texts.translatedName,
                text: '$name\n${texts.translatedBySoftware}',
              ),
            AppRow(texts.nameInDatabase, text: food.originalName),
            const FoodsCredit(),
          ],
        ),
      ],
    );
  }
}

/// The i at the top of a page that is about [food].
IconAction foodInfoAction(
  BuildContext context, {
  required String name,
  required String? translation,
  required BasicFood food,
  required Nutrients per100Grams,
  required bool Function() isSaving,
}) => IconAction(
  AppIcons.info,
  label: AppTexts.of(context).whereFrom,
  onTap: () {
    // A page above this one would keep it from closing once it is stored.
    if (isSaving()) return;
    openPage(
      context,
      FoodInfoPage(
        name: name,
        translation: translation,
        food: food,
        per100Grams: per100Grams,
      ),
    );
  },
);
