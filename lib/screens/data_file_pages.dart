// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/data_moving.dart';
import '../app/theme.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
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
import 'file_password_pages.dart';
import 'meal_pages.dart';
import 'saving.dart';

/// Opens the pages that take recipes, own foods, cooked pots and days out of the
/// app and back in (D-029, D-048).
final class DataFilePages {
  DataFilePages({
    required this.meals,
    required this.moving,
    required this.onShowRecipes,
  });

  final MealPages meals;
  final DataMoving moving;

  /// Closes all pages and shows the tab with the recipes.
  final VoidCallback onShowRecipes;

  /// A file was to have a password, and Android closed the app before it was
  /// written. So the next one is not saved without a word, on whatever page,
  /// until that is done or the user says "No password".
  var owesPassword = false;

  void openSave(BuildContext from) => openPage(from, SaveFilePage(pages: this));

  /// Goes on with a file that was picked before Android closed the app behind
  /// the window.
  void goOn(BuildContext from, PickedFile picked) {
    if (picked.isLocked) owesPassword = true;
    openPage(
      from,
      picked.isNew
          ? SaveFilePage(pages: this, place: picked.place)
          : FromFilePage(pages: this, place: picked.place),
    );
  }
}

/// Saves everything as a file, and leads to getting it back from one.
class SaveFilePage extends StatefulWidget {
  const SaveFilePage({super.key, required this.pages, this.place});

  final DataFilePages pages;

  /// Picked already: then the file is written at once, or after the password
  /// if that has to be typed once more.
  final FilePlace? place;

  @override
  State<SaveFilePage> createState() => _SaveFilePageState();
}

class _SaveFilePageState extends State<SaveFilePage> {
  DataCounts? _here;
  var _isUnread = false;

  var _isBusy = false;
  var _isWriting = false;
  PreparedFile? _saved;

  /// For the next file. Kept until it is written, so that another try after
  /// something went wrong makes no open file. It changes only inside [_once],
  /// so never while a file is being saved. Whether a file has one is asked of
  /// the [PreparedFile], not of this.
  String? _password;

  /// What did not work, in the words of the page.
  List<String> Function(AppTexts texts)? _problem;

  DataMoving get _moving => widget.pages.moving;
  late final _data = Listenable.merge([
    widget.pages.meals.recipes,
    widget.pages.meals.ownFoods.foods,
    widget.pages.meals.ownFoods.foods.weights,
    widget.pages.meals.pots,
    widget.pages.meals.day,
  ]);

