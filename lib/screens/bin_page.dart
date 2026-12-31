// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/bin.dart';
import '../app/theme.dart';
import '../data/bin_store.dart';
import '../data/food_catalogue.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'meal_pages.dart';
import 'saving.dart';

/// What was deleted and can still be brought back.
class BinPage extends StatefulWidget {
  const BinPage({super.key, required this.pages});

  final MealPages pages;

  @override
  State<BinPage> createState() => _BinPageState();
}

class _BinPageState extends State<BinPage> with Saving {
  /// Null until they are read.
  List<BinThing>? _things;
  var _isUnread = false;

  /// What was brought back. It stays in its place until the page is left, so
  /// that nothing jumps and the page says where it is now.
  final _back = <String>{};

  /// The one that [saveProblem] is about.
  String? _tried;

  /// For their names in the user's language. This page works without them: the
  /// names they had then do as well.
  FoodCatalogue? _foods;
  String? _language;

  Bin get _bin => widget.pages.bin;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (_language == language) return;
    _language = language;
    unawaited(_openFoods(language));
  }

  Future<void> _openFoods(String language) async {
    try {
      final opening = widget.pages.openFoods(language);
      if (opening is FoodCatalogue) {
        _foods = opening;
        return;
      }
      final foods = await opening;
      if (mounted && _language == language) setState(() => _foods = foods);
    } catch (_) {
      // See above.
    }
  }

  Future<void> _read() async {
    List<BinThing>? things;
    try {
      things = await _bin.read();
    } catch (_) {
      // The page says so.
    }
    if (!mounted) return;
    setState(() {
      _isUnread = things == null;
      _things = things ?? _things;
    });
  }

  int get _left => _things!.where((it) => !_back.contains(it.id)).length;

  Future<void> _bringBack(BinThing thing) async {
    if (isSaving || isHasty) return;
    _tried = thing.id;
    await save(() async {
      await _bin.bringBack(thing);
      _back.add(thing.id);
      if (thing.kind != BinKind.meal) return;
      // The meal that was open is in the bin now.
      try {
        final now = await _bin.read();
        final before = _things!;
        final known = {for (final it in before) it.id};
        // It may have been brought back here a moment ago.
        final again = {for (final it in now) it.id: it};
        _things = [
          for (final it in now)
            if (!known.contains(it.id)) it,
          for (final it in before) again[it.id] ?? it,
        ];
        _back.removeAll(again.keys);
      } catch (_) {
        // It is brought back. The rest shows when the page is opened again.
      }
    });
    // Another row may stand there now, such as the meal that was open.
    if (mounted) beginHasty();
  }

  void _empty() {
    if (isSaving || isHasty) return;
    openPage(
      context,
      EmptyBinPage(
        count: _left,
        onEmpty: _bin.empty,
        onDone: () {
          if (!mounted) return;
          setState(() {
            _things = const [];
            _back.clear();
            saveProblem = null;
          });
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    _things == null && !_isUnread
        ? WaitingPage(title: AppTexts.of(context).bin, onBack: goBack)
        : _page(context),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final things = _things ?? const <BinThing>[];
    return AppPage(
      title: texts.bin,
      onBack: goBack,
      foot: [
        if (_isUnread)
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_read()),
          )
        else if (_left > 0)
          AppButton(
            texts.emptyBin,
            kind: ButtonKind.secondary,
            isWarning: true,
            onTap: _empty,
          ),
      ],
      list: _list(texts, things),
      children: [
        if (_isUnread)
          AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true)
        else if (things.isEmpty) ...[
          const SizedBox(height: AppSizes.page),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.bin,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          // Also said when the bin was just emptied.
          Semantics(liveRegion: true, child: AppHeading(texts.binIsEmpty)),
          AppText(texts.binIsEmptyText, AppTextStyle.lead),
        ] else
          AppText(
            texts.binLead,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
      ],
    );
  }

  /// Only the rows in sight are built.
  Widget _list(AppTexts texts, List<BinThing> things) {
    if (things.isEmpty) return const SliverToBoxAdapter();
    return SliverList.builder(
      itemCount: things.length,
      itemBuilder: (context, i) {
        final thing = things[i];
        final name = _nameOf(texts, _foods, thing);
        final isLast = i == things.length - 1;
        return Column(
          key: ValueKey(thing.id),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _back.contains(thing.id)
                ? Semantics(
                    liveRegion: true,
                    child: AppRow(_isBack(texts, thing, name), isLast: isLast),
                  )
                : _row(texts, thing, name, isLast),
            if (saveProblem case final problem? when _tried == thing.id)
              NotSavedNote(problem),
          ],
        );
      },
    );
  }

  /// All of it can be tapped, so that the screen reader says in one go what
  /// comes back.
  Widget _row(AppTexts texts, BinThing thing, String name, bool isLast) =>
      AppRow(
        switch (thing.kind) {
          BinKind.recipe => name,
          BinKind.meal => texts.binMeal(name),
          BinKind.food => texts.binFood(name),
          BinKind.pot => texts.binPot(name),
          BinKind.folder => texts.binFolder(name),
        },
        text: [
          if (thing.portions case final portions?) texts.portions(portions),
          thing.daysLeft == 0 ? texts.goneSoon : texts.goneIn(thing.daysLeft),
          if (thing.kind == BinKind.meal && widget.pages.hasMeal)
            texts.openMealComesHere,
        ].join('\n'),
        isLast: isLast,
        trailing: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: context.hasLargeText ? 1000 : 130,
          ),
          child: AppText(
            texts.bringBack,
            AppTextStyle.label,
            color: context.colors.accent,
          ),
        ),
        onTap: () => unawaited(_bringBack(thing)),
      );

  String _isBack(AppTexts texts, BinThing thing, String name) =>
      switch (thing.kind) {
        BinKind.recipe => switch (widget.pages.recipes.folderOf(thing.id)) {
          final folder? => texts.recipeIsBackIn(name, folder.name),
          null => texts.recipeIsBack(name),
        },
        BinKind.meal => texts.mealIsBack(name),
        BinKind.food => texts.foodIsBack(name),
        BinKind.pot => texts.potIsBack(name),
        BinKind.folder => switch (widget.pages.recipes.folder(thing.id)) {
          (:final recipes, id: _, name: _) when recipes > 0 =>
            texts.folderIsBack(name, texts.recipeCount(recipes)),
          _ => texts.recipeIsBack(name),
        },
      };

  static String _nameOf(AppTexts texts, FoodCatalogue? foods, BinThing thing) {
    final first = switch (thing.firstFood) {
      ('basic', final key) => switch (foods?.foods[key]) {
        final food? => foods!.nameOf(food),
        null => thing.name,
      },
      // Without foods it has the beginning of its note.
      null when thing.kind == BinKind.meal => shortened(thing.name, most: 60),
      _ => thing.name,
    };
    return thing.others == 0 ? first : texts.suggestedName(first, thing.others);
  }
}

