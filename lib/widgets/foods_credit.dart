// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/basic_foods.dart';
import '../domain/nutrition/nutrient.dart';
import '../l10n/generated/app_texts.dart';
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
