// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../app/cooking.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../data/open_meal.dart';
import '../data/recipe_store.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/typed_number.dart';
import '../domain/units.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/grams_input.dart';
import '../widgets/navigation.dart';
import 'meal_page.dart';
import 'meal_pages.dart';
import 'recipe_page.dart';
import 'save_recipe_page.dart';
import 'saving.dart';

/// The pages for cooking more or less of a recipe.

/// How many times as much is in [scaled], or null if that is no whole number.
int? wholeTimes(OpenMeal recipe, OpenMeal scaled) =>
    scaled.portions % recipe.portions == 0
    ? scaled.portions ~/ recipe.portions
    : null;

/// Another amount of one ingredient, after the recipe was scaled. Nothing is
/// stored; [onAmount] gets what the user takes, or null for what the recipe
/// makes.
class ScaledIngredientPage extends StatefulWidget {
  const ScaledIngredientPage({
    super.key,
    required this.name,
    required this.recipe,
    required this.meal,
    required this.ingredient,
    required this.onAmount,
  });

  /// Of the ingredient.
  final String name;

  /// As it is stored.
  final OpenMeal recipe;

  /// The same for another number of portions, with [ingredient] in it.
  final OpenMeal meal;
  final OpenIngredient ingredient;
  final ValueChanged<OpenIngredient?> onAmount;

  @override
  State<ScaledIngredientPage> createState() => _ScaledIngredientPageState();
}

class _ScaledIngredientPageState extends State<ScaledIngredientPage> {
  final _focus = FocusNode();
  final _haste = Haste();

  /// What was typed in the field that is there.
  TypedNumber? _typed;

  /// The amount when grams or the unit were chosen last. The field shows it, and
  /// only typing or a button for more or less makes it another one.
  late var _now = widget.ingredient;

  /// Whether the field is for grams. It begins with the unit of the amount, in
  /// the gym view with grams.
  late var _isInGrams =
      widget.ingredient.entered == null || GymView.of(context);

  late final _inRecipe = widget.recipe.ingredients.firstWhere(
    (it) => it.id == widget.ingredient.id,
  );

  /// What the recipe makes for so many portions. In the units that the page has
  /// opened with, as [ScaledIngredientPage.meal].
  late final _fromRecipe = _inRecipe.scaled(
    from: widget.recipe.portions,
    to: widget.meal.portions,
    units: _units,
  );

  /// The size of a cup or a spoon while the page is open, null at first.
  Units? _unitsOrNull;
  Units get _units => _unitsOrNull!;

  KitchenCount _shownCount(Entered entered) =>
      _units.shownCount(entered.unit, entered.count);

  /// In the chosen units.
  double get _gramsOfOne =>
      gramsOfOne(_shownCount(_inRecipe.entered!), _inRecipe.grams);

  /// A third of 80 g is 26.7 g.
  static double _toRead(double grams) => grams < 10
      ? double.parse(grams.toStringAsPrecision(2))
      : (grams * 10).round() / 10;

  /// What is typed, in the unit of the recipe, or null as long as it can't go
  /// into a pot.
  OpenIngredient? get _amount {
    final typed = _typed;
    if (typed == null) return _now;
    final entered = _fromRecipe.entered;
    if (_isInGrams || entered == null) {
      return switch (gramsOf(typed)) {
        final grams? => _fromRecipe.withAmount(grams, null),
        null => null,
      };
    }
    final count = switch (typed) {
      NumberTyped(:final value) => KitchenCount.of(value),
      _ => null,
    };
    if (count == null) return null;
    // To the last thousandth what it was, not the rounded number times a weight.
    if (count == _shownCount(entered)) return _fromRecipe;
    final grams = gramsOfCount(count, _gramsOfOne);
    final stored = _units.storedCount(entered.unit, count);
    return grams > 0
        ? _fromRecipe.withAmount(grams, Entered(entered.unit, stored))
        : null;
  }

