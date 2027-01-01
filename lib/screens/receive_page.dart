// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/data_moving.dart' show countsOf;
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../data/device_id.dart';
import '../data/food_catalogue.dart';
import '../data/nutrients.dart';
import '../data/open_food_facts.dart' show mostCalories, mostGrams;
import '../data/open_meal.dart';
import '../data/product_store.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/rounding.dart';
import '../domain/recipe_names.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
import '../platform/user_files.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/calories_number.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'data_file_pages.dart' show AnyData, DataCountsInWords;
import 'file_password_pages.dart';
import 'folder_choice_pages.dart';
import 'ingredient_page.dart';
import 'meal_pages.dart';
import 'meal_parts.dart';
import 'note_page.dart';
import 'nutrients_page.dart';
import 'saving.dart';

/// Opens the pages about files that another app hands over.
final class ReceivePages {
  ReceivePages({
    required this.meals,
    required this.onShowRecipes,
    required this.onShowFolder,
  });

  final MealPages meals;

  /// Closes all pages and shows the tab with the recipes.
  final VoidCallback onShowRecipes;

  /// The same, and opens the folder with this id.
  final void Function(String id) onShowFolder;

  final _open = <_ReceivePageState>[];

  /// Shows [file] above whatever is there. The same one again takes the place of
  /// its page, if that is in front: somebody has tapped it twice.
  void open(BuildContext from, OpenedFile file) {
    if (_open.lastOrNull?._takes(file) ?? false) return;
    openOnTop(
      from,
      ReceivePage(
        pages: this,
        file: file,
        isAlone: !Navigator.of(from).canPop(),
      ),
      name: ReceivePage.name,
    );
  }
}

/// Says what is in a file from somebody else and what would come of it here.
/// Nothing is saved before the user says so, and then only that.
class ReceivePage extends StatefulWidget {
  const ReceivePage({
    super.key,
    required this.pages,
    required this.file,
    required this.isAlone,
  });

  /// The name of its route, for the way back to it.
  static const name = 'receive';

  final ReceivePages pages;
  final OpenedFile file;

  /// Whether nothing but a tab lies below. Otherwise somebody was in the middle
  /// of something, and the way out leads back there and nowhere else.
  final bool isAlone;

  @override
  State<ReceivePage> createState() => _ReceivePageState();
}

class _ReceivePageState extends State<ReceivePage> with Saving<ReceivePage> {
  late OpenedFile _opened = widget.file;
  ReceivedFile? _file;

  /// Why there is no [_file]. Null in it: it could not be opened.
  (FileProblem?,)? _problem;

  /// For the names of the basic foods in the user's language. Null if they can't
  /// be read: then those of the file count.
  FoodCatalogue? _basics;
  String? _language;
  final _meals = <String, OpenMeal>{};

  /// Goes up with every reading, so that an answer that comes late is told.
  var _reading = 0;
  var _hasChanged = false;
  var _hasAllRecipes = false;
  var _hasAllFoods = false;

  MealPages get _pages => widget.pages.meals;

  /// So many stand there at first, or nobody would see that foods come along.
  static const _few = 10;

  @override
  void initState() {
    super.initState();
    widget.pages._open.add(this);
    unawaited(_read());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (language == _language) return;
    _language = language;
    unawaited(_openBasics(language));
  }

  @override
  void dispose() {
    widget.pages._open.remove(this);
    _forget();
    super.dispose();
  }

  Future<void> _openBasics(String language) async {
    FoodCatalogue? basics;
    try {
      basics = await _pages.openFoods(language);
    } catch (_) {
      // The page is as true without them.
    }
    if (mounted && language == _language) setState(() => _basics = basics);
  }

  /// Android has no need to bring it back any more.
  void _forget() => unawaited(forgetOpened(_opened.id).catchError((_) {}));