  @override
  void initState() {
    super.initState();
    // The page below shows other numbers after something was added.
    _data.addListener(_count);
    unawaited(_count());
    final place = widget.place;
    if (place == null) return;
    if (widget.pages.owesPassword) {
      // No page can be opened yet.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_saveTo(place)),
      );
    } else {
      unawaited(_saveTo(place));
    }
  }

  /// Sets the password for the next file, or takes it away. False if the user
  /// went back without an answer.
  Future<bool> _askPassword({bool isAgain = false}) async {
    var isAnswered = false;
    await openPage(
      context,
      SetPasswordPage(
        isAskedAgain: isAgain,
        onDone: (password) {
          isAnswered = true;
          if (password == null) widget.pages.owesPassword = false;
          setState(() => _password = password);
        },
      ),
    );
    return isAnswered;
  }

  /// False if the next file was to have a password that is gone, and the user
  /// did not say what to do. Then it must not be written open.
  Future<bool> _hasPasswordOrNeedsNone() async {
    if (!widget.pages.owesPassword || _password != null) return true;
    final isAnswered = await _askPassword(isAgain: true);
    if (!isAnswered && mounted) {
      // Android has made the empty file already.
      setState(() => _problem = (texts) => [texts.fileNotWhole]);
    }
    return isAnswered && mounted;
  }

  @override
  void dispose() {
    _data.removeListener(_count);
    super.dispose();
  }

  Future<void> _count() async {
    DataCounts? counts;
    try {
      counts = await _moving.count();
    } catch (_) {
      // Said below.
    }
    if (!mounted) return;
    setState(() {
      _here = counts ?? _here;
      _isUnread = counts == null;
    });
  }

  /// Null if the user closed the window or it did not open.
  Future<FilePlace?> _pick(Future<FilePlace?> Function() window) async {
    try {
      return await window();
    } catch (_) {
      if (mounted) setState(() => _problem = (texts) => [texts.noFileWindow]);
      return null;
    }
  }

  /// One thing at a time: the second of two quick taps does nothing.
  Future<void> _once(
    Future<void> Function() action, {
    bool keepsProblem = false,
  }) async {
    if (_isBusy) return;
    _isBusy = true;
    if (!keepsProblem) setState(() => _problem = null);
    try {
      await action();
    } finally {
      _isBusy = false;
    }
  }

  /// Null if it did not work.
  Future<PreparedFile?> _prepare({bool isPicked = false}) async {
    final password = _password;
    // Takes its time on purpose.
    if (password != null) setState(() => _isWriting = true);
    try {
      return await _moving.prepare(password: password);
    } catch (_) {
      if (!mounted) return null;
      setState(
        () => _problem = (texts) => [
          texts.fileNotMade,
          // Android has made the empty file already.
          if (isPicked) texts.fileNotWhole,
        ],
      );
      return null;
    } finally {
      if (mounted && _isWriting) setState(() => _isWriting = false);
    }
  }

  /// Everything is ready before Android makes the file, so that no empty one
  /// stays behind.
  Future<void> _save() => _once(() async {
    if (!await _hasPasswordOrNeedsNone()) return;
    final file = await _prepare();
    if (file == null || !mounted) return;
    final place = await _pick(
      () => pickNewFile(_moving.newFileName, isLocked: file.isLocked),
    );
    if (place != null && mounted) await _write(place, file);
  });

  Future<void> _saveTo(FilePlace place) => _once(() async {
    if (!await _hasPasswordOrNeedsNone()) return;
    final file = await _prepare(isPicked: true);
    if (file != null && mounted) await _write(place, file);
  });

  Future<void> _write(FilePlace place, PreparedFile file) async {
    setState(() => _isWriting = true);
    UserFileException? error;
    try {
      await _moving.write(place, file);
    } on UserFileException catch (caught) {
      error = caught;
    }
    if (!mounted) return;
    setState(() {
      _isWriting = false;
      if (error == null) {
        _saved = file;
        if (file.isLocked) {
          _password = null;
          widget.pages.owesPassword = false;
        }
      } else {
        final UserFileException(:problem, :isLeft, :isOldLost) = error;
        _problem = (texts) => [
          problem == UserFileProblem.full
              ? texts.fileNotSavedFull
              : texts.fileNotSaved,
          if (isOldLost) texts.oldFileLost,
          if (isLeft) texts.fileNotWhole,
        ];
      }
    });
  }

  Future<void> _get() => _once(() async {
    final place = await _pick(pickFile);
    if (place == null || !mounted) return;
    openPage(context, FromFilePage(pages: widget.pages, place: place));
  });

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    if (_isWriting) {
      return PopScope(
        canPop: false,
        child: WaitingPage(title: texts.saveOrGetData),
      );
    }
    if (_saved case final saved?) return _savedPage(texts, saved);
    final here = _here;
    if (here == null && !_isUnread) {
      return WaitingPage(
        title: texts.saveOrGetData,
        onBack: () => closePage(context),
      );
    }
    final isEmpty = here != null && !here.isAny;
    final meals = widget.pages.meals;
    final rows = [
      if (here != null) ...[
        (texts.tabRecipes, here.recipes),
        // The others only for those who have some.
        if (here.folders > 0) (texts.folders, here.folders),
        (texts.myFoods, here.foods),
        if (here.products > 0) (texts.scannedPackages, here.products),
        if (here.weights > 0) (texts.ownWeights, here.weights),
        if (here.pots > 0) (texts.cookedAhead, here.pots),
        if (here.eaten > 0) (texts.entriesOfDays, here.eaten),
      ],
    ];
    return AppPage(
      title: texts.saveOrGetData,
      onBack: () => closePage(context),
      foot: [
        if (_problem case final problem?)
          Semantics(
            liveRegion: true,
            child: AppNote(
              problem(texts).join(' '),
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
        if (!isEmpty && !_isUnread)
          AppButton(texts.saveTheFile, onTap: () => unawaited(_save())),
        AppButton(
          texts.getFromFile,
          kind: isEmpty ? ButtonKind.primary : ButtonKind.secondary,
          onTap: () => unawaited(_get()),
        ),
      ],
      children: [
        if (_isUnread) ...[
          AppNote(texts.recipesUnread, icon: AppIcons.warning, isWarning: true),
          AppButton(
            texts.tryAgain,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_count()),
          ),
        ] else if (isEmpty) ...[
          AppHeading(texts.nothingToSave),
          AppText(texts.nothingToSaveText, AppTextStyle.lead),
          if (meals.hasMeal) AppNote(texts.openMealFirst),
        ] else ...[
          AppHeading(texts.saveFileHead),
          AppText(texts.saveFileText, AppTextStyle.lead),
          Column(
            children: [
              // First, so that it is seen without scrolling on a small phone.
              AppRow(
                texts.password,
                text: _password != null
                    ? texts.passwordOn
                    : widget.pages.owesPassword
                    ? texts.passwordGone
                    : texts.passwordOff,
                onTap: () => unawaited(_once(_askPassword, keepsProblem: true)),
              ),
              for (final (i, (name, count)) in rows.indexed)
                AppRow(
                  name,
                  value: texts.number(count),
                  isLast: i == rows.length - 1,
                ),
            ],
          ),
          if (meals.hasMeal) AppNote(texts.openMealNotInFile),
          if (meals.recipes.find('').any((it) => it.isChanged))
            AppNote(texts.changesNotInFile),
        ],
      ],
    );
  }

  Widget _savedPage(AppTexts texts, PreparedFile saved) => _Statement(
    title: texts.saveOrGetData,
    icon: AppIcons.check,
    heading: texts.fileSaved,
    lines: [
      texts.inTheFile(texts.dataCounts(saved.counts)),
      if (saved.isLocked) texts.fileSavedLocked,
      texts.fileSavedNext,
    ],
    note: texts.fileSavedKeep,
    foot: [AppButton(texts.ok, onTap: () => closePage(context))],
  );
}

