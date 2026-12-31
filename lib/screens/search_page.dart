// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/gym_view.dart';
import '../app/own_foods.dart';
import '../app/theme.dart';
import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/product_store.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/food_names.dart';
import '../widgets/navigation.dart';
import 'foods_gate.dart';
import 'my_foods_page.dart';
import 'own_food_pages.dart';

/// Finds a food by what is typed. The page stays open when one is picked, so
/// that a wrong one leads back to what was typed.
class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    required this.openFoods,
    required this.oftenUsed,
    required this.onPick,
    this.ownFoods,
    this.onScan,
    this.isNewMeal = false,
    this.onJustNumber,
  });

  final OpenFoods openFoods;

  /// If somebody wants to log what they ate: it leads to a number of calories
  /// without a food, and gets the name that was typed.
  final void Function(BuildContext context, String name)? onJustNumber;

  /// Whether the food begins a new meal although one is open. The title says so,
  /// and a line what becomes of the open one.
  final bool isNewMeal;

  /// Gets the context of this page, to open the next one from it.
  final void Function(BuildContext context, Food food) onPick;

  /// The user's own foods. Without them only the basic ones are found, and none
  /// can be added.
  final OwnFoodPages? ownFoods;

  /// Leads to scanning a package. Gets the context of this page.
  final void Function(BuildContext context)? onScan;

  /// The codes of the foods to offer before anything is typed.
  final List<String> oftenUsed;

  @override
  Widget build(BuildContext context) => FoodsGate(
    openFoods: openFoods,
    title: _title(AppTexts.of(context)),
    onBack: () => closePage(context),
    builder: (context, foods) => _Search(
      title: _title(AppTexts.of(context)),
      isNewMeal: isNewMeal,
      foods: foods,
      oftenUsed: oftenUsed,
      onPick: onPick,
      ownFoods: ownFoods,
      onScan: onScan,
      onJustNumber: onJustNumber,
    ),
  );

  String _title(AppTexts texts) => onJustNumber != null
      ? texts.whichFood
      : isNewMeal
      ? texts.newMeal
      : texts.addFood;
}

class _Search extends StatefulWidget {
  const _Search({
    required this.title,
    required this.isNewMeal,
    required this.foods,
    required this.oftenUsed,
    required this.onPick,
    required this.ownFoods,
    required this.onScan,
    required this.onJustNumber,
  });

  final String title;
  final bool isNewMeal;
  final FoodCatalogue foods;
  final List<String> oftenUsed;
  final void Function(BuildContext context, Food food) onPick;
  final OwnFoodPages? ownFoods;
  final void Function(BuildContext context)? onScan;
  final void Function(BuildContext context, String name)? onJustNumber;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _controller = TextEditingController();
  late var _found = _findAll('');

  OwnFoods? get _own => widget.ownFoods?.foods;

  @override
  void initState() {
    super.initState();
    _own?.addListener(_onOwnFoods);
  }

  @override
  void didUpdateWidget(_Search old) {
    super.didUpdateWidget(old);
    if (widget.foods != old.foods) _find();
  }

  @override
  void dispose() {
    _own?.removeListener(_onOwnFoods);
    _controller.dispose();
    super.dispose();
  }

  void _onOwnFoods() => setState(_find);

  void _find() => _found = _findAll(_controller.text);

  FoundOfAll _findAll(String text, {int limit = 20}) {
    if (_own case final own?) {
      return own.findAmongAll(widget.foods, text, limit: limit);
    }
    final (:foods, ranks: _, :total, :isGuess) = widget.foods.find(
      text,
      limit: limit,
    );
    return (foods: foods, total: total, isGuess: isGuess);
  }