  /// Whether [file] is the one on this page, which then reads it again.
  bool _takes(OpenedFile file) {
    if (file.place == null ||
        file.place != _opened.place ||
        isSaving ||
        (_file?.isKept ?? false) ||
        !(ModalRoute.of(context)?.isCurrent ?? false)) {
      return false;
    }
    _forget();
    _opened = file;
    _readAgain();
    return true;
  }

  Future<void> _read({String? password}) async {
    final reading = ++_reading;
    ReceivedFile? file;
    (FileProblem?,)? problem;
    try {
      file = await _pages.receiving.read(_opened.place, password: password);
    } on DataFileException catch (error) {
      problem = (error.problem,);
    } catch (_) {
      problem = (null,);
    }
    if (!mounted || reading != _reading) return;
    _show(file, problem);
  }

  void _show(ReceivedFile? file, [(FileProblem?,)? problem]) => setState(() {
    _file = file;
    _problem = problem;
    _meals.clear();
  });

  void _readAgain({String? password}) {
    _hasChanged = false;
    saveProblem = null;
    _show(null);
    unawaited(_read(password: password));
  }

  Future<void> _keep(ReceivedFile shown) async {
    if (isSaving || isHasty) return;
    ReceivedFile? now;
    final isDone = await save(() async {
      now = await _pages.receiving.keep(shown);
      if (now!.isKept) {
        _forget();
        // It is stored: what can't be read again now is a matter of those pages.
        await _pages.readAdded();
      }
    });
    final file = now;
    if (file == null || !mounted) return;
    beginHasty();
    setState(() {
      _hasChanged = !file.isKept;
      _file = file;
      _meals.clear();
    });
    if (!isDone || !file.isKept || !widget.isAlone) return;
    // One recipe is found at once by being there.
    if (file.toAdd.recipes case [final recipe] when !file.isBackup) {
      _pages
        ..onSaved?.call()
        ..showSaved(context, file.placeOf(recipe.id).id);
    }
  }

  Future<void> _putInto(IntoFolder into) async {
    final shown = _file!;
    final reading = ++_reading;
    ReceivedFile? file;
    try {
      file = await _pages.receiving.putInto(shown, into);
    } catch (_) {
      // As if nothing was chosen. The button says why, should that fail too.
    }
    if (mounted && reading == _reading && file != null) _show(file);
  }

