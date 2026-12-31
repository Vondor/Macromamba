// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/data_file_store.dart';
import '../data/folder_store.dart';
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
import 'folder_page.dart';
import 'meal_pages.dart';
import 'recipes_page.dart';
import 'saving.dart';

/// What else can be done with the recipes.
class RecipesMenuPage extends StatelessWidget {
  const RecipesMenuPage({super.key, required this.pages});

  final MealPages pages;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: texts.tabRecipes,
      onBack: () => closePage(context),
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(
              texts.putInFolders,
              text: texts.putInFoldersText,
              icon: AppIcons.folder,
              onTap: () => openPage(context, PickRecipesPage(pages: pages)),
            ),
            AppRow(
              texts.sendRecipes,
              text: texts.sendRecipesText,
              icon: AppIcons.share,
              isLast: true,
              onTap: () =>
                  openPage(context, PickRecipesPage.toSend(pages: pages)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Ticks recipes to put them into a folder: into that with the [folderId], or
/// into one that the next page asks for. Or ticks them to send them to
/// somebody.
class PickRecipesPage extends StatefulWidget {
  const PickRecipesPage({super.key, required this.pages, this.folderId})
    : isToSend = false;

  const PickRecipesPage.toSend({super.key, required this.pages})
    : folderId = null,
      isToSend = true;

  final MealPages pages;

  /// Its recipes are not in the list.
  final String? folderId;
  final bool isToSend;

  @override
  State<PickRecipesPage> createState() => _PickRecipesPageState();
}

class _PickRecipesPageState extends State<PickRecipesPage> with Saving {
  final _controller = TextEditingController();

  /// Also those that the search does not show.
  final _ticked = <String>{};

  /// Whether the button was tapped without any.
  var _isNoneTicked = false;

  /// Whether those that are ticked were offered to other apps already.
  var _isOffered = false;

  Recipes get _recipes => widget.pages.recipes;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _tick(String id) {
    // The second tap of two on the page before is not for this row.
    if (isSaving || isHasty) return;
    setState(() {
      if (!_ticked.remove(id)) _ticked.add(id);
      _isNoneTicked = false;
      _isOffered = false;
    });
  }

  /// Those that are ticked and still there.
  Set<String> get _there => {
    for (final it in _recipes.find(''))
      if (_ticked.contains(it.id)) it.id,
  };

  /// A tick or two are quickly made again. More of them are not lost without a
  /// question.
  bool get _asks => _there.length >= 3 && !_isOffered;

  void _leave() {
    if (!_asks) return goBack();
    if (isSaving || isHasty) return;
    openPage(
      context,
      _LeaveTicksPage(
        count: _there.length,
        isToSend: widget.isToSend,
        onLeave: () {
          if (mounted) closePage(context);
        },
      ),
    );
  }

  Future<void> _goOn(Set<String> ticked) async {
    if (isSaving || isHasty) return;
    if (ticked.isEmpty) return setState(() => _isNoneTicked = true);
    if (widget.isToSend) {
      return widget.pages.openSend(
        context,
        PickedRecipes(ticked),
        onShown: () {
          if (mounted) setState(() => _isOffered = true);
        },
      );
    }
    final folder = _recipes.folder(widget.folderId);
    if (folder == null) {
      return unawaited(
        openPage(
          context,
          WhichFolderPage(
            pages: widget.pages,
            moving: ticked,
            onDone: closeToFirst,
          ),
        ),
      );
    }
    final messenger = ScaffoldMessenger.of(context);
    final isMoved = await save(() => _recipes.move(ticked, folder.id));
    if (!isMoved || !mounted) return;
    closeUntil(context, FolderPage.name);
    _showMoved(messenger, ticked.length, folder.name);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _recipes,
    builder: (context, _) => PopScope(
      canPop: !isSaving && !_asks,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _leave();
      },
      child: _page(context),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final folderId = widget.folderId;
    // Those that are going in stay in the list until the page is closed.
    final all = [
      for (final it in _recipes.find(''))
        if (folderId == null ||
            it.folderId != folderId ||
            _ticked.contains(it.id))
          it,
    ];
    final typed = _controller.text.trim();
    final fitting = {for (final it in _recipes.find(typed)) it.id};
    final found = [
      for (final it in all)
        if (fitting.contains(it.id)) it,
    ];
    // Without one that is gone.
    final ticked = _there;
    final hidden = [
      for (final it in all)
        if (ticked.contains(it.id) && !fitting.contains(it.id)) it.name,
    ];
    // What the search would find if it were not there already.
    final here = [
      if (folderId != null && typed.isNotEmpty)
        for (final it in _recipes.find(typed))
          if (it.folderId == folderId && !_ticked.contains(it.id)) it.name,
    ];
    // Long names would push the button out of sight.
    final isTight =
        context.hasLargeText ||
        MediaQuery.sizeOf(context).height -
                MediaQuery.viewInsetsOf(context).bottom <
            600;
    return AppPage(
      title: widget.isToSend
          ? texts.sendRecipes
          : folderId == null
          ? texts.putInFolder
          : texts.putMoreIn,
      onBack: _leave,
      isFootPinned: true,
      foot: [
        if (all.isNotEmpty) ...[
          if (hidden.isNotEmpty)
            AppText(
              texts.alsoPicked(
                isTight
                    ? texts.number(hidden.length)
                    : shortened(_someOf(texts, hidden), most: 400),
              ),
              AppTextStyle.note,
              color: context.colors.muted,
            ),
          if (saveProblem case final problem?) NotSavedNote(problem),
          if (_isNoneTicked)
            Semantics(
              liveRegion: true,
              child: AppNote(
                texts.tickFirst,
                icon: AppIcons.warning,
                isWarning: true,
              ),
            ),
          AppButton(switch ((ticked.length, folderId)) {
            (0, _) when widget.isToSend => texts.goOn,
            (final count, _) when widget.isToSend => texts.goOnWith(count),
            (0, null) => texts.chooseFolder,
            (0, _) => texts.putSomeIn,
            (final count, null) => texts.chooseFolderFor(count),
            (final count, _) => texts.putCountIn(count),
          }, onTap: () => unawaited(_goOn(ticked))),
        ],
      ],
      list: RecipeRows(
        _recipes,
        found: found,
        isSearch: typed.isNotEmpty,
        showsFolder: true,
        ticked: ticked,
        onTap: (it) => _tick(it.id),
      ),
      children: [
        ...recipesUnread(texts, _recipes),
        if (all.isEmpty)
          AppHeading(texts.allInFolder, style: AppTextStyle.pageTitle)
        else
          RecipeSearchField(
            controller: _controller,
            onChanged: () => setState(() {}),
          ),
        if (all.isNotEmpty && here.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.alreadyInHere(_someOf(texts, here)),
              icon: AppIcons.folder,
            ),
          )
        else if (all.isNotEmpty && found.isEmpty)
          Semantics(
            liveRegion: true,
            child: AppHeading(
              texts.nothingFound(typed),
              style: AppTextStyle.pageTitle,
            ),
          ),
      ],
    );
  }

  /// Not all of many, or they would take the room of the list.
  static String _someOf(AppTexts texts, List<String> names) => names.length > 3
      ? texts.namesAndMore(names.take(2).join(', '), names.length - 2)
      : names.join(', ');
}

/// Asks whoever leaves with ticked recipes.
class _LeaveTicksPage extends StatelessWidget {
  const _LeaveTicksPage({
    required this.count,
    required this.isToSend,
    required this.onLeave,
  });

  final int count;
  final bool isToSend;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      isCentered: true,
      foot: [
        AppButton(texts.goOnPicking, onTap: () => closePage(context)),
        AppButton(
          isToSend ? texts.dontSend : texts.dontMove,
          kind: ButtonKind.secondary,
          onTap: () {
            if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
            closePage(context);
            onLeave();
          },
        ),
      ],
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: AppIcon(
            isToSend ? AppIcons.share : AppIcons.folder,
            size: AppSizes.bigIcon,
            color: context.colors.accent,
          ),
        ),
        AppHeading(isToSend ? texts.notSentYet : texts.notMovedYet),
        AppText(texts.ticksAreGone(count), AppTextStyle.lead),
      ],
    );
  }
}