  /// The number that was most likely meant as grams, or null.
  double? get _meantGrams => switch ((_amount, _fromRecipe.entered)) {
    (OpenIngredient(entered: final now?, :final grams), final before?)
        when _typed != null &&
            isNewlyMeantAsGrams(
              now.unit,
              _shownCount(now),
              grams,
              before: _shownCount(before),
              gramsBefore: _fromRecipe.grams,
              portions: widget.meal.portions,
            ) =>
      _units.weight.gramsOf(_shownCount(now).number.toDouble()),
    _ => null,
  };

  void _takeAsGrams(double grams) {
    if (_haste.isActive) return;
    _focus.unfocus();
    setState(() {
      _isInGrams = true;
      _now = _fromRecipe.withAmount(grams, null);
      _typed = null;
    });
  }

  bool get _isFromRecipe => switch (_amount) {
    final it? =>
      it.grams == _fromRecipe.grams && it.entered == _fromRecipe.entered,
    null => false,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final units = AppTexts.of(context).units;
    if (_unitsOrNull != null && _units != units && !_isInGrams) {
      // The amount stays, and shows in the other units.
      if (_amount case final amount?) {
        _now = amount;
        _typed = null;
      }
    }
    _unitsOrNull = units;
    _haste.follow(context);
  }

  @override
  void dispose() {
    _focus.dispose();
    _haste.dispose();
    super.dispose();
  }

  void _take() {
    final amount = _amount;
    if (amount == null) return focusField(_focus);
    widget.onAmount(_isFromRecipe ? null : amount);
    closePage(context);
  }

  void _keep() {
    if (_haste.isActive) return;
    widget.onAmount(null);
    closePage(context);
  }

  /// Takes a new amount along, as on the page of an ingredient. What is no
  /// amount is not taken.
  void _back() => _isNew ? _take() : closePage(context);

  bool get _isNew => switch (_amount) {
    final it? =>
      it.grams != widget.ingredient.grams ||
          it.entered != widget.ingredient.entered,
    null => false,
  };

  String _button(AppTexts texts) {
    final amount = _amount;
    if (amount != null) {
      return toBeginningOfSentenceCase(
        texts.takeAmount(
          texts.shownAmountOf(
            amount.grams,
            amount.entered,
            isGym: GymView.of(context) && _isInGrams,
          ),
        ),
      );
    }
    final typed = _typed!;
    if (_isInGrams) return gramsButton(texts, typed, '');
    return switch (typed) {
      NothingTyped() => texts.howManyMissing,
      NumberTyped() => texts.tooLittle,
      _ => texts.checkNumbers,
    };
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final isGym = GymView.of(context);
    final wanted = texts.shownAmountOf(
      _fromRecipe.grams,
      _fromRecipe.entered,
      isGym: isGym,
    );
    final entered = widget.ingredient.entered;
    final unit = _fromRecipe.entered?.unit;
    final hasOwn =
        widget.ingredient.grams != _fromRecipe.grams ||
        entered != _fromRecipe.entered;
    void typed(TypedNumber typed) => setState(() => _typed = typed);
    return PopScope(
      canPop: !_isNew,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: AppPage(
        title: widget.name,
        onBack: _back,
        foot: [
          // As long as nothing is another amount, both would do the same.
          if (hasOwn || !_isFromRecipe)
            AppButton(
              _button(texts),
              onTap: () {
                if (!_haste.isActive) _take();
              },
            ),
          AppButton(
            toBeginningOfSentenceCase(
              hasOwn ? texts.backToAmount(wanted) : texts.keepAmount(wanted),
            ),
            kind: hasOwn || !_isFromRecipe
                ? ButtonKind.secondary
                : ButtonKind.primary,
            onTap: _keep,
          ),
        ],
        children: [
          AppText(
            switch (wholeTimes(widget.recipe, widget.meal)) {
              final times? => texts.timesWouldBe(texts.number(times), wanted),
              null => texts.portionsWouldNeed(widget.meal.portions, wanted),
            },
            AppTextStyle.lead,
            color: context.colors.muted,
          ),
          const SizedBox(height: AppSizes.gap),
          if (unit != null)
            Wrap(
              spacing: AppSizes.smallGap,
              runSpacing: AppSizes.smallGap,
              children: [
                if (isGym) _chip(_weightName(texts), isGrams: true),
                _chip(texts.counted(KitchenCount.one, unit), isGrams: false),
                if (!isGym) _chip(_weightName(texts), isGrams: true),
              ],
            ),
          if (_isInGrams || unit == null)
            GramsInput(
              texts.howMuchTaken,
              key: ValueKey((_now, unit: null)),
              initialGrams: _now.grams,
              focus: _focus,
              isIgnoring: () => _haste.isActive,
              onChanged: typed,
              onDone: _focus.unfocus,
            )
          else
            CountInput(
              texts.headOf(unit),
              key: ValueKey((_now, unit: unit, _units)),
              initialCount: switch (_now.entered) {
                final entered? => _shownCount(entered),
                null => countOfGrams(_now.grams, _gramsOfOne),
              },
              focus: _focus,
              isIgnoring: () => _haste.isActive,
              onChanged: typed,
              onDone: _focus.unfocus,
            ),
          if (_amount case final amount?) ...[
            if (!_isInGrams && unit != null) ...[
              AppText(
                texts.amountInGrams(amount.grams, amount.entered),
                AppTextStyle.unit,
                color: context.colors.muted,
                align: TextAlign.center,
              ),
              // Where an odd number such as 1.266 comes from.
              if (amount.entered == null ||
                  _shownCount(amount.entered!) != KitchenCount.one)
                AppText(
                  texts.oneWeighs(
                    texts.counted(KitchenCount.one, unit),
                    texts.enteredGrams(
                      _units == Units.us ? _gramsOfOne : _toRead(_gramsOfOne),
                    ),
                  ),
                  AppTextStyle.note,
                  color: context.colors.muted,
                  align: TextAlign.center,
                ),
            ],
            if (_meantGrams case final grams?) ...[
              Semantics(
                liveRegion: true,
                child: AppNote(
                  texts.meantGrams(
                    texts.enteredAmount(amount.grams, amount.entered),
                    texts.enteredGrams(amount.grams),
                    texts.enteredGrams(grams),
                  ),
                ),
              ),
              AppButton(
                texts.takeGrams(texts.enteredGrams(grams)),
                kind: ButtonKind.link,
                onTap: () => _takeAsGrams(grams),
              ),
            ],
            _then(texts, amount),
          ],
        ],
      ),
    );
  }