  OpenMeal _mealOf(FileRecipe recipe) => _meals[recipe.id] ??= () {
    final portions = shownPortions(recipe.portions);
    return OpenMeal(
      id: recipe.id,
      portions: portions,
      mealsPerDay: shownMealsPerDay(recipe.mealsPerDay, portions: portions),
      finishedGrams: recipe.finishedGrams,
      note: recipe.note,
      ingredients: [
        for (final (i, it) in recipe.ingredients.indexed)
          OpenIngredient(
            id: '$i',
            position: i,
            foodSource: it.source,
            foodKey: it.key,
            foodName: _file!.nameOf(it),
            ingredient: Ingredient(
              per100Grams: decodeAmounts(it.nutrients),
              grams: it.grams,
            ),
            entered: Entered.ofStored(it.amount, it.unit?.name ?? 'g'),
          ),
      ],
    );
  }();

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(switch ((_file, _problem)) {
      (final file?, _) when isSaving => WaitingPage(title: _title(texts, file)),
      (final file?, _) when file.isKept => _donePage(texts, file),
      (final file?, _) => _page(texts, file),
      (
        _,
        (final problem && (FileProblem.locked || FileProblem.wrongPassword),),
      ) =>
        AskPasswordPage(
          isWrong: problem == FileProblem.wrongPassword,
          onOpen: (password) => _readAgain(password: password),
          onBack: goBack,
        ),
      (_, (final problem,)) => _problemPage(texts, problem),
      _ => WaitingPage(title: texts.fromFile, onBack: goBack),
    });
  }

  static String _title(AppTexts texts, ReceivedFile file) => file.isBackup
      ? texts.fromFile
      : file.whole.recipes.length == 1
      ? texts.receivedRecipe
      : texts.receivedRecipes;

  Widget _page(AppTexts texts, ReceivedFile file) {
    final recipes = file.whole.recipes;
    final only = !file.isBackup && recipes.length == 1 ? recipes.single : null;
    final hasNew = file.hasNew;
    final rows = [
      if (only == null)
        ..._recipeRows(texts, file)
      else
        ..._contents(context, only.name, _mealOf(only), _basics),
      ..._foodRows(texts, file),
      if (file.isBackup) ..._backupRows(texts, file),
      if (!file.isBackup && hasNew) ?_folderRow(texts, file),
    ];
    return AppPage(
      title: _title(texts, file),
      onBack: goBack,
      isFootPinned: _hasAllRecipes || _hasAllFoods,
      // Pinned, for the page is at its top again after an attempt to save.
      notice: switch (saveProblem) {
        final problem? => NotSavedNote(problem),
        null => _hasChanged ? _warning(texts.changedHere) : null,
      },
      foot: [
        if (hasNew) ...[
          AppButton(
            only != null
                ? texts.keepRecipe
                : file.isBackup
                ? texts.addIt
                : texts.keepRecipes(file.toAdd.recipes.length),
            onTap: () => unawaited(_keep(file)),
          ),
          AppButton(
            texts.noThanks,
            kind: ButtonKind.secondary,
            onTap: () {
              if (!isHasty) goBack();
            },
          ),
        ] else ...[
          if (only != null && widget.isAlone)
            AppButton(
              texts.showIt,
              onTap: () => _pages.showSaved(context, file.placeOf(only.id).id),
            ),
          AppButton(
            texts.ok,
            kind: only != null && widget.isAlone
                ? ButtonKind.secondary
                : ButtonKind.primary,
            onTap: goBack,
          ),
        ],
      ],
      list: SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) => rows[i](context),
      ),
      children: [
        _head(texts, file, only),
        if (only != null) ...[
          if (_differs(texts, only.name, file.placeOf(only.id), isFood: false)
              case final text?)
            AppNote(text),
          _PortionLine(_mealOf(only)),
        ] else if (recipes.isEmpty && !hasNew && file.whole.folders.isEmpty)
          AppText(texts.nothingNewText, AppTextStyle.lead)
        else if (file.isBackup) ...[
          AppText(texts.addText, AppTextStyle.body),
          if (hasNew && file.whole.eaten.isNotEmpty)
            AppNote(texts.eatenGoesToDays),
          if (hasNew &&
              (file.whole.pots.isNotEmpty || file.whole.removedPots.isNotEmpty))
            AppNote(texts.potsAreJoined),
        ] else
          AppText(
            texts.tapToLook,
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        if (file.hasCutNames) AppNote(texts.namesCut),
        if (_isOdd(file.whole)) _warning(texts.oddValues),
      ],
    );
  }

  static Widget _warning(String text) => Semantics(
    liveRegion: true,
    child: AppNote(text, icon: AppIcons.warning, isWarning: true),
  );

  Widget _head(AppTexts texts, ReceivedFile file, FileRecipe? only) {
    final DataFile(:folders, :recipes, :savedOn) = file.whole;
    final count = texts.recipeCount(recipes.length);
    final counts = countsOf(file.whole);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppText(
          file.isBackup
              ? texts.fileFrom(texts.day(savedOn))
              : texts.someoneSent,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
        AppHeading(
          only != null
              ? only.name
              : file.isBackup
              ? texts.wholeSavedFile
              : folders.isEmpty
              ? count
              : '${folders.single.name}, $count',
          style: AppTextStyle.title,
          isLive: true,
        ),
        // At the top, because what was eaten stands at the end of a long list.
        if (file.isBackup && counts.isAny)
          AppText(texts.dataCounts(counts), AppTextStyle.lead),
      ],
    );
  }

  /// What it means that something is here already, or something else with its
  /// name. Null if it is simply new.
  static String? _differs(
    AppTexts texts,
    String name,
    Place place, {
    required bool isFood,
  }) => switch (place) {
    (isNew: true, name: final here, id: _) when here == name => null,
    (isNew: true, name: final here, id: _) =>
      isFood ? texts.yoursStays(here) : texts.differentStays(here),
    (isNew: false, name: final here, id: _) when here == name => texts.sameHere,
    (isNew: false, name: final here, id: _) => texts.sameHereAs(here),
  };

  static Widget _tag(AppTexts texts, {required bool isNew}) =>
      AppTag(isNew ? texts.tagNew : texts.tagNotAdded, isHighlighted: isNew);

  List<WidgetBuilder> _recipeRows(AppTexts texts, ReceivedFile file) {
    final all = _sorted(file.whole.recipes, (it) => it.name);
    final folders = {for (final it in file.whole.folders) it.id: it.name};
    final most = _hasAllRecipes || all.length <= _few + 2 ? all.length : _few;
    return [
      for (final (i, it) in all.take(most).indexed)
        (context) {
          final place = file.placeOf(it.id);
          final folder = file.isBackup ? folders[it.folderId] : null;
          final isGym = GymView.of(context);
          final values = [
            texts.valuesPerPortion(
              _mealOf(it).portion,
              isGym: isGym,
              isInside: isGym && folder != null,
            ),
            if (it.note != null) texts.withNote,
          ].join(', ');
          return AppRow(
            key: ValueKey(it.id),
            it.name,
            text:
                _differs(texts, it.name, place, isFood: false) ??
                (folder == null ? values : texts.inFolder(folder, values)),
            trailing: _tag(texts, isNew: place.isNew),
            isLast: i == most - 1,
            onTap: () {
              if (isHasty) return;
              openPage(
                context,
                _InsidePage(name: it.name, meal: _mealOf(it), foods: _basics),
              );
            },
          );
        },
      if (most < all.length)
        _showAll(texts.showAllRecipes, () => _hasAllRecipes = true),
    ];
  }

  WidgetBuilder _showAll(String text, VoidCallback show) =>
      (context) => AppButton(
        text,
        kind: ButtonKind.link,
        onTap: () {
          if (isHasty) return;
          beginHasty();
          setState(show);
        },
      );

  static WidgetBuilder _section(String text) =>
      (context) => Padding(
        padding: const EdgeInsets.only(top: AppSizes.gap),
        child: Semantics(
          header: true,
          child: AppText(text, AppTextStyle.sectionTitle),
        ),
      );

  /// The own foods and scanned packages in it. Those that belong only to recipes
  /// that are here already are not added, and not named.
  List<WidgetBuilder> _foodRows(AppTexts texts, ReceivedFile file) {
    final isGym = GymView.of(context);
    String values(String nutrients, bool? isPer100Millilitres) =>
        texts.valuesPer100Grams(
          decodeAmounts(nutrients),
          isGym: isGym,
          isPer100Millilitres: isPer100Millilitres,
        );
    final DataFile(:foods, :products) = file.toAdd;
    final weights = <(String, String), List<FileWeight>>{};
    for (final it in file.toAdd.weights) {
      (weights[(it.source, it.key)] ??= []).add(it);
    }
    final all = [
      for (final it in _sorted(foods, (it) => it.name))
        (
          key: it.id,
          name: it.name,
          text: [
            _differs(texts, it.name, file.fate.foods[it.id]!, isFood: true) ??
                texts.valuesFromSender(
                  values(it.nutrients, it.isPer100Millilitres),
                ),
            if (file.fate.barcodes[it.id] case final barcode?)
              texts.scanFinds(barcode),
            ..._weights(texts, file, weights[('own', it.id)]),
          ].join('\n'),
          isNew: file.fate.foods[it.id]!.isNew,
        ),
      for (final it in _sorted(products, (it) => it.name))
        (
          key: it.key,
          name: it.name,
          text: [
            switch (file.fate.products[it.key]!) {
              Fate.added => texts.packageValues(
                values(it.nutrients, it.isPer100Millilitres),
              ),
              Fate.known => texts.sameHere,
              Fate.kept || Fate.removed => texts.packageStays,
            },
            ..._weights(texts, file, weights[(Product.sourceName, it.key)]),
          ].join('\n'),
          isNew: file.fate.products[it.key] == Fate.added,
        ),
    ];
    final most = _hasAllFoods || all.length <= _few + 2 ? all.length : _few;
    return [
      if (all.isNotEmpty) _section(texts.foodsComeAlong),
      for (final (i, it) in all.take(most).indexed)
        (context) => AppRow(
          key: ValueKey(it.key),
          it.name,
          text: it.text,
          trailing: _tag(texts, isNew: it.isNew),
          isLast: i == most - 1,
        ),
      if (most < all.length)
        _showAll(texts.showAllFoods(all.length), () => _hasAllFoods = true),
    ];
  }

  Iterable<String> _weights(
    AppTexts texts,
    ReceivedFile file,
    List<FileWeight>? weights,
  ) {
    String units(bool Function(Fate fate) isShown, {bool hasGrams = false}) => [
      for (final unit in KitchenUnit.values)
        for (final it in weights ?? const <FileWeight>[])
          if (it.unit == unit && isShown(file.fate.weights[it.code]!))
            hasGrams
                ? '${texts.counted(KitchenCount.one, unit)} '
                      '(${texts.weightOfOne(unit, it.grams)})'
                : texts.counted(KitchenCount.one, unit),
    ].join(', ');
    final coming = units((it) => it == Fate.added, hasGrams: true);
    final staying = units((it) => it == Fate.kept);
    return [
      if (coming.isNotEmpty) texts.withTheirWeight(coming),
      if (staying.isNotEmpty) texts.yourWeightStays(staying),
    ];
  }

  /// What only a file to take along has: folders, own weights of basic foods,
  /// cooked pots and what was eaten.
  List<WidgetBuilder> _backupRows(AppTexts texts, ReceivedFile file) {
    final folders = _sorted(file.whole.folders, (it) => it.name);
    final DataFile(:pots, :eaten) = file.whole;
    final counted = file.fate.counted;
    final weights = [
      for (final it in file.whole.weights)
        if (it.source == 'basic') (_basicName(it.key), it),
    ]..sort((a, b) => plainName(a.$1).compareTo(plainName(b.$1)));
    return [
      if (folders.isNotEmpty) _section(texts.folders),
      for (final (i, it) in folders.indexed)
        (context) => AppRow(
          it.name,
          icon: AppIcons.folder,
          trailing: _tag(texts, isNew: file.fate.folders[it.id]!.isNew),
          isLast: i == folders.length - 1,
        ),
      if (weights.isNotEmpty) _section(texts.ownWeights),
      for (final (i, (name, it)) in weights.indexed)
        (context) => AppRow(
          name,
          text:
              '${texts.counted(KitchenCount.one, it.unit)}: '
              '${texts.weightOfOne(it.unit, it.grams)}',
          trailing: _tag(
            texts,
            isNew: file.fate.weights[it.code] == Fate.added,
          ),
          isLast: i == weights.length - 1,
        ),
      if (pots.isNotEmpty) _section(texts.cookedAhead),
      for (final (i, it) in pots.indexed)
        (context) => AppRow(
          it.name,
          text: switch (file.fate.pots[it.id]) {
            Fate.removed => texts.staysRemoved,
            Fate.known when file.fate.filledPots.contains(it.id) =>
              texts.potGetsPortions,
            _ => null,
          },
          trailing: _tag(texts, isNew: file.fate.pots[it.id] == Fate.added),
          isLast: i == pots.length - 1,
        ),
      if (eaten.isNotEmpty) _section(texts.tabDay),
      if (eaten.isNotEmpty)
        (context) => AppRow(
          texts.entryCount(eaten.length),
          text: [
            if (counted.added.eaten > 0)
              texts.addedNew(texts.entryCount(counted.added.eaten)),
            if (counted.known.eaten > 0)
              texts.addedKnown(texts.entryCount(counted.known.eaten)),
            if (counted.keptEaten > 0) texts.keptEaten,
            if (file.fate.eaten.containsValue(Fate.removed)) texts.staysRemoved,
          ].join('\n'),
          isLast: true,
        ),
    ];
  }

  String _basicName(String key) => switch (_basics?.foods[key]) {
    final food? => _basics!.nameOf(food),
    null => key,
  };

  /// Only for those who use folders, or if the file has one.
  WidgetBuilder? _folderRow(AppTexts texts, ReceivedFile file) {
    if (file.whole.folders.isEmpty && _pages.recipes.folders.isEmpty) {
      return null;
    }
    final folder = file.fate.folders.values.firstOrNull;
    return (context) => AppRow(
      folder == null ? texts.goesIntoNone : texts.goesInto(folder.name),
      text: folder == null
          ? texts.tapForFolder
          : folder.isNew
          ? texts.folderIsNew
          : texts.folderIsYours,
      icon: AppIcons.folder,
      isLast: true,
      onTap: () {
        if (isHasty || isSaving) return;
        openPage(
          context,
          _IntoPage(
            pages: _pages,
            file: file,
            onChosen: (from, folder) {
              closeUntil(from, ReceivePage.name);
              unawaited(_putInto((folder: folder)));
            },
          ),
        );
      },
    );
  }

  Widget _donePage(AppTexts texts, ReceivedFile file) {
    final recipes = _sorted([
      for (final it in file.toAdd.recipes)
        if (file.placeOf(it.id).isNew) file.placeOf(it.id),
    ], (it) => it.name);
    final folder = file.isBackup ? null : file.fate.folders.values.firstOrNull;
    final tab = texts.tabRecipes;
    final most = recipes.length <= _few + 2 ? recipes.length : _few;
    return AppPage(
      title: _title(texts, file),
      onBack: goBack,
      foot: [
        if (widget.isAlone && folder != null)
          AppButton(
            texts.showTheFolder,
            onTap: () {
              if (!isHasty) widget.pages.onShowFolder(folder.id);
            },
          )
        else if (widget.isAlone && recipes.isNotEmpty)
          AppButton(
            texts.showRecipes,
            onTap: () {
              if (!isHasty) widget.pages.onShowRecipes();
            },
          ),
        AppButton(
          texts.ok,
          kind: widget.isAlone && recipes.isNotEmpty
              ? ButtonKind.secondary
              : ButtonKind.primary,
          onTap: () {
            if (!isHasty) goBack();
          },
        ),
      ],
      children: [
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: _DoneSign(),
        ),
        AppHeading(
          recipes.isEmpty ? texts.done : texts.recipesKept(recipes.length),
          isLive: true,
        ),
        if (recipes.isNotEmpty)
          AppText(
            folder == null
                ? texts.findInRecipes(tab)
                : texts.findInFolder(tab, folder.name),
            AppTextStyle.lead,
          ),
        if (!widget.isAlone) AppText(texts.goOnBelow, AppTextStyle.lead),
        if (recipes.isNotEmpty)
          AppText(
            most == recipes.length
                ? recipes.map((it) => it.name).join(', ')
                : texts.namesAndMore(
                    recipes.take(most).map((it) => it.name).join(', '),
                    recipes.length - most,
                  ),
            AppTextStyle.body,
            color: context.colors.muted,
          ),
      ],
    );
  }

  Widget _problemPage(AppTexts texts, FileProblem? problem) {
    final isNewer = problem == FileProblem.newerApp;
    final (heading, text) = switch (problem) {
      FileProblem.newerApp => (texts.newerFileTitle, texts.newerFileText),
      null => (
        texts.fileNotOpened,
        texts.sentFileNotOpened(texts.saveOrGetData),
      ),
      _ => (texts.badFileTitle, texts.badSentFile),
    };
    return AppPage(
      title: texts.fromFile,
      onBack: goBack,
      isCentered: true,
      foot: [AppButton(texts.ok, onTap: goBack)],
      children: [
        AppIcon(
          isNewer ? AppIcons.info : AppIcons.warning,
          size: AppSizes.bigIcon,
          color: isNewer ? context.colors.accent : context.colors.warning,
        ),
        AppHeading(heading, style: AppTextStyle.title, isLive: true),
        AppText(text, AppTextStyle.lead),
        AppText(
          texts.nothingChanged,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
      ],
    );
  }

  static List<T> _sorted<T>(List<T> all, String Function(T) nameOf) =>
      [...all]
        ..sort((a, b) => plainName(nameOf(a)).compareTo(plainName(nameOf(b))));

  /// Whether something in it can't be so. A food of one's own may have such
  /// values too, so they are shown and not refused.
  static bool _isOdd(DataFile file) {
    bool isTooMuch(String nutrients) {
      final values = decodeAmounts(nutrients);
      return values.nutrients.any((it) {
        final most = switch (it.unit) {
          NutrientUnit.kilocalorie => mostCalories,
          NutrientUnit.gram => mostGrams,
          _ => double.infinity,
        };
        return switch (values[it]) {
          KnownAmount(:final value) ||
          AtLeastAmount(:final value) => value > most,
          _ => false,
        };
      });
    }

    return {
      for (final it in file.foods) it.nutrients,
      for (final it in file.recipes)
        for (final it in it.ingredients) it.nutrients,
    }.any(isTooMuch);
  }
}

