// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../data/basic_foods.dart';
import '../data/food_catalogue.dart';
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

/// Finds a food by what is typed. The page stays open when one is picked, so
/// that a wrong one leads back to what was typed.
class SearchPage extends StatelessWidget {
  const SearchPage({
    super.key,
    required this.openFoods,
    required this.oftenUsed,
    required this.onPick,
    this.isNewMeal = false,
  });

  final OpenFoods openFoods;

  /// Whether the food begins a new meal although one is open. The title says so,
  /// and a line what becomes of the open one.
  final bool isNewMeal;

  /// Gets the context of this page, to open the next one from it.
  final void Function(BuildContext context, BasicFood food) onPick;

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
    ),
  );

  String _title(AppTexts texts) => isNewMeal ? texts.newMeal : texts.addFood;
}

class _Search extends StatefulWidget {
  const _Search({
    required this.title,
    required this.isNewMeal,
    required this.foods,
    required this.oftenUsed,
    required this.onPick,
  });

  final String title;
  final bool isNewMeal;
  final FoodCatalogue foods;
  final List<String> oftenUsed;
  final void Function(BuildContext context, BasicFood food) onPick;

  @override
  State<_Search> createState() => _SearchState();
}

class _SearchState extends State<_Search> {
  final _controller = TextEditingController();
  late var _found = widget.foods.find('');

  @override
  void didUpdateWidget(_Search old) {
    super.didUpdateWidget(old);
    if (widget.foods != old.foods) _find();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _find() => _found = widget.foods.find(_controller.text);

  void _searchFor(String word) {
    _controller.value = TextEditingValue(
      text: word,
      selection: TextSelection.collapsed(offset: word.length),
    );
    setState(_find);
  }

  void _pick(BasicFood food) => widget.onPick(context, food);

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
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
        if (_controller.text.trim().isEmpty) ...[
          if (widget.isNewMeal)
            AppText(
              texts.openMealStays,
              AppTextStyle.body,
              color: context.colors.muted,
            ),
          OftenUsed(
            foods: widget.foods,
            codes: widget.oftenUsed,
            onPick: _pick,
          ),
        ] else if (_found.foods.isEmpty)
          _NothingFound(
            text: _controller.text.trim(),
            foods: widget.foods,
            onSearch: _searchFor,
          ),
      ],
    );
  }

  /// Only the rows in sight are built, so a key costs no more than one screen.
  Widget _results(AppTexts texts) {
    final (:foods, :total, isGuess: _) = _found;
    if (foods.isEmpty) return const SliverToBoxAdapter();
    final hasMore = total > foods.length;
    return SliverSemantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: true,
      label: texts.foodsFound(total),
      sliver: SliverList.builder(
        itemCount: foods.length + (hasMore ? 1 : 0),
        itemBuilder: (context, i) => i == foods.length
            ? Padding(
                padding: const EdgeInsets.only(top: AppSizes.gap),
                child: AppText(
                  texts.firstFoods(foods.length, total),
                  AppTextStyle.note,
                  color: context.colors.muted,
                ),
              )
            : _row(texts, foods[i], isLast: i == foods.length - 1),
      ),
    );
  }

  Widget _row(AppTexts texts, BasicFood food, {required bool isLast}) => AppRow(
    widget.foods.nameOf(food),
    text: [
      ?exactNames(texts, widget.foods, food, inList: true),
      texts.caloriesPer100Grams(food.per100Grams),
    ].join('\n'),
    isLast: isLast,
    onTap: () => _pick(food),
  );
}

/// The page NotFound of the pictures. It offers only what works already;
/// scanning a package and typing a food in come with M4.
class _NothingFound extends StatelessWidget {
  const _NothingFound({
    required this.text,
    required this.foods,
    required this.onSearch,
  });

  final String text;
  final FoodCatalogue foods;
  final ValueChanged<String> onSearch;

  /// The words of [text] that surely find something, at most three.
  Iterable<String> get _words => {
    for (final word in text.split(RegExp(r'[\s,;/()]+')))
      if (word != text && word.length > 2) word,
  }.where((word) => !foods.find(word, limit: 1).isGuess).take(3);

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

/// The foods to pick without typing.
class OftenUsed extends StatelessWidget {
  const OftenUsed({
    super.key,
    required this.foods,
    required this.codes,
    required this.onPick,
  });

  final FoodCatalogue foods;
  final List<String> codes;
  final ValueChanged<BasicFood> onPick;

  @override
  Widget build(BuildContext context) {
    // A food can be missing in a newer food file.
    final found = [for (final code in codes) ?foods.foods[code]];
    // No heading with nothing below it.
    if (found.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSizes.gap,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSizes.smallGap),
          child: AppHeading(
            AppTexts.of(context).oftenUsed,
            style: AppTextStyle.sectionTitle,
          ),
        ),
        Wrap(
          spacing: AppSizes.smallGap,
          runSpacing: AppSizes.gap,
          children: [
            for (final food in found)
              AppChip(
                [
                  foods.nameOf(food),
                  // An everyday name is no translation.
                  if (foods.nameOf(food) == foods.translationOf(food))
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