/// Asks before the bin is emptied. The button that does it does not stand where
/// the one was that leads here: a hasty second tap would hit it.
class EmptyBinPage extends StatefulWidget {
  const EmptyBinPage({
    super.key,
    required this.count,
    required this.onEmpty,
    required this.onDone,
  });

  /// How many things go.
  final int count;
  final Future<void> Function() onEmpty;

  /// Called when this page is closed and the bin is empty.
  final VoidCallback onDone;

  @override
  State<EmptyBinPage> createState() => _EmptyBinPageState();
}

class _EmptyBinPageState extends State<EmptyBinPage> with Saving {
  Future<void> _empty() async {
    if (isHasty) return;
    final isDone = await save(widget.onEmpty);
    if (!isDone || !mounted) return;
    closePage(context);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      AppPage(
        title: texts.bin,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.emptyIt,
            kind: ButtonKind.secondary,
            isWarning: true,
            onTap: () => unawaited(_empty()),
          ),
          AppButton(texts.keepEverything, onTap: goBack),
        ],
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.bin,
              size: AppSizes.bigIcon,
              color: context.colors.warning,
            ),
          ),
          AppHeading(texts.emptyBinQuestion),
          AppText(texts.emptyBinText(widget.count), AppTextStyle.lead),
          AppText(
            texts.emptyBinStays,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        ],
      ),
    );
  }
}