/// Shows what is in a file, and adds it if the user wants that.
class FromFilePage extends StatefulWidget {
  const FromFilePage({super.key, required this.pages, required this.place});

  final DataFilePages pages;
  final FilePlace place;

  @override
  State<FromFilePage> createState() => _FromFilePageState();
}

class _FromFilePageState extends State<FromFilePage> with Saving<FromFilePage> {
  DataFile? _file;

  /// Why there is no [_file]. Null in it: it could not be opened.
  (FileProblem?,)? _problem;
  AddedData? _added;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read({String? password}) async {
    DataFile? file;
    (FileProblem?,)? problem;
    try {
      file = await widget.pages.moving.read(widget.place, password: password);
    } on DataFileException catch (error) {
      problem = (error.problem,);
    } catch (_) {
      problem = (null,);
    }
    if (!mounted) return;
    setState(() {
      _file = file;
      _problem = problem;
    });
  }

  void _readAgain({String? password}) {
    setState(() => _problem = null);
    unawaited(_read(password: password));
  }

  Future<void> _add(DataFile file) => save(() async {
    _added = await widget.pages.moving.add(file);
    // It is stored: what can't be read again now is a matter of those pages.
    await widget.pages.meals.readAdded();
  });

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(switch ((_file, _problem, _added)) {
      _ when isSaving => WaitingPage(title: texts.fromFile),
      (final file?, _, final added?) => _donePage(texts, file, added),
      (final file?, _, _) => _questionPage(texts, file),
      (
        _,
        (final problem && (FileProblem.locked || FileProblem.wrongPassword),),
        _,
      ) =>
        AskPasswordPage(
          isWrong: problem == FileProblem.wrongPassword,
          onOpen: (password) => _readAgain(password: password),
          onBack: goBack,
        ),
      (_, (final problem,), _) => _problemPage(texts, problem),
      _ => WaitingPage(title: texts.fromFile, onBack: goBack),
    });
  }

  Widget _questionPage(AppTexts texts, DataFile file) {
    final counts = countsOf(file);
    final isEmpty = !counts.isAny;
    return AppPage(
      title: texts.fromFile,
      onBack: goBack,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        if (isEmpty)
          AppButton(texts.ok, onTap: goBack)
        else ...[
          AppButton(texts.addIt, onTap: () => unawaited(_add(file))),
          AppButton(texts.cancel, kind: ButtonKind.secondary, onTap: goBack),
        ],
      ],
      children: [
        AppBox(
          children: [
            AppText(
              texts.fileFrom(texts.day(file.savedOn)),
              AppTextStyle.sectionTitle,
            ),
            AppText(
              isEmpty ? texts.fileIsEmpty : texts.dataCounts(counts),
              AppTextStyle.lead,
            ),
          ],
        ),
        if (!isEmpty) ...[
          AppHeading(texts.addQuestion),
          AppText(texts.addText, AppTextStyle.lead),
          if (file.recipes.any(
            (it) => it.ingredients.any(
              (it) =>
                  it.source == OwnFood.sourceName &&
                  Product.isKeyInFile(it.key),
            ),
          ))
            AppNote(texts.scannedNotInThisFile),
          if (file.folders.isNotEmpty && file.recipes.isNotEmpty)
            AppNote(texts.staysInFolder),
          if (file.eaten.isNotEmpty) AppNote(texts.eatenGoesToDays),
          if (file.pots.isNotEmpty || file.removedPots.isNotEmpty)
            AppNote(texts.potsAreJoined),
        ],
      ],
    );
  }

  Widget _donePage(AppTexts texts, DataFile file, AddedData result) {
    final hasNew = result.added.isAny || result.filledPots > 0;
    final hasKept =
        result.keptWeights > 0 ||
        result.keptProducts > 0 ||
        result.keptEaten > 0 ||
        result.removed > 0;
    return _Statement(
      title: texts.fromFile,
      icon: AppIcons.check,
      heading: hasNew
          ? texts.done
          : hasKept
          ? texts.nothingAdded
          : texts.nothingNew,
      lines: [
        if (result.added.isAny) texts.addedNew(texts.dataCounts(result.added)),
        if ((hasNew || hasKept) && result.known.isAny)
          texts.addedKnown(texts.dataCounts(result.known)),
        if (file.folders.isNotEmpty && result.known.recipes > 0)
          texts.staysInFolder,
        if (result.keptWeights > 0) texts.keptWeights,
        if (result.keptProducts > 0) texts.keptPackages,
        if (result.filledPots > 0) texts.potsFilled,
        if (result.keptEaten > 0) texts.keptEaten,
        if (result.removed > 0) texts.removedStays,
        if (!hasNew && !hasKept) texts.nothingNewText,
      ],
      note: result.hasNumbered ? texts.addedNumbered : null,
      foot: [
        if (file.recipes.isEmpty && file.folders.isEmpty)
          AppButton(texts.ok, onTap: () => closeToFirst(context))
        else
          AppButton(texts.showRecipes, onTap: widget.pages.onShowRecipes),
      ],
    );
  }

  Widget _problemPage(AppTexts texts, FileProblem? problem) {
    final (heading, text) = switch (problem) {
      FileProblem.newerApp => (texts.newerFileTitle, texts.newerFileText),
      null => (texts.fileNotOpened, texts.fileNotOpenedText),
      _ => (texts.badFileTitle, texts.badFileText),
    };
    return _Statement(
      title: texts.fromFile,
      icon: problem == FileProblem.newerApp ? AppIcons.info : AppIcons.warning,
      isWarning: problem != FileProblem.newerApp,
      heading: heading,
      lines: [text],
      note: texts.nothingChanged,
      foot: [
        if (problem == null) AppButton(texts.tryAgain, onTap: _readAgain),
        AppButton(
          texts.ok,
          kind: problem == null ? ButtonKind.secondary : ButtonKind.primary,
          onTap: goBack,
        ),
      ],
    );
  }
}