  void _searchFor(String word) {
    _controller.value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
    );
    setState(_find);
  }

  void _pick(Food food) => widget.onPick(context, food);

  /// The new food goes straight on to its amount.
  void _add(OwnFoodPages pages) => pages.openNew(
    context,
    name: asName(_controller.text),
    onSaved: (food) {
      if (mounted) _pick(food);
    },
  );

  VoidCallback? get _onJustNumber => switch (widget.onJustNumber) {
    final open? => () => open(context, asName(_controller.text)),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final pages = widget.ownFoods;
    return AppPage(
      title: widget.title,
      onBack: () => closePage(context),
      list: _results(texts),
      children: [
        AppField(
          texts.searchLabel,
          controller: _controller,
          hint: texts.searchHint,
          icon: AppIcons.search,
          hasFocusAtFirst: true,
          action: TextInputAction.search,
          // Longer than any name of a food.
          inputFormatters: [LengthLimitingTextInputFormatter(200)],
          onChanged: (_) => setState(_find),
        ),
        if (_own case final own? when own.problem != null) ...[
          AppNote(
            texts.ownFoodsUnread,
            icon: AppIcons.warning,
            isWarning: true,
          ),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(own.load()),
          ),
        ],
        if (_controller.text.trim().isEmpty) ...[
          if (widget.isNewMeal)
            AppText(
              texts.openMealStays,
              AppTextStyle.body,
              color: context.colors.muted,
            ),
          OftenUsed(
            foods: widget.foods,
            ownFoods: _own,
            codes: widget.oftenUsed,
            onPick: _pick,
          ),
          if (widget.onScan case final onScan?)
            ScanRow(onTap: () => onScan(context), isLast: pages == null),
          if (pages != null)
            AppRow(
              texts.myFoods,
              text: texts.myFoodsText,
              icon: AppIcons.apple,
              isLast: true,
              onTap: () => pages.openList(context, onPick: widget.onPick),
            ),
        ] else if (_found.foods.isEmpty)
          _NothingFound(
            text: _controller.text.trim(),
            finds: (word) => !_findAll(word, limit: 1).isGuess,
            onSearch: _searchFor,
            onScan: switch (widget.onScan) {
              final onScan? => () => onScan(context),
              null => null,
            },
            onAdd: pages == null ? null : () => _add(pages),
            onJustNumber: _onJustNumber,
          )
        else if (pages != null)
          AppButton(
            texts.notInList,
            kind: ButtonKind.link,
            icon: AppIcons.edit,
            onTap: () => _add(pages),
          ),
      ],
    );
  }

  /// Only the rows in sight are built, so a key costs no more than one screen.
  Widget _results(AppTexts texts) {
    final (:foods, :total, isGuess: _) = _found;
    final pages = widget.ownFoods;
    if (foods.isEmpty) return const SliverToBoxAdapter();
    final hasMore = total > foods.length;
    return SliverSemantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: texts.foodsFound(total),
      sliver: SliverList.builder(
        itemCount: foods.length + 1,
        itemBuilder: (context, i) => i < foods.length
            ? _row(texts, foods[i], isLast: i == foods.length - 1)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSizes.gap),
                      child: AppText(
                        texts.firstFoods(foods.length, total),
                        AppTextStyle.note,
                        color: context.colors.muted,
                      ),
                    ),
                  // Whoever has read to the end of a long list no longer sees
                  // the button above it.
                  if (pages != null && foods.length > _oneScreen)
                    AddItYourselfRow(onTap: () => _add(pages)),
                  if (_onJustNumber case final onTap?)
                    JustNumberRow(onTap: onTap),
                ],
              ),
      ),
    );
  }

  /// More rows than this never stand on one screen.
  static const _oneScreen = 10;

  Widget _row(AppTexts texts, Food food, {required bool isLast}) => AppRow(
    foodName(widget.foods, food),
    text: [
      if (food is BasicFood)
        ?exactNames(texts, widget.foods, food, inList: true),
      texts.valuesPer100Grams(
        food.per100Grams,
        isGym: GymView.of(context),
        isPer100Millilitres: food.isPer100Millilitres,
      ),
    ].join('\n'),
    trailing: switch (food) {
      BasicFood() => null,
      Product() => AppTag(texts.scanned),
      _ => AppTag(texts.mine),
    },
    isLast: isLast,
    onTap: () => _pick(food),
  );
}

