// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../data/app_database.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../domain/pot.dart';
import '../domain/recipe_note.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/waiting_page.dart';
import 'foods_gate.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'saving.dart';
import 'search_page.dart';

/// The first tab: begins a meal, or goes on with the unfinished one.
class CookPage extends StatefulWidget {
  const CookPage({
    super.key,
    required this.store,
    required this.openFoods,
    this.pages,
  });

  final AppDatabase store;
  final OpenFoods openFoods;

  /// Shared with the tab Recipes. On its own the page has some of its own.
  final MealPages? pages;

  @override
  State<CookPage> createState() => _CookPageState();
}

class _CookPageState extends State<CookPage> with Saving {
  late final _pages =
      widget.pages ??
      MealPages(store: widget.store, openFoods: widget.openFoods);

  Cooking get _cooking => _pages.cooking;

  @override
  void initState() {
    super.initState();
    _pages.addListener(_onChange);
  }

  @override
  void dispose() {
    _pages.removeListener(_onChange);
    if (widget.pages == null) _pages.dispose();
    super.dispose();
  }

  void _onChange() => setState(() {});

  Future<void> _goToEarlier() async {
    if (isHasty) return;
    final isThere = await save(_cooking.goToEarlier);
    if (isThere && mounted) _pages.openMeal(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return FoodsGate(
      openFoods: widget.openFoods,
      title: texts.cookTitle,
      hasSign: true,
      builder: (context, foods) {
        // Nobody begins a new meal before it is known that there is one.
        if (!_cooking.isLoaded) {
          return WaitingPage(title: texts.cookTitle, hasSign: true);
        }
        final meal = _cooking.meal;
        final hasMeal = _pages.hasMeal;
        final problem = _cooking.readProblem;
        return AppPage(
          title: texts.cookTitle,
          hasSign: true,
          children: [
            if (problem != null) AppNote(texts.mealUnread),
            if (meal != null && hasMeal)
              _GoOnBox(meal, onTap: () => _pages.openMeal(context)),
            if (_cooking.earlier case final earlier?)
              AppButton(
                texts.earlierMeal(contentOf(texts, earlier)),
                kind: ButtonKind.secondary,
                onTap: () => unawaited(_goToEarlier()),
              ),
            if (saveProblem case final problem?) NotSavedNote(problem),
            _SearchButton(
              hint: hasMeal ? texts.startNew : texts.searchHint,
              onTap: () => _pages.beginMeal(context, foods),
            ),
            AppButton(
              texts.scanPackage,
              kind: ButtonKind.secondary,
              icon: AppIcons.barcode,
              onTap: () => _pages.beginMealByScan(context),
            ),
            if (_pages.pots.left > Portions.none)
              AppRow(
                texts.cookedAhead,
                icon: AppIcons.pot,
                text: texts.portionsLeft(_pages.pots.left.number),
                isLast: true,
                onTap: () => _pages.openPots(context),
              ),
            if (!hasMeal) ...[
              OftenUsed(
                foods: foods,
                ownFoods: _pages.ownFoods.foods,
                codes: _pages.oftenUsedOf(foods),
                onPick: (food) => _pages.beginMealWith(context, food),
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSizes.page),
                child: AppText(
                  texts.pickFoods,
                  AppTextStyle.body,
                  color: context.colors.muted,
                  align: TextAlign.center,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Leads back to the unfinished meal.
class _GoOnBox extends StatelessWidget {
  const _GoOnBox(this.meal, {required this.onTap});

  final OpenMeal meal;
  final VoidCallback onTap;

  String _content(AppTexts texts, {required bool isGym}) {
    // Values of nothing would only confuse.
    if (meal.ingredients.isEmpty) {
      return shortened(startOfNote(meal.note ?? ''), most: 60);
    }
    final foods = contentOf(texts, meal);
    return texts.hasValues(meal.total, isGym: isGym)
        ? texts.soFar(
            foods,
            texts.values(meal.total, isGym: isGym, isInside: true),
          )
        : '$foods\n${texts.values(meal.total, isGym: isGym)}';
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    final isGym = GymView.of(context);
    return AppBox(
      onTap: onTap,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppText(texts.goOnWithMeal, AppTextStyle.switchTitle),
                  AppText(
                    _content(texts, isGym: isGym),
                    AppTextStyle.note,
                    color: muted,
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppSizes.gap),
            AppIcon(AppIcons.next, color: muted),
          ],
        ),
      ],
    );
  }
}

/// Looks like the search field of the page it opens.
class _SearchButton extends StatelessWidget {
  const _SearchButton({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = AppTexts.of(context);
    return Tappable(
      onTap: onTap,
      label: texts.searchLabel,
      hint: hint,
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
                child: AppText(hint, AppTextStyle.body, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