  String _weightName(AppTexts texts) => texts.chooseWeight(_units.weight);

  Widget _chip(String text, {required bool isGrams}) => AppChip(
    text,
    isSelected: _isInGrams == isGrams,
    onTap: () {
      if (_haste.isActive || _isInGrams == isGrams) return;
      _focus.unfocus();
      setState(() {
        _now = _amount ?? _now;
        _typed = null;
        _isInGrams = isGrams;
      });
    },
  );

  /// What a portion has with [amount], and what it has without a change.
  Widget _then(AppTexts texts, OpenIngredient amount) {
    final isGym = GymView.of(context);
    String values(OpenMeal meal) => isGym
        ? texts.values(meal.portion, isGym: true)
        : texts.shownServing(meal.portion, Nutrient.calories);
    final now = values(
      widget.meal.withIngredients([
        for (final it in widget.meal.ingredients)
          it.id == amount.id ? amount : it,
      ]),
    );
    final before = values(widget.recipe);
    // The same words say nothing about another amount if a value of them is not
    // all known.
    final isSame =
        _isFromRecipe ||
        (now == before &&
            widget.recipe.portion[Nutrient.calories] is KnownAmount &&
            (!isGym || widget.recipe.portion[Nutrient.protein] is KnownAmount));
    return MergeSemantics(
      child: Semantics(
        liveRegion: true,
        child: AppBox(
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: AppSizes.gap,
                children: [
                  AppText(
                    texts.portionThenHas,
                    AppTextStyle.label,
                    color: context.colors.muted,
                  ),
                  AppText(now, AppTextStyle.macroNumber),
                ],
              ),
            ),
            if (isSame || now != before)
              AppText(
                isSame ? texts.asInRecipe : texts.insteadOf(before),
                AppTextStyle.rowText,
                color: context.colors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

/// Asks whether a scaled recipe becomes a new one or takes the place of the old
/// one.
class SaveScaledPage extends StatefulWidget {
  const SaveScaledPage({
    super.key,
    required this.recipe,
    required this.scaled,
    required this.pages,
  });

  final SavedRecipe recipe;
  final OpenMeal scaled;
  final MealPages pages;

  @override
  State<SaveScaledPage> createState() => _SaveScaledPageState();
}

class _SaveScaledPageState extends State<SaveScaledPage> with Saving {
  OpenMeal get _meal => widget.recipe.meal;

  /// "Rice bowl (21 portions)", also if it was made of "Rice bowl (7 portions)".
  String _suggestion(AppTexts texts) {
    String named(String name, int portions) =>
        texts.nameForPortions(name, texts.portions(portions));
    final name = widget.recipe.name;
    final ending = named('', _meal.portions);
    return named(
      name.length > ending.length && name.endsWith(ending)
          ? name.substring(0, name.length - ending.length)
          : name,
      widget.scaled.portions,
    );
  }

  void _saveNew() {
    if (isSaving || isHasty) return;
    final texts = AppTexts.of(context);
    openPage(
      context,
      RecipeNamePage<String>(
        title: texts.asNewRecipe,
        label: texts.recipeName,
        initialName: _suggestion(texts),
        meal: widget.scaled,
        openFoods: widget.pages.openFoods,
        store: (name) =>
            widget.pages.recipes.saveScaled(_meal, widget.scaled, name),
        onStored: widget.pages.showRecipe,
        cancel: texts.dontSave,
        onCancel: closePage,
      ),
    );
  }

  Future<void> _replace() async {
    if (isSaving || isHasty) return;
    final messenger = ScaffoldMessenger.of(context);
    final isStored = await save(
      () => widget.pages.recipes.replace(_meal, widget.scaled),
    );
    if (!isStored || !mounted) return;
    closeUntil(context, RecipePage.name);
    showNotice(messenger, (texts) => texts.recipeReplaced);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final portions = widget.scaled.portions;
    return stayWhileSaving(
      AppPage(
        title: texts.saveForPortions(portions),
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppNote(texts.dontHaveToSave),
        ],
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppRow(
                texts.asNewRecipe,
                text: texts.asNewRecipeText(_suggestion(texts)),
                icon: AppIcons.copy,
                onTap: _saveNew,
              ),
              AppRow(
                texts.insteadOfOldOne,
                text: widget.recipe.isChanged
                    ? texts.finishChangesFirst
                    : texts.insteadOfOldOneText(widget.recipe.name, portions),
                icon: AppIcons.edit,
                hasArrow: false,
                isLast: true,
                onTap: widget.recipe.isChanged
                    ? null
                    : () => unawaited(_replace()),
              ),
            ],
          ),
          if (_meal.note != null) AppNote(texts.noteAsWritten),
        ],
      ),
    );
  }
}

