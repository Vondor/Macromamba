// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/eating.dart';
import '../app/pots.dart';
import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/day_store.dart';
import '../data/pot_store.dart';
import '../data/recipe_store.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/pot.dart';
import '../domain/recipe_names.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'eating.dart';
import 'eating_pages.dart';
import 'meal_pages.dart';
import 'pot_page.dart';
import 'recipes_page.dart';
import 'saving.dart';
import 'search_page.dart' show ScanRow;

/// How much of something was eaten, as it was entered: "1 piece", "1½
/// portions". Null for a number, which has no amount.
String? eatenAmount(AppTexts texts, Eaten eaten) => switch (eaten) {
  Eaten(kind: DayEntryKind.number) => null,
  Eaten(isInPortions: true, :final amount?) => texts.portions(amount),
  Eaten(:final grams?, :final entered) => texts.enteredAmount(grams, entered),
  _ => null,
};

String _amountAndCalories(AppTexts texts, Eaten eaten) => [
  ?eatenAmount(texts, eaten),
  switch (roundForDisplay(
    eaten.nutrients[Nutrient.calories],
    Nutrient.calories,
    ShownFor.serving,
  )) {
    ShownUnknown() => texts.caloriesUnknownInside,
    final shown => texts.shownAmount(shown, Nutrient.calories.unit),
  },
].join(', ');

/// "Again", for each page that offers what was eaten before.
mixin _EatingAgain<T extends StatefulWidget> on Saving<T> {
  MealPages get pages;
  Eating get eating => pages.eating;

  Future<void> _do(Future<void> Function() change) async {
    if (isSaving || isHasty) return;
    final isDone = await save(change);
    if (isDone && mounted) return closeToFirst(context);
    if (mounted) beginHasty();
  }

  void _open(void Function(BuildContext from) page) {
    if (!isSaving && !isHasty) page(context);
  }

  /// What was eaten before, as it was when the page came to it: what is stored
  /// meanwhile must not move a button under the finger. If a food or recipe has
  /// changed since, on another page, it is asked for anew.
  List<Eaten> get offered {
    if (_offered case (final version, final its)
        when version == eating.version) {
      return its;
    }
    if (!eating.isLoaded || eating.problem != null) return const [];
    final its = eating.again;
    _offered = (eating.version, its);
    return its;
  }

  (int, List<Eaten>)? _offered;

  Widget againRow(AppTexts texts, Eaten it) => _EatRow(
    it.name,
    text: _amountAndCalories(texts, it),
    onTap: () => _open((from) => pages.openEaten(from, it)),
    button: AppButton(
      texts.again,
      label: texts.againOf(it.name),
      kind: ButtonKind.secondary,
      isAccent: true,
      onTap: () => it.asksForWeight
          ? _open((from) => pages.openEaten(from, it))
          : unawaited(
              _do(() => eating.add(it, at: eating.day.timeFor(it.lastTime))),
            ),
    ),
  );

  List<Widget> unread(String text, Future<void> Function() load) => [
    Semantics(
      liveRegion: true,
      child: AppNote(text, icon: AppIcons.warning, isWarning: true),
    ),
    AppButton(
      AppTexts.of(context).tryAgain,
      kind: ButtonKind.secondary,
      onTap: () => unawaited(load()),
    ),
  ];

  Widget? get problemNote => switch (saveProblem) {
    final problem? => NotSavedNote(problem),
    null => null,
  };
}

/// The first page after "I ate something". In front stands what needs only one
/// more tap: what was eaten before, and what is cooked ahead. Neither is there
/// for somebody who has none.
class AddEatenPage extends StatefulWidget {
  const AddEatenPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<AddEatenPage> createState() => _AddEatenPageState();
}

class _AddEatenPageState extends State<AddEatenPage> with Saving, _EatingAgain {
  /// So many in each list: all that can be tapped fits on a phone together.
  static const _mostAgain = 4;
  static const _mostPots = 2;

  @override
  MealPages get pages => widget.pages;
  Pots get _pots => pages.pots;

  /// Those that are there when the page opens, as in [offered].
  List<Pot>? _inReach;

