// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/recipes.dart';
import '../app/theme.dart';
import '../data/data_file_store.dart';
import '../data/folder_store.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'delete_page.dart';
import 'folder_choice_pages.dart';
import 'meal_pages.dart';
import 'recipes_page.dart';
import 'saving.dart';

/// The recipes in one folder.
class FolderPage extends StatefulWidget {
  const FolderPage({super.key, required this.id, required this.pages});

  /// The name of its route, for the way back to it.
  static const name = 'folder';

  final String id;
  final MealPages pages;

  @override
  State<FolderPage> createState() => _FolderPageState();
}

class _FolderPageState extends State<FolderPage> {
  Recipes get _recipes => widget.pages.recipes;

  /// Its name is still there while the page closes because it was deleted.
  RecipeFolder? _last;

  void _putIn() => openPage(
    context,
    PickRecipesPage(pages: widget.pages, folderId: widget.id),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _recipes,
    builder: (context, _) {
      final texts = AppTexts.of(context);
      final folder = _recipes.folder(widget.id);
      final found = folder == null
          ? const <Never>[]
          : _recipes.inFolder(widget.id);
      _last = folder ?? _last;
      return AppPage(
        title: _last?.name ?? texts.tabRecipes,
        onBack: () => closePage(context),
        moreAction: folder == null
            ? null
            : IconAction(
                AppIcons.more,
                label: texts.moreForFolder,
                onTap: () => openPage(
                  context,
                  FolderMenuPage(folder: folder, pages: widget.pages),
                ),
              ),
        action: folder == null
            ? null
            : IconAction(
                AppIcons.plus,
                label: texts.newRecipe,
                onTap: () =>
                    widget.pages.beginRecipe(context, folderId: widget.id),
              ),
        list: RecipeRows(
          _recipes,
          found: found,
          isSearch: false,
          showsChanges: true,
          onTap: (it) => widget.pages.openRecipe(context, it.id),
        ),
        children: [
          ...recipesUnread(texts, _recipes),
          if (folder == null)
            AppNote(texts.folderIsGone)
          else if (found.isEmpty) ...[
            AppHeading(texts.folderIsEmpty, style: AppTextStyle.pageTitle),
            if (!_recipes.isEmpty) AppButton(texts.putSomeIn, onTap: _putIn),
          ],
        ],
      );
    },
  );
}

/// What else can be done with a folder.
class FolderMenuPage extends StatefulWidget {
  const FolderMenuPage({super.key, required this.folder, required this.pages});

  final RecipeFolder folder;
  final MealPages pages;

  @override
  State<FolderMenuPage> createState() => _FolderMenuPageState();
}

class _FolderMenuPageState extends State<FolderMenuPage> {
  final _haste = Haste();

  RecipeFolder get _folder => widget.folder;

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

  void _open(Widget page) {
    if (!_haste.isActive) openPage(context, page);
  }

  void _delete() {
    final texts = AppTexts.of(context);
    final messenger = ScaffoldMessenger.of(context);
    _open(
      DeletePage(
        title: _folder.name,
        question: texts.deleteFolder,
        stays: _folder.recipes == 0
            ? texts.noRecipesInIt
            : texts.itsRecipesStay(_folder.recipes),
        note: texts.folderInBin,
        button: texts.deleteTheFolder,
        onDelete: () => widget.pages.recipes.deleteFolder(_folder.id),
        onDone: (from) {
          closeToFirst(from);
          showNotice(messenger, (texts) => texts.folderDeleted);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return AppPage(
      title: _folder.name,
      onBack: () => closePage(context),
      foot: [
        AppButton(
          texts.deleteTheFolder,
          kind: ButtonKind.secondary,
          icon: AppIcons.bin,
          isWarning: true,
          onTap: _delete,
        ),
        AppText(
          texts.recipesInItStay,
          AppTextStyle.note,
          color: context.colors.muted,
          align: TextAlign.center,
        ),
      ],
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppRow(
              texts.rename,
              icon: AppIcons.edit,
              onTap: () => _open(
                FolderNamePage.rename(
                  recipes: widget.pages.recipes,
                  folder: _folder,
                ),
              ),
            ),
            AppRow(
              texts.putMoreIn,
              icon: AppIcons.plus,
              isLast: _folder.recipes == 0,
              onTap: () => _open(
                PickRecipesPage(pages: widget.pages, folderId: _folder.id),
              ),
            ),
            if (_folder.recipes > 0)
              AppRow(
                texts.sendFolder,
                text: texts.recipesInFile(_folder.recipes),
                icon: AppIcons.share,
                isLast: true,
                onTap: () {
                  if (_haste.isActive) return;
                  widget.pages.openSend(context, PickedFolder(_folder.id));
                },
              ),
          ],
        ),
      ],
    );
  }
}