/// Asks somebody who leaves a scaled recipe what becomes of the amounts that
/// they have changed: nothing of them is stored.
class LeaveScaledPage extends StatefulWidget {
  const LeaveScaledPage({
    super.key,
    required this.title,
    required this.portions,
    required this.onSave,
    required this.onDrop,
  });

  final String title;

  /// What the amounts are for.
  final int portions;

  /// One of the two is called when this page is closed.
  final VoidCallback onSave;
  final VoidCallback onDrop;

  @override
  State<LeaveScaledPage> createState() => _LeaveScaledPageState();
}

class _LeaveScaledPageState extends State<LeaveScaledPage> with Saving {
  void _answer(VoidCallback then) {
    if (isHasty || !(ModalRoute.of(context)?.isCurrent ?? false)) return;
    closePage(context);
    then();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: widget.title,
      onBack: goBack,
      isCentered: true,
      foot: [
        AppButton(texts.save, onTap: () => _answer(widget.onSave)),
        AppButton(
          texts.dontSave,
          kind: ButtonKind.secondary,
          onTap: () => _answer(widget.onDrop),
        ),
        AppButton(texts.goOnCooking, kind: ButtonKind.quiet, onTap: goBack),
      ],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppIcon(
            AppIcons.edit,
            size: AppSizes.bigIcon,
            color: context.colors.accent,
          ),
        ),
        AppHeading(texts.notSavedYet),
        AppText(texts.amountsNotSaved(widget.portions), AppTextStyle.lead),
      ],
    );
  }
}