  void _eatOne(Pot pot) {
    if (isSaving || isHasty) return;
    final at = eating.day.timeFor();
    // What was gone when somebody counted the pot takes nothing off any more.
    if (Portions.one > pot.left && pot.wouldTakeOff(at)) {
      unawaited(
        openPage(
          context,
          MoreThanLeftPage(
            pot: pot,
            pots: _pots,
            kind: PotChangeKind.eaten,
            portions: Portions.one,
            onTake: (portions) => eating.eatFrom(pot, portions, at: at),
          ),
        ),
      );
      return;
    }
    unawaited(_do(() => eating.eatFrom(pot, Portions.one, at: at)));
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: Listenable.merge([_pots, eating, pages.recipes]),
      builder: (context, _) =>
          _pots.isLoaded && eating.isLoaded && pages.recipes.isLoaded
          ? _page(context)
          : WaitingPage(
              title: AppTexts.of(context).whatDidYouEat,
              onBack: goBack,
            ),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    if (_pots.problem == null) {
      _inReach ??= [...eating.potsInReach];
    }
    final again = offered;
    final inReach = _inReach ?? const <Pot>[];
    // The page with all pots only takes something out now.
    final isToday = eating.day.isToday;
    // The page Cooked ahead can be left without coming here from the day.
    final shownPots = [
      for (final it in isToday ? inReach.take(_mostPots) : inReach)
        ?_pots.withId(it.id),
    ].where(eating.isInReach);
    final hasFirst =
        again.isNotEmpty ||
        shownPots.isNotEmpty ||
        eating.problem != null ||
        _pots.problem != null;
    return AppPage(
      title: texts.whatDidYouEat,
      subtitle: pages.earlierDay(texts),
      onBack: goBack,
      notice: problemNote,
      children: [
        if (eating.problem != null)
          ...unread(texts.againUnread, eating.load)
        else if (again.isNotEmpty)
          _section(texts.eatenLately, [
            for (final it in again.take(_mostAgain)) againRow(texts, it),
            if (again.length > _mostAgain)
              AppRow(
                texts.showAllEaten,
                onTap: () => _open(pages.openEatenBefore),
              ),
          ]),
        if (_pots.problem != null)
          ...unread(texts.potsUnread, _pots.load)
        else if (shownPots.isNotEmpty)
          _section(texts.cookedAhead, [
            for (final pot in shownPots)
              _EatRow(
                pot.name,
                text: _potText(texts, pot),
                button: EatOneButton(
                  pot,
                  kind: ButtonKind.secondary,
                  isAccent: true,
                  isShown: true,
                  onTap: () => _eatOne(pot),
                ),
              ),
            if (isToday && inReach.length > _mostPots)
              AppRow(
                texts.showAllPots,
                text: texts.portionsLeft(_pots.left.number),
                onTap: () => _open((from) => unawaited(pages.openPots(from))),
              ),
          ]),
        _section(hasFirst ? texts.somethingElse : null, [
          if (!pages.recipes.isEmpty)
            AppRow(
              texts.oneOfMyRecipes,
              icon: AppIcons.book,
              onTap: () => _open(pages.openPickRecipe),
            ),
          AppRow(
            texts.singleFood,
            text: texts.singleFoodText,
            icon: AppIcons.apple,
            onTap: () => _open(pages.openEatFood),
          ),
          ScanRow(onTap: () => _open(pages.openEatPackage)),
          AppRow(
            texts.eatenOut,
            text: texts.eatenOutText,
            icon: AppIcons.edit,
            isLast: true,
            onTap: () => _open(pages.openJustNumber),
          ),
        ]),
      ],
    );
  }

  static Widget _section(String? title, List<Widget> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (title != null) AppHeading(title, style: AppTextStyle.sectionTitle),
      ...rows,
    ],
  );
}

/// How much is left in [pot], and what a portion has.
String _potText(AppTexts texts, Pot pot) => [
  pot.isEmpty ? texts.nothingLeft : texts.leftCount(pot.left.number),
  if (pot.meal case final meal?)
    switch (roundForDisplay(
      meal.portion[Nutrient.calories],
      Nutrient.calories,
      ShownFor.serving,
    )) {
      ShownUnknown() => texts.caloriesUnknown,
      final shown => texts.caloriesPerPortion(
        texts.shownAmount(shown, Nutrient.calories.unit),
      ),
    },
].join('\n');

/// Everything that was eaten before, with the button that logs it again.
class EatenBeforePage extends StatefulWidget {
  const EatenBeforePage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<EatenBeforePage> createState() => _EatenBeforePageState();
}