class _DoneSign extends StatelessWidget {
  const _DoneSign();

  @override
  Widget build(BuildContext context) => AppIcon(
    AppIcons.check,
    size: AppSizes.bigIcon,
    color: context.colors.accent,
  );
}

/// The ingredients of a recipe that is not saved, and all else that it says.
List<WidgetBuilder> _contents(
  BuildContext context,
  String name,
  OpenMeal meal,
  FoodCatalogue? foods,
) {
  final texts = AppTexts.of(context);
  final isGym = GymView.of(context);
  final last = meal.ingredients.length - 1;
  return [
    for (final (i, it) in meal.ingredients.indexed)
      (context) => AppRow(
        foods == null ? it.foodName : ingredientName(foods, it),
        text: isGym ? texts.values(it.ingredient.nutrients, isGym: true) : null,
        value: texts.shownAmountOf(it.grams, it.entered, isGym: isGym),
        isLast: i == last,
      ),
    if (meal.note case final note?) (context) => NoteSection(note, title: name),
    if (meal.mealsPerDay != null) (_) => DaysRow(meal),
    if (meal.finishedGrams case final grams?)
      (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSizes.gap,
        children: finishedWeight(texts, meal, grams, isGym: isGym),
      ),
    (context) => AppButton(
      texts.seeAllValues,
      kind: ButtonKind.link,
      onTap: () => openPage(context, NutrientsPage.ofRecipe(meal)),
    ),
  ];
}