/// Leads to scanning a package.
class ScanRow extends StatelessWidget {
  const ScanRow({super.key, required this.onTap, this.isLast = false});

  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppRow(
      texts.scanPackage,
      text: texts.needsInternet,
      icon: AppIcons.barcode,
      isLast: isLast,
      onTap: onTap,
    );
  }
}

/// The page NotFound of the pictures.
class _NothingFound extends StatelessWidget {
  const _NothingFound({
    required this.text,
    required this.finds,
    required this.onSearch,
    required this.onScan,
    required this.onAdd,
    required this.onJustNumber,
  });

  final String text;

  /// Whether there surely is something for a word.
  final bool Function(String word) finds;
  final ValueChanged<String> onSearch;
  final VoidCallback? onScan;
  final VoidCallback? onAdd;
  final VoidCallback? onJustNumber;

  /// The words of [text] that surely find something, at most three.
  Iterable<String> get _words => {
    for (final word in text.split(RegExp(r'[\s,;/()]+')))
      if (word != text && word.length > 2) word,
  }.where(finds).take(3);

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final words = _words.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        Semantics(
          liveRegion: true,
          child: AppHeading(
            texts.nothingFound(text),
            style: AppTextStyle.pageTitle,
          ),
        ),
        if (onScan != null || onAdd != null)
          Column(
            children: [
              if (onScan case final onScan?)
                ScanRow(onTap: onScan, isLast: onAdd == null),
              if (onAdd case final onAdd?) AddItYourselfRow(onTap: onAdd),
            ],
          ),
        if (onJustNumber case final onTap?) JustNumberRow(onTap: onTap),
        AppText(
          words.isEmpty ? texts.nothingFoundHint : texts.nothingFoundWords,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
        for (final word in words)
          AppButton(
            texts.searchFor(word),
            kind: ButtonKind.secondary,
            icon: AppIcons.search,
            onTap: () => onSearch(word),
          ),
      ],
    );
  }
}

/// Leads to a number of calories, for whoever does not know more.
class JustNumberRow extends StatelessWidget {
  const JustNumberRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppRow(
      texts.eatenOut,
      text: texts.eatenOutText,
      icon: AppIcons.edit,
      isLast: true,
      onTap: onTap,
    );
  }
}

/// The foods to pick without typing.
class OftenUsed extends StatelessWidget {
  const OftenUsed({
    super.key,
    required this.foods,
    this.ownFoods,
    required this.codes,
    required this.onPick,
  });

  final FoodCatalogue foods;
  final OwnFoods? ownFoods;
  final List<String> codes;
  final ValueChanged<Food> onPick;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // A food can be missing in a newer food file, or be deleted.
    final found = <Food>[
      for (final code in codes)
        ?(foods.foods[code] ?? ownFoods?.anyWithCode(code)),
    ];
    // No heading with nothing below it.
    if (found.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSizes.gap,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSizes.smallGap),
          child: AppHeading(texts.oftenUsed, style: AppTextStyle.sectionTitle),
        ),
        Wrap(
          spacing: AppSizes.smallGap,
          runSpacing: AppSizes.gap,
          children: [
            for (final food in found)
              AppChip(
                [
                  foodName(foods, food),
                  if (food is Product)
                    '(${texts.scanned})'
                  else if (food is! BasicFood)
                    '(${texts.mine})'
                  // An everyday name is no translation.
                  else if (foods.nameOf(food) == foods.translationOf(food))
                    '(${food.originalName})',
                ].join('\n'),
                isSelected: null,
                onTap: () => onPick(food),
              ),
          ],
        ),
      ],
    );
  }
}