/// Asks what somebody means who has chosen another number of portions for
/// several days: more in the pot, or smaller portions. Both happen.
class MoreOrDividePage extends StatefulWidget {
  const MoreOrDividePage({
    super.key,
    required this.cooking,
    required this.division,
    required this.isRecipe,
  });

  final Cooking cooking;

  /// What was chosen, with other portions than the meal has.
  final Division division;

  /// Whether it is a saved recipe, not what is in the pot right now.
  final bool isRecipe;

  @override
  State<MoreOrDividePage> createState() => _MoreOrDividePageState();
}

class _MoreOrDividePageState extends State<MoreOrDividePage> with Saving {
  /// What was weighed into a pot is most likely all that is in it. Whoever does
  /// not read must not get 21 times as much there.
  late var _isMore = widget.isRecipe;

  /// Stays the same while the page closes.
  late final _meal = widget.cooking.meal!;

  Future<void> _goOn() async {
    if (isSaving || isHasty) return;
    final isStored = await save(
      () => _isMore
          ? widget.cooking.cookFor(
              widget.division,
              units: AppTexts.of(context).units,
            )
          : widget.cooking.setDivision(widget.division),
    );
    if (isStored && mounted) closeUntil(context, MealPage.name);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final portions = widget.division.portions;
    final isMore = portions > _meal.portions;
    final now = _meal.portion;
    final then = _meal.portionIf(portions);
    final isGym = GymView.of(context);
    final shown = [Nutrient.calories, if (isGym) Nutrient.protein];
    final isKnown = shown.every((it) => now[it] is KnownAmount);
    final isUnknown = shown.every((it) => now[it] is UnknownAmount);
    String values(Nutrients nutrients) => isGym
        ? texts.values(nutrients, isGym: true, isInside: true)
        : texts.shownServing(nutrients, Nutrient.calories);
    return stayWhileSaving(
      AppPage(
        title: texts.forSeveralDays,
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(texts.goOn, onTap: () => unawaited(_goOn())),
        ],
        children: [
          AppHeading(texts.thatMakes(portions)),
          AppText(
            widget.isRecipe
                ? texts.recipeIsForNow(_meal.portions)
                : texts.potIsForNow(_meal.portions),
            AppTextStyle.lead,
            color: context.colors.muted,
          ),
          _Choice(
            isMore ? texts.cookMore : texts.cookLess,
            text: [
              switch (portions % _meal.portions) {
                _ when !isMore => texts.ingredientsShrink,
                0 => texts.ingredientsTimes(
                  texts.number(portions ~/ _meal.portions),
                ),
                _ => texts.ingredientsGrow,
              },
              isKnown ? texts.portionStaysAt(values(now)) : texts.portionStays,
            ].join(' '),
            isSelected: _isMore,
            onTap: () => setState(() => _isMore = true),
          ),
          _Choice(
            texts.onlyDivide,
            text: [
              texts.ingredientsStay,
              if (!isUnknown) texts.portionThenHasAmount(values(then)),
            ].join(' '),
            isSelected: !_isMore,
            onTap: () => setState(() => _isMore = false),
          ),
          if (_isMore && _meal.note != null) AppNote(texts.noteAsWritten),
        ],
      ),
    );
  }
}

/// One of two answers, with what it does.
class _Choice extends StatelessWidget {
  const _Choice(
    this.title, {
    required this.text,
    required this.isSelected,
    required this.onTap,
  });

  final String title;
  final String text;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tappable(
      onTap: onTap,
      isButton: false,
      isOneOfSeveral: true,
      isSelected: isSelected,
      color: colors.soft,
      border: isSelected ? colors.accent : colors.soft,
      radius: AppSizes.boxRadius,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: AppSizes.gap,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? colors.accent : colors.muted,
                  width: isSelected ? 7 : AppSizes.border,
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  AppText(title, AppTextStyle.boxTitle),
                  AppText(text, AppTextStyle.rowText, color: colors.muted),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
