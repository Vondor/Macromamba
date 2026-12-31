// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/gym_view.dart';
import '../app/own_foods.dart';
import '../app/theme.dart';
import '../data/food.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/food_search.dart';
import '../domain/recipe_names.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/waiting_page.dart';
import 'own_food_pages.dart';
import 'saving.dart';

/// All foods the user has added or scanned.
class MyFoodsPage extends StatefulWidget {
  const MyFoodsPage({super.key, required this.pages, this.onPick});

  final OwnFoodPages pages;

  /// Gets the context of this page and the food for a meal. If null, a tap
  /// leads to changing the food.
  final void Function(BuildContext context, Food food)? onPick;

  @override
  State<MyFoodsPage> createState() => _MyFoodsPageState();
}

class _MyFoodsPageState extends State<MyFoodsPage> with Saving {
  final _controller = TextEditingController();

  /// They stay in their places until the page is left, with the way back.
  final _deleted = <OwnFood>[];

  /// The one that [saveProblem] is about.
  String? _tried;

  OwnFoods get _foods => widget.pages.foods;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _add() {
    if (isSaving) return;
    final typed = _controller.text.trim();
    widget.pages.openNew(
      context,
      // What was searched here and not found is what is to be added.
      name: typed.isNotEmpty && _shown(typed).isEmpty ? asName(typed) : '',
      onSaved: (food) {
        if (!mounted) return;
        widget.onPick?.call(context, food);
      },
    );
  }

  void _open(Food food) {
    if (isSaving) return;
    if (widget.onPick case final onPick?) return onPick(context, food);
    if (food is! OwnFood) {
      return widget.pages.openProduct(
        context,
        food,
        name: _nameOf(food),
        per100Grams: food.per100Grams,
      );
    }
    widget.pages.openChange(
      context,
      food,
      onDeleted: (food) {
        if (mounted) setState(() => _deleted.add(food));
      },
    );
  }

  Future<void> _undo(OwnFood food) async {
    if (isSaving) return;
    _tried = food.id;
    await save(() async {
      await _foods.restore(food);
      _deleted.remove(food);
    });
  }

  static String _nameOf(Food food) => switch (food) {
    OwnFood(:final name) || Product(:final name) => name,
    _ => '',
  };

  /// Those that fit, with the scanned and the deleted ones in between.
  List<Food> _shown(String typed) {
    final found = _foods.find(typed);
    final others = [
      ..._foods.findProducts(typed),
      for (final it in _deleted)
        if (nameFits(plainName(it.name), plainName(typed))) it,
    ];
    if (others.isEmpty) return found;
    return [...found, ...others]
      ..sort((a, b) => plainName(_nameOf(a)).compareTo(plainName(_nameOf(b))));
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: _foods,
      builder: (context, _) => _foods.isLoaded
          ? _page(context)
          : WaitingPage(title: AppTexts.of(context).myFoods, onBack: goBack),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final typed = _controller.text.trim();
    final shown = _shown(typed);
    final isEmpty =
        _foods.count == 0 && _foods.products.isEmpty && _deleted.isEmpty;
    return AppPage(
      title: texts.myFoods,
      onBack: goBack,
      // An empty page has a button for it.
      action: isEmpty && _foods.problem == null
          ? null
          : IconAction(AppIcons.plus, label: texts.addOwnFood, onTap: _add),
      list: _list(texts, shown, isSearch: typed.isNotEmpty),
      children: [
        if (_foods.problem != null) ...[
          AppNote(
            texts.ownFoodsUnread,
            icon: AppIcons.warning,
            isWarning: true,
          ),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_foods.load()),
          ),
        ],
        if (!isEmpty)
          AppField(
            texts.searchMyFoods,
            controller: _controller,
            hint: texts.searchMyFoods,
            icon: AppIcons.search,
            action: TextInputAction.search,
            inputFormatters: [LengthLimitingTextInputFormatter(200)],
            onChanged: (_) => setState(() {}),
          )
        else if (_foods.problem == null) ...[
          const SizedBox(height: AppSizes.page),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.apple,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          AppHeading(texts.noOwnFoods),
          AppText(texts.noOwnFoodsText, AppTextStyle.lead),
          AppButton(texts.addOwnFood, onTap: _add),
        ],
        if (!isEmpty && shown.isEmpty) ...[
          Semantics(
            liveRegion: true,
            child: AppHeading(
              texts.nothingFound(typed),
              style: AppTextStyle.pageTitle,
            ),
          ),
          AddItYourselfRow(onTap: _add),
        ],
      ],
    );
  }

  /// Only the rows in sight are built.
  Widget _list(AppTexts texts, List<Food> shown, {required bool isSearch}) {
    if (shown.isEmpty) return const SliverToBoxAdapter();
    return SliverSemantics(
      container: true,
      explicitChildNodes: true,
      liveRegion: isSearch,
      label: isSearch ? texts.foodsFound(shown.length) : null,
      sliver: SliverList.builder(
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final food = shown[i];
          final isLast = i == shown.length - 1;
          if (food is OwnFood && _deleted.contains(food)) {
            return _deletedRow(texts, food, isLast);
          }
          final values = texts.valuesPer100Grams(
            food.per100Grams,
            isGym: GymView.of(context),
            isPer100Millilitres: food.isPer100Millilitres,
          );
          return AppRow(
            key: ValueKey(food.code),
            _nameOf(food),
            text: switch (food) {
              OwnFood(copiedFromSource: null) => texts.listTypedIn(values),
              OwnFood() => texts.listCopied(values),
              _ => texts.listScanned(values),
            },
            isLast: isLast,
            onTap: () => _open(food),
          );
        },
      ),
    );
  }

  Widget _deletedRow(AppTexts texts, OwnFood food, bool isLast) => Column(
    key: ValueKey('${food.id} deleted'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MergeSemantics(
        child: Semantics(
          liveRegion: true,
          child: AppRow(
            texts.foodDeleted(food.name),
            isLast: isLast,
            trailing: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: context.hasLargeText ? 1000 : 150,
              ),
              child: AppText(
                texts.undo,
                AppTextStyle.label,
                color: context.colors.accent,
              ),
            ),
            onTap: () => unawaited(_undo(food)),
          ),
        ),
      ),
      if (saveProblem case final problem? when _tried == food.id)
        NotSavedNote(problem),
    ],
  );
}

/// The way on when a search finds nothing.
class AddItYourselfRow extends StatelessWidget {
  const AddItYourselfRow({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppRow(
      texts.addItYourself,
      text: texts.onlyOnce,
      icon: AppIcons.edit,
      isLast: true,
      onTap: onTap,
    );
  }
}

/// What was typed into a search field, as the name of a food: without the
/// amount, which is asked for next.
String asName(String typed) {
  final name = nameWithoutAmount(typed);
  final text = name.isEmpty ? typed.trim() : name;
  final first = text.characters.firstOrNull ?? '';
  return first.toUpperCase() + text.substring(first.length);
}