/// A page that says how it went. It takes the place of the one before, so the
/// screen reader is told by the heading.
class _Statement extends StatelessWidget {
  const _Statement({
    required this.title,
    required this.icon,
    this.isWarning = false,
    required this.heading,
    required this.lines,
    this.note,
    required this.foot,
  });

  final String title;
  final AppIcons icon;
  final bool isWarning;
  final String heading;
  final List<String> lines;
  final String? note;
  final List<Widget> foot;

  @override
  Widget build(BuildContext context) => AppPage(
    title: title,
    isCentered: true,
    foot: foot,
    children: [
      AppIcon(
        icon,
        size: AppSizes.bigIcon,
        color: isWarning ? context.colors.warning : context.colors.accent,
      ),
      Semantics(
        liveRegion: true,
        child: AppHeading(heading, style: AppTextStyle.title),
      ),
      for (final line in lines) AppText(line, AppTextStyle.lead),
      if (note case final note?)
        AppText(note, AppTextStyle.body, color: context.colors.muted),
    ],
  );
}

extension AnyData on DataCounts {
  bool get isAny =>
      recipes > 0 ||
      folders > 0 ||
      foods > 0 ||
      products > 0 ||
      weights > 0 ||
      pots > 0 ||
      eaten > 0;
}

extension DataCountsInWords on AppTexts {
  /// Such as "22 recipes and 4 own foods", or "22 recipes, 4 own foods and
  /// 1 own weight". What there is none of is left out; there has to be something.
  String dataCounts(DataCounts counts) {
    final all = [
      if (counts.recipes > 0) recipeCount(counts.recipes),
      if (counts.folders > 0) folderCount(counts.folders),
      if (counts.foods > 0) ownFoodCount(counts.foods),
      if (counts.products > 0) scannedCount(counts.products),
      if (counts.weights > 0) ownWeightCount(counts.weights),
      if (counts.pots > 0) potCount(counts.pots),
      if (counts.eaten > 0) entryCount(counts.eaten),
    ];
    final last = all.removeLast();
    return all.isEmpty ? last : bothOf(all.join(', '), last);
  }
}
