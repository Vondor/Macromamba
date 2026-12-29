// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/app_database.dart';
import '../data/basic_foods.dart';
import '../data/food_catalogue.dart';
import '../data/food_uses.dart';
import '../domain/often_used.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import 'foods_gate.dart';
import 'search_page.dart';

/// The first tab. Until step M2.8 of docs/BUILD_PLAN.md brings the meal, foods
/// can only be looked up here, and the page says so.
class CookPage extends StatefulWidget {
  const CookPage({super.key, required this.store, required this.openFoods});

  final AppDatabase store;
  final OpenFoods openFoods;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> {
  var _uses = const <FoodUse>[];

  @override
  void initState() {
    super.initState();
    unawaited(_readUses());
  }

  Future<void> _readUses() async {
    try {
      final uses = await readFoodUses(widget.store);
      if (mounted) setState(() => _uses = uses);
    } catch (_) {
      // The list from before is good enough to go on with.
    }
  }

  List<String> _oftenUsed(FoodCatalogue foods) =>
      oftenUsed(_uses, exists: (code) => foods.foods[code] != null);

  Future<void> _search(FoodCatalogue foods) async {
    final messenger = ScaffoldMessenger.of(context);
    hideNotice(messenger);
    final food = await Navigator.of(context).push(
      MaterialPageRoute<BasicFood>(
        builder: (_) => SearchPage(
          openFoods: widget.openFoods,
          oftenUsed: _oftenUsed(foods),
        ),
      ),
    );
    if (food != null && mounted) _picked(messenger, foods, food);
  }

  /// Step M2.8 asks for the amount here.
  void _picked(
    ScaffoldMessengerState messenger,
    FoodCatalogue foods,
    BasicFood food,
  ) => showNotice(
    messenger,
    (texts) => texts.foodPicked(
      foods.nameOf(food),
      texts.caloriesPer100Grams(food.per100Grams),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return FoodsGate(
      openFoods: widget.openFoods,
      title: texts.cookTitle,
      builder: (context, foods) => AppPage(
        title: texts.cookTitle,
        children: [
          _SearchButton(onTap: () => unawaited(_search(foods))),
          OftenUsed(
            foods: foods,
            codes: _oftenUsed(foods),
            onPick: (food) =>
                _picked(ScaffoldMessenger.of(context), foods, food),
          ),
          Padding(
            padding: const EdgeInsets.only(top: AppSizes.smallGap),
            child: AppText(
              texts.cookingLater,
              AppTextStyle.body,
              color: context.colors.muted,
            ),
          ),
        ],
      ),
    );
  }
}

/// Looks like the search field of the page it opens.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = AppTexts.of(context);
    return Tappable(
      onTap: onTap,
      label: texts.searchLabel,
      border: colors.line,
      radius: AppSizes.fieldRadius,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSizes.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
          child: Row(
            children: [
              AppIcon(AppIcons.search, color: colors.muted),
              const SizedBox(width: 12),
              Expanded(
                child: AppText(
                  texts.searchHint,
                  AppTextStyle.body,
                  color: colors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