void _showMoved(ScaffoldMessengerState messenger, int count, String? folder) =>
    showNotice(
      messenger,
      (texts) =>
          folder == null ? texts.movedOut(count) : texts.movedIn(count, folder),
    );

/// Asks where recipes go. A tap does it.
class WhichFolderPage extends StatefulWidget {
  const WhichFolderPage({
    super.key,
    required this.pages,
    required this.moving,
    this.name,
    required this.onDone,
  });

  final MealPages pages;

  /// The ids of the recipes.
  final Set<String> moving;

  /// What the recipe is called, if it is a certain one.
  final String? name;

  /// Closes this page, whose context it gets, and those before it.
  final void Function(BuildContext from) onDone;

  @override
  State<WhichFolderPage> createState() => _WhichFolderPageState();
}

class _WhichFolderPageState extends State<WhichFolderPage> with Saving {
  Recipes get _recipes => widget.pages.recipes;

  Future<void> _move(RecipeFolder? to) async {
    if (isSaving || isHasty) return;
    final messenger = ScaffoldMessenger.of(context);
    final isMoved = await save(() => _recipes.move(widget.moving, to?.id));
    if (!isMoved || !mounted) return;
    widget.onDone(context);
    _showMoved(messenger, widget.moving.length, to?.name);
  }