/// What a portion has, and how many there are.
class _PortionLine extends StatelessWidget {
  const _PortionLine(this.meal);

  final OpenMeal meal;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final colors = context.colors;
    const nutrient = Nutrient.calories;
    final calories = roundForDisplay(
      meal.portion[nutrient],
      nutrient,
      ShownFor.serving,
    );
    return AppBox(
      children: [
        switch (calories) {
          _ when GymView.of(context) => CaloriesNumber(
            meal.portion,
            label: texts.onePortionHas,
            shownFor: ShownFor.serving,
          ),
          ShownNumber(:final value, atLeast: false, roundedToZero: false) =>
            Semantics(
              container: true,
              label: texts.valuesPerPortion(meal.portion, isGym: false),
              child: ExcludeSemantics(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.end,
                  spacing: AppSizes.smallGap,
                  children: [
                    AppText(texts.number(value), AppTextStyle.boxNumber),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: AppText(
                        texts.caloriesPerPortion('kcal'),
                        AppTextStyle.lead,
                        color: colors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          _ => AppText(
            texts.valuesPerPortion(meal.portion, isGym: false),
            AppTextStyle.title,
          ),
        },
        AppText(
          '${texts.ingredientCount(meal.ingredients.length)}, '
          '${texts.portions(meal.portions)}',
          AppTextStyle.body,
          color: colors.muted,
        ),
      ],
    );
  }
}

/// One of several recipes that came, only to look at.
class _InsidePage extends StatelessWidget {
  const _InsidePage({
    required this.name,
    required this.meal,
    required this.foods,
  });

  final String name;
  final OpenMeal meal;
  final FoodCatalogue? foods;

  @override
  Widget build(BuildContext context) {
    final rows = _contents(context, name, meal, foods);
    return AppPage(
      title: name,
      onBack: () => closePage(context),
      list: SliverList.builder(
        itemCount: rows.length,
        itemBuilder: (context, i) => rows[i](context),
      ),
      children: [_PortionLine(meal)],
    );
  }
}

/// Asks where the recipes of a file go. It only remembers the answer.
class _IntoPage extends StatefulWidget {
  const _IntoPage({
    required this.pages,
    required this.file,
    required this.onChosen,
  });

  final MealPages pages;
  final ReceivedFile file;

  /// Also closes this page and those above it.
  final void Function(BuildContext from, FileFolder? folder) onChosen;

  @override
  State<_IntoPage> createState() => _IntoPageState();
}

class _IntoPageState extends State<_IntoPage> {
  final _haste = Haste();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
  }

  @override
  void dispose() {
    _haste.dispose();
    super.dispose();
  }

  void _choose(FileFolder? folder) {
    if (!_haste.isActive) widget.onChosen(context, folder);
  }

  void _make() {
    if (_haste.isActive) return;
    openPage(
      context,
      FolderNamePage.choose(
        recipes: widget.pages.recipes,
        count: widget.file.toAdd.recipes.length,
        onChosen: (from, name) =>
            widget.onChosen(from, FileFolder(id: newId(), name: name)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final recipes = widget.pages.recipes;
    final chosen = widget.file.fate.folders.values.firstOrNull;
    // One that is here already stands among the others.
    final ofFile = widget.file.whole.folders
        .where((it) => recipes.folderNamed(it.name) == null)
        .where((it) => recipes.folder(it.id) == null)
        .firstOrNull;
    final made = widget.file.into?.folder;
    Widget? mark(bool isChosen) => isChosen
        ? AppIcon(
            AppIcons.check,
            size: AppSizes.tick,
            color: context.colors.accent,
            label: texts.nowHere,
          )
        : null;
    final folders = recipes.folders;
    final rows = [
      if (ofFile != null)
        AppRow(
          ofFile.name,
          text: texts.folderOfFileNew,
          icon: AppIcons.folder,
          trailing: mark(chosen != null && (made == null || made == ofFile)),
          hasArrow: false,
          onTap: () => _choose(ofFile),
        ),
      if (made != null && made != ofFile && (chosen?.isNew ?? false))
        AppRow(
          made.name,
          text: texts.newFolder,
          icon: AppIcons.folder,
          trailing: mark(true),
          hasArrow: false,
          onTap: () => _choose(made),
        ),
      for (final it in folders)
        AppRow(
          it.name,
          text: texts.recipeCount(it.recipes),
          icon: AppIcons.folder,
          trailing: mark(chosen?.id == it.id),
          hasArrow: false,
          onTap: () => _choose(FileFolder(id: it.id, name: it.name)),
        ),
      AppRow(
        texts.noFolder,
        icon: AppIcons.book,
        trailing: mark(chosen == null),
        hasArrow: false,
        onTap: () => _choose(null),
      ),
      AppRow(
        texts.newFolder,
        icon: AppIcons.plus,
        hasArrow: false,
        isLast: true,
        onTap: _make,
      ),
    ];
    return AppPage(
      title: texts.whichFolder,
      onBack: () => closePage(context),
      list: SliverList.list(children: rows),
      children: [
        AppText(
          texts.recipeCount(widget.file.toAdd.recipes.length),
          AppTextStyle.lead,
        ),
      ],
    );
  }
}
