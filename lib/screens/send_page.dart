// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../app/sending.dart';
import '../app/theme.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../data/food_catalogue.dart';
import '../data/nutrients.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/kitchen_unit.dart';
import '../domain/recipe_names.dart';
import '../domain/recipe_note.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../platform/user_files.dart';
import '../widgets/app_box.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import '../widgets/waiting_page.dart';
import 'meal_pages.dart';
import 'note_page.dart';
import 'saving.dart';

/// Says what goes to somebody else before it does. All of it is read out of the
/// finished file, so that the page can't say anything else than the file.
class SendPage extends StatefulWidget {
  const SendPage({
    super.key,
    required this.pages,
    required this.picked,
    this.onShown,
  });

  final MealPages pages;
  final Picked picked;

  /// Called when the window with the apps was there. Whether anything was sent
  /// nobody knows.
  final VoidCallback? onShown;

  @override
  State<SendPage> createState() => _SendPageState();
}

class _SendPageState extends State<SendPage> {
  final _haste = Haste();
  FileToSend? _file;

  /// To say whether a copy of one of these has other values. Only opened if
  /// there is such a copy, and null if they can't be.
  FoodCatalogue? _basics;
  String Function(AppTexts texts)? _problem;
  var _isAsked = false;
  var _isBusy = false;
  var _hasAllNames = false;
  var _hasAllFoods = false;
  var _hasAllNotes = false;