class _EatenBeforePageState extends State<EatenBeforePage>
    with Saving, _EatingAgain {
  final _controller = TextEditingController();

  @override
  MealPages get pages => widget.pages;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: eating,
    builder: (context, _) => eating.isLoaded
        ? _page(context)
        : WaitingPage(title: AppTexts.of(context).eatenLately, onBack: goBack),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final typed = _controller.text.trim();
    final found = [
      for (final it in offered)
        if (nameFits(plainName(it.name), plainName(typed))) it,
    ];
    return stayWhileSaving(
      AppPage(
        title: texts.eatenLately,
        subtitle: pages.earlierDay(texts),
        onBack: goBack,
        notice: problemNote,
        list: SliverSemantics(
          container: true,
          explicitChildNodes: true,
          liveRegion: typed.isNotEmpty,
          sliver: SliverList.builder(
            itemCount: found.length,
            itemBuilder: (context, i) => againRow(texts, found[i]),
          ),
        ),
        children: [
          AppField(
            texts.searchEaten,
            controller: _controller,
            hint: texts.searchEaten,
            icon: AppIcons.search,
            action: TextInputAction.search,
            inputFormatters: [LengthLimitingTextInputFormatter(100)],
            onChanged: (_) => setState(() {}),
          ),
          if (eating.problem != null && found.isEmpty)
            ...unread(texts.againUnread, eating.load)
          else if (found.isEmpty)
            Semantics(
              liveRegion: true,
              child: AppHeading(
                texts.nothingFound(typed),
                style: AppTextStyle.pageTitle,
              ),
            ),
        ],
      ),
    );
  }
}

/// The saved recipes, to say which of them was eaten.
class PickRecipePage extends StatefulWidget {
  const PickRecipePage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<PickRecipePage> createState() => _PickRecipePageState();
}

class _PickRecipePageState extends State<PickRecipePage> with Saving {
  final _controller = TextEditingController();

  Recipes get _recipes => widget.pages.recipes;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pick(ListedRecipe picked) async {
    if (isSaving || isHasty) return;
    // Nothing is written: it says why the recipe could not be read.
    SavedRecipe? recipe;
    final isRead = await save(
      () async => recipe = await _recipes.read(picked.id),
    );
    if (!isRead || !mounted) return;
    widget.pages.openEaten(context, Eaten.recipe(recipe!.name, recipe!.meal));
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: _recipes,
      builder: (context, _) {
        final texts = AppTexts.of(context);
        final typed = _controller.text.trim();
        final found = _recipes.find(typed);
        final isUnread = saveProblem != null || _recipes.problem != null;
        return AppPage(
          title: texts.whichRecipe,
          subtitle: widget.pages.earlierDay(texts),
          onBack: goBack,
          notice: isUnread
              ? Semantics(
                  liveRegion: true,
                  child: AppNote(
                    texts.recipesUnread,
                    icon: AppIcons.warning,
                    isWarning: true,
                  ),
                )
              : null,
          list: RecipeRows(
            _recipes,
            found: found,
            isSearch: typed.isNotEmpty,
            onTap: (it) => unawaited(_pick(it)),
          ),
          children: [
            RecipeSearchField(
              controller: _controller,
              onChanged: () => setState(() {}),
            ),
            if (found.isEmpty)
              Semantics(
                liveRegion: true,
                child: AppHeading(
                  texts.nothingFound(typed),
                  style: AppTextStyle.pageTitle,
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Something to eat in one row. Only the button logs it at once: whoever taps
/// the name wants to look, or another amount. Without [onTap] the name leads
/// nowhere.
class _EatRow extends StatelessWidget {
  const _EatRow(
    this.name, {
    required this.text,
    this.onTap,
    required this.button,
  });

  final String name;
  final String text;
  final VoidCallback? onTap;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final words = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.button),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppText(name, AppTextStyle.rowTitle),
          AppText(text, AppTextStyle.rowText, color: context.colors.muted),
        ],
      ),
    );
    final head = switch (onTap) {
      final onTap? => Tappable(
        onTap: onTap,
        hint: AppTexts.of(context).otherAmount,
        child: words,
      ),
      null => MergeSemantics(child: words),
    };
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.colors.line, width: AppSizes.line),
        ),
      ),
      child: context.hasLargeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppSizes.smallGap,
              children: [head, button],
            )
          : Row(
              children: [
                Expanded(flex: 3, child: head),
                const SizedBox(width: AppSizes.gap),
                Expanded(flex: 2, child: button),
              ],
            ),
    );
  }
}