  void _make() {
    if (isSaving || isHasty) return;
    openPage(
      context,
      FolderNamePage.make(
        recipes: _recipes,
        moving: widget.moving,
        onDone: widget.onDone,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => stayWhileSaving(
    ListenableBuilder(
      listenable: _recipes,
      builder: (context, _) => _page(context),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final folders = _recipes.folders;
    // Null in it stands for no folder.
    final places = {
      for (final it in _recipes.find(''))
        if (widget.moving.contains(it.id)) it.folderId,
    };
    final here = places.length == 1 ? places : const <String?>{};
    Widget? mark(String? id) => here.contains(id)
        ? AppIcon(
            AppIcons.check,
            size: AppSizes.tick,
            color: context.colors.accent,
            label: texts.nowHere,
          )
        : null;
    final problem = saveProblem;
    return AppPage(
      title: texts.whichFolder,
      onBack: goBack,
      // Beside the rows, which can be many, wherever the page is scrolled to.
      notice: problem == null ? null : NotSavedNote(problem),
      list: SliverList.builder(
        itemCount: folders.length + 2,
        itemBuilder: (context, i) {
          if (i < folders.length) {
            final it = folders[i];
            return AppRow(
              key: ValueKey(it.id),
              it.name,
              text: texts.recipeCount(it.recipes),
              icon: AppIcons.folder,
              trailing: mark(it.id),
              hasArrow: false,
              onTap: () => unawaited(_move(it)),
            );
          }
          return i == folders.length
              ? AppRow(
                  texts.noFolder,
                  icon: AppIcons.book,
                  trailing: mark(null),
                  hasArrow: false,
                  onTap: () => unawaited(_move(null)),
                )
              : AppRow(
                  texts.newFolder,
                  icon: AppIcons.plus,
                  hasArrow: false,
                  isLast: true,
                  onTap: _make,
                );
        },
      ),
      children: [
        AppText(
          widget.name ?? texts.recipeCount(widget.moving.length),
          AppTextStyle.lead,
        ),
      ],
    );
  }
}

/// Asks for the name of a folder: of a new one, or another one for an old one.
class FolderNamePage extends StatefulWidget {
  /// The recipes with the ids [moving] go into the new folder.
  const FolderNamePage.make({
    super.key,
    required this.recipes,
    required this.moving,
    required void Function(BuildContext from) this.onDone,
  }) : folder = null,
       count = null,
       onChosen = null;

  /// Makes no folder. [onChosen] gets the name of a new one, and also closes
  /// this page, for [count] recipes that are not here yet.
  const FolderNamePage.choose({
    super.key,
    required this.recipes,
    required int this.count,
    required void Function(BuildContext from, String name) this.onChosen,
  }) : folder = null,
       moving = const {},
       onDone = null;

  const FolderNamePage.rename({
    super.key,
    required this.recipes,
    required RecipeFolder this.folder,
  }) : moving = const {},
       onDone = null,
       count = null,
       onChosen = null;

  final Recipes recipes;
  final Set<String> moving;

  /// The one that gets another name.
  final RecipeFolder? folder;

  /// Closes this page, whose context it gets, and those before it.
  final void Function(BuildContext from)? onDone;

  final int? count;
  final void Function(BuildContext from, String name)? onChosen;

  @override
  State<FolderNamePage> createState() => _FolderNamePageState();
}

class _FolderNamePageState extends State<FolderNamePage> with Saving {
  late final _controller = TextEditingController(text: _old?.name);

  /// As for the name of a recipe.
  late final _mostLetters = math.max(100, _old?.name.characters.length ?? 0);
  String Function(AppTexts texts)? _error;

  RecipeFolder? get _old => widget.folder;
  Recipes get _recipes => widget.recipes;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Two that are called the same could not be told apart, and a file would make
  /// one of them.
  RecipeFolder? _namesake() =>
      _recipes.folderNamed(trimmedName(_controller.text), except: _old?.id);

  Future<void> _save() async {
    if (isSaving || isHasty) return;
    final name = trimmedName(_controller.text);
    if (!hasVisible(name)) {
      return setState(() => _error = (texts) => texts.nameMissing);
    }
    final old = _old;
    final namesake = _namesake();
    if (old != null) {
      // Not if it was called the same before: only the capitals may be other
      // ones now.
      if (namesake != null && plainName(name) != plainName(old.name)) {
        return setState(() => _error = (texts) => texts.folderNameTaken);
      }
      final isSaved = await save(() => _recipes.renameFolder(old.id, name));
      if (isSaved && mounted) closeUntil(context, FolderPage.name);
      return;
    }
    if (widget.onChosen case final onChosen?) {
      return onChosen(context, namesake?.name ?? name);
    }
    final messenger = ScaffoldMessenger.of(context);
    final isSaved = await save(
      () => namesake == null
          ? _recipes.makeFolder(name, widget.moving)
          : _recipes.move(widget.moving, namesake.id),
    );
    if (!isSaved || !mounted) return;
    widget.onDone!(context);
    _showMoved(messenger, widget.moving.length, namesake?.name ?? name);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final namesake = _old == null ? _namesake() : null;
    return stayWhileSaving(
      AppPage(
        title: _old == null ? texts.newFolder : texts.rename,
        onBack: goBack,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            widget.onChosen == null ? texts.save : texts.chooseIt,
            onTap: () => unawaited(_save()),
          ),
          AppButton(
            texts.cancel,
            kind: ButtonKind.secondary,
            onTap: () {
              if (!isHasty) goBack();
            },
          ),
        ],
        children: [
          AppField(
            _old == null ? texts.folderName : texts.newName,
            controller: _controller,
            hasFocusAtFirst: true,
            action: TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(_mostLetters)],
            error: _error?.call(texts),
            onChanged: (_) => setState(() => _error = null),
            onDone: () => unawaited(_save()),
          ),
          if (_old == null)
            Semantics(
              liveRegion: namesake != null,
              child: AppText(
                [
                  if (namesake != null) texts.folderIsThere(namesake.name),
                  texts.goInThere(widget.count ?? widget.moving.length),
                ].join(' '),
                AppTextStyle.body,
                color: context.colors.muted,
              ),
            ),
        ],
      ),
    );
  }
}