  /// So many stand there at first: what is not in the file shall not be out of
  /// sight below 60 recipes.
  static const _few = 10;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
    if (_isAsked) return;
    _isAsked = true;
    unawaited(_read());
  }

  @override
  void dispose() {
    _haste.dispose();
    super.dispose();
  }

  void _readAgain() {
    setState(() => _problem = null);
    unawaited(_read());
  }

  Future<void> _openBasics(DataFile file, String language) async {
    if (!file.foods.any((it) => it.copiedFromSource == 'basic')) return;
    try {
      _basics = await widget.pages.openFoods(language);
    } catch (_) {
      // The page is as true without them.
    }
  }

  Future<void> _read() async {
    final language = Localizations.localeOf(context).languageCode;
    FileToSend? file;
    String Function(AppTexts)? problem;
    try {
      file = await widget.pages.sending.prepare(widget.picked);
      await _openBasics(file.content, language);
    } on DataFileException {
      problem = (texts) => texts.tooMuchToSend;
    } catch (_) {
      problem = (texts) => texts.recipesUnread;
    }
    if (!mounted) return;
    setState(() {
      _file = file;
      _problem = problem;
    });
  }

  /// Sends the bytes that the page shows, or none.
  Future<void> _send(FileToSend shown) async {
    if (_isBusy || _haste.isActive) return;
    final language = Localizations.localeOf(context).languageCode;
    final name = sentFileName(_nameOf(AppTexts.of(context), shown.content));
    setState(() {
      _isBusy = true;
      _problem = null;
    });
    String Function(AppTexts)? problem;
    try {
      final now = await widget.pages.sending.prepare(
        widget.picked,
        savedOn: shown.content.savedOn,
      );
      if (!mounted) return;
      if (listEquals(now.bytes, shown.bytes)) {
        await widget.pages.sending.send(shown, name);
        widget.onShown?.call();
      } else {
        await _openBasics(now.content, language);
        _file = now;
        problem = (texts) => texts.lookOnceMore;
      }
    } on DataFileException {
      problem = (texts) => texts.tooMuchToSend;
    } on UserFileException catch (error) {
      problem = switch (error.problem) {
        UserFileProblem.noWindow => (texts) => texts.noAppToSend,
        UserFileProblem.full => (texts) => texts.notSentFull,
        _ => (texts) => texts.notSent,
      };
    } catch (_) {
      problem = (texts) => texts.recipesUnread;
    }
    if (!mounted) return;
    // The window lay over the page, so nobody has seen it for a while.
    _haste.begin();
    setState(() {
      _isBusy = false;
      _problem = problem;
    });
  }

  void _close() {
    if (!_isBusy && !_haste.isActive) closePage(context);
  }

  /// The folder, the recipe, or how many there are.
  static String _nameOf(AppTexts texts, DataFile file) => switch ((
    file.folders,
    file.recipes,
  )) {
    ([final folder, ...], _) => folder.name,
    (_, [final recipe]) => recipe.name,
    // In the name of a file "recipes 3" can be found better than "3 recipes".
    (_, final all) => '${texts.tabRecipes} ${all.length}',
  };

  String _title(AppTexts texts) => switch (widget.picked) {
    PickedFolder() => texts.sendFolder,
    PickedRecipes(ids: Set(length: 1)) => texts.sendThisRecipe,
    PickedRecipes() => texts.sendRecipes,
  };

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    void back() {
      if (!_isBusy) closePage(context);
    }

    return PopScope(
      canPop: !_isBusy,
      child: switch (_file) {
        null when _problem == null => WaitingPage(
          title: _title(texts),
          onBack: back,
        ),
        null => AppPage(
          title: _title(texts),
          onBack: back,
          foot: [
            AppButton(texts.tryAgain, onTap: _readAgain),
            AppButton(texts.cancel, kind: ButtonKind.secondary, onTap: _close),
          ],
          children: [
            Semantics(liveRegion: true, child: _warning(_problem!(texts))),
          ],
        ),
        final file when file.content.recipes.isEmpty => AppPage(
          title: _title(texts),
          onBack: back,
          isCentered: true,
          foot: [AppButton(texts.ok, onTap: _close)],
          children: [
            AppHeading(texts.nothingToSend, isLive: true),
            AppText(texts.nothingToSendText, AppTextStyle.lead),
          ],
        ),
        final file => _page(texts, file, back),
      },
    );
  }

  static Widget _warning(String text) =>
      AppNote(text, icon: AppIcons.warning, isWarning: true);

  Widget _page(AppTexts texts, FileToSend shown, VoidCallback back) {
    final file = shown.content;
    final recipes = _sorted(file.recipes, (it) => it.name);
    final count = recipes.length;
    final names = [for (final it in recipes) it.name];
    final hidden = _hasAllNames || count <= _few + 2 ? 0 : count - _few;
    final isOne = count == 1;
    final isFolder = file.folders.isNotEmpty;
    final ids = {for (final it in recipes) it.id};
    final notice = switch (_problem) {
      final problem? => Semantics(
        liveRegion: true,
        child: _warning(problem(texts)),
      ),
      null => null,
    };
    // Above the buttons, so that they stay where they are. If they scroll with
    // the page, it has to come into sight wherever that is.
    final isPinned =
        context.hasLargeText || MediaQuery.sizeOf(context).height < 600;
    return AppPage(
      title: _title(texts),
      onBack: back,
      notice: isPinned ? notice : null,
      foot: [
        if (!isPinned) ?notice,
        AppButton(texts.pickMessenger, onTap: () => unawaited(_send(shown))),
        AppButton(texts.cancel, kind: ButtonKind.secondary, onTap: _close),
      ],
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppHeading(
              isFolder || isOne
                  ? _nameOf(texts, file)
                  : texts.recipesInFile(count),
              style: AppTextStyle.title,
            ),
            if (isFolder || isOne)
              AppText(
                isFolder ? texts.recipesInFile(count) : _parts(texts, file),
                AppTextStyle.lead,
              ),
          ],
        ),
        if (isFolder || !isOne)
          AppText(
            hidden == 0
                ? names.join(', ')
                : texts.namesAndMore(names.take(_few).join(', '), hidden),
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        if (isFolder || !isOne)
          AppText(
            _parts(texts, file),
            AppTextStyle.body,
            color: context.colors.muted,
          ),
        if (hidden > 0)
          _showAll(texts.showAllRecipes, () => _hasAllNames = true),
        ..._notes(texts, recipes),
        ..._foods(texts, file),
        AppBox(
          children: [
            AppText(texts.notInFile, AppTextStyle.sectionTitle),
            AppText(texts.notInFileText, AppTextStyle.lead),
          ],
        ),
        if (widget.pages.recipes
            .find('')
            .any((it) => it.isChanged && ids.contains(it.id)))
          AppNote(texts.changesNotInFile),
        AppNote(texts.anyoneCanRead),
      ],
    );
  }

  /// What of the recipes is in the file.
  static String _parts(AppTexts texts, DataFile file) {
    final hasDays = file.recipes.any((it) => it.mealsPerDay != null);
    final hasWeight = file.recipes.any((it) => it.finishedGrams != null);
    return texts.partsInFile(switch ((hasDays, hasWeight)) {
      (true, true) => 'both',
      (true, false) => 'days',
      (false, true) => 'weight',
      (false, false) => 'none',
    });
  }

  Widget _showAll(String text, VoidCallback show) => AppButton(
    text,
    kind: ButtonKind.link,
    onTap: () {
      if (_haste.isActive) return;
      _haste.begin();
      setState(show);
    },
  );

  /// The notes of the recipes. Of several only how each begins; a tap shows all
  /// of it.
  List<Widget> _notes(AppTexts texts, List<FileRecipe> recipes) {
    if (recipes case [FileRecipe(:final name, :final note)]) {
      return [
        if (note != null)
          NoteSection(note, title: name, heading: texts.notesGoAlong(1)),
      ];
    }
    final all = [
      for (final FileRecipe(:name, :note) in recipes)
        if (note != null) (name, note),
    ];
    if (all.isEmpty) return const [];
    final most = _hasAllNotes || all.length <= _few + 2 ? all.length : _few;
    return [
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: AppText(
              texts.notesGoAlong(all.length),
              AppTextStyle.sectionTitle,
            ),
          ),
          for (final (i, (name, note)) in all.take(most).indexed)
            AppRow(
              name,
              text: shortened(startOfNote(note), most: 100),
              isLast: i == most - 1,
              onTap: () {
                if (!_isBusy && !_haste.isActive) {
                  openPage(context, ReadNotePage(note, title: name));
                }
              },
            ),
        ],
      ),
      if (most < all.length)
        _showAll(texts.showAllNotes(all.length), () => _hasAllNotes = true),
    ];
  }

  /// The own foods and the scanned packages that go along, also those own foods
  /// that are deleted: a recipe has their names and values.
  List<Widget> _foods(AppTexts texts, DataFile file) {
    final kept = {for (final it in file.foods) it.id};
    final packages = {for (final it in file.products) it.key: it};
    final used = <String>{};
    final deleted = <(String, String)>{};
    for (final recipe in file.recipes) {
      for (final it in recipe.ingredients) {
        if (it.source == OwnFood.sourceName && !kept.contains(it.key)) {
          deleted.add((it.name, _calories(texts, it.nutrients)));
        }
        if (it.source != Product.sourceName) continue;
        final package = packages[it.key]!;
        if (it.name == package.name &&
            _haveSameValues(it.nutrients, package.nutrients)) {
          used.add(it.key);
        } else {
          deleted.add((
            it.name,
            '${_calories(texts, it.nutrients, isPer100Millilitres: package.isPer100Millilitres)}, '
                '${texts.correctedInFile}',
          ));
        }
      }
    }
    final own = _sorted([
      for (final it in file.foods) (it.name, _aboutFood(texts, file, it)),
      ...deleted,
    ], (it) => it.$1);
    final scanned = [
      for (final it in _sorted(file.products, (it) => it.name))
        (
          it.name,
          [
            (used.contains(it.key)
                ? texts.packageValues
                : texts.beforeCorrection)(
              _calories(
                texts,
                it.nutrients,
                isPer100Millilitres: it.isPer100Millilitres,
              ),
            ),
            ..._weights(texts, file, Product.sourceName, it.key),
          ].join(', '),
        ),
    ];
    final all = own.length + scanned.length;
    final most = _hasAllFoods || all <= _few + 2 ? all : _few;
    final shownOwn = own.take(most).toList();
    final shownScanned = scanned.take(most - shownOwn.length).toList();
    final recipes = file.recipes.length;
    return [
      if (own.isNotEmpty) _section(texts.ownFoodsGoAlong(recipes), shownOwn),
      // Its heading stays, or nobody would know that there are any.
      if (scanned.isNotEmpty)
        _section(texts.packagesGoAlong(recipes), shownScanned),
      if (most < all)
        _showAll(texts.showAllFoods(all), () => _hasAllFoods = true),
      if (scanned.isNotEmpty) AppNote(texts.packagesInFile),
    ];
  }

  Widget _section(String heading, List<(String, String)> rows) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(
        header: true,
        child: AppText(heading, AppTextStyle.sectionTitle),
      ),
      for (final (i, (name, text)) in rows.indexed)
        AppRow(name, text: text, isLast: i == rows.length - 1),
    ],
  );

  String _aboutFood(AppTexts texts, DataFile file, FileFood food) => [
    _calories(
      texts,
      food.nutrients,
      isPer100Millilitres: food.isPer100Millilitres,
    ),
    switch (food.copiedFromSource) {
      null => null,
      Product.sourceName => texts.correctedInFile,
      _ when _isUnchanged(food) => texts.copiedAsIsInFile,
      _ => texts.copiedInFile,
    },
    if (food.barcode != null) texts.packageNumberInFile,
    ..._weights(texts, file, OwnFood.sourceName, food.id),
  ].nonNulls.join(', ');

  /// Whether it still has the values of the basic food it is a copy of.
  bool _isUnchanged(FileFood food) =>
      _basics?.foods[food.copiedFromKey!]?.per100Grams.isSameAs(
        decodeAmounts(food.nutrients),
      ) ??
      false;

  static bool _haveSameValues(String a, String b) =>
      decodeAmounts(a).isSameAs(decodeAmounts(b));

  Iterable<String> _weights(
    AppTexts texts,
    DataFile file,
    String source,
    String key,
  ) {
    final units = [
      for (final unit in KitchenUnit.values)
        for (final it in file.weights)
          if (it.source == source && it.key == key && it.unit == unit)
            texts.counted(KitchenCount.one, unit),
    ];
    return [if (units.isNotEmpty) texts.withYourWeight(units.join(', '))];
  }

  static String _calories(
    AppTexts texts,
    String nutrients, {
    bool? isPer100Millilitres,
  }) => texts.caloriesPer100Grams(
    decodeAmounts(nutrients),
    isPer100Millilitres: isPer100Millilitres,
  );

  static List<T> _sorted<T>(List<T> all, String Function(T) nameOf) =>
      [...all]
        ..sort((a, b) => plainName(nameOf(a)).compareTo(plainName(nameOf(b))));
}
