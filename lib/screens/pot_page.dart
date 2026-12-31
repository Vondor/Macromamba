// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../app/pots.dart';
import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../data/open_meal.dart';
import '../data/pot_store.dart';
import '../domain/pot.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'delete_page.dart';
import 'foods_gate.dart';
import 'meal_parts.dart';
import 'pots_page.dart';
import 'saving.dart';

/// What was done with a pot, such as "Eaten: 1 portion".
String potChangeText(AppTexts texts, PotChange change) {
  final portions = texts.portions(change.portions.number);
  return switch (change.kind) {
    PotChangeKind.eaten => texts.eatenNote(portions),
    PotChangeKind.given => texts.givenNote(portions),
    PotChangeKind.thrown => texts.thrownNote(portions),
    PotChangeKind.corrected => texts.countedNote(change.counted!.number),
  };
}

/// Everything that can be done with one pot, apart from "I ate one". The rows
/// do it at once and lead back to all pots, where it can be undone.
class PotPage extends StatefulWidget {
  const PotPage({
    super.key,
    required this.id,
    required this.pots,
    required this.openFoods,
    this.onRecipe,
  });

  final String id;
  final Pots pots;
  final OpenFoods openFoods;

  /// Opens the recipe it was cooked from, where the note is. Null if that one is
  /// gone.
  final void Function(BuildContext context)? onRecipe;

  @override
  State<PotPage> createState() => _PotPageState();
}

class _PotPageState extends State<PotPage> with Saving {
  /// More than anybody has.
  static const _most = Portions.whole(mostPortions);

  late final Pot _pot = widget.pots.withId(widget.id)!;
  late var _left = _pot.left;
  late final _controller = TextEditingController();
  final _focus = FocusNode();
  var _isFilled = false;

  /// What the page itself has put into the field.
  var _written = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isFilled) return;
    _isFilled = true;
    _show(_left);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _show(Portions left) {
    final text = _written = AppTexts.of(context)
        .fieldNumber(left.number.toDouble());
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  /// Why the number in the field can't be one, or null.
  String? _wrong(AppTexts texts) {
    final typed = TypedNumber.read(_controller.text, written: _written);
    return switch (typed) {
      AmbiguousNumber() => texts.numberProblem(typed),
      NumberTyped(:final value) when value <= mostPortions => null,
      _ => texts.leftWrong(mostPortions),
    };
  }

  void _onTyped(String text) => setState(() {
    if (TypedNumber.read(text, written: _written) case NumberTyped(:final value)
        when value <= mostPortions) {
      _left = Portions.of(value);
    }
  });

  void _step(Portions to) {
    if (isSaving || isHasty) return;
    setState(() {
      _left = to < Portions.none
          ? Portions.none
          : to > _most
          ? _most
          : to;
      _show(_left);
    });
  }

  /// Whether the field has something else than what is stored.
  bool get _isSet => _left != _pot.left || _wrong(AppTexts.of(context)) != null;

  Future<void> _do(Future<void> Function() change) async {
    if (isSaving || isHasty) return;
    final isDone = await save(change);
    if (!isDone || !mounted) return;
    // The page is still there for a moment.
    beginHasty();
    closeUntil(context, PotsPage.name);
  }

  /// For the rows. Whoever has set a number and not saved it is asked first:
  /// the row would drop it.
  void _doRow(VoidCallback action) {
    if (isSaving || isHasty) return;
    final texts = AppTexts.of(context);
    if (_wrong(texts) != null) return focusField(_focus);
    if (!_isSet) return action();
    _askAboutLeft(
      onDrop: () => setState(() {
        _left = _pot.left;
        _show(_left);
      }),
    );
  }

  void _back() {
    if (isSaving) return;
    if (!_isSet) return closePage(context);
    _askAboutLeft(onDrop: () => closePage(context));
  }

  void _askAboutLeft({required VoidCallback onDrop}) => openPage(
    context,
    LeftNotSavedPage(
      title: _pot.name,
      left: _wrong(AppTexts.of(context)) == null ? _left : null,
      onSave: () => widget.pots.count(_pot, _left),
      onDrop: () {
        if (mounted) onDrop();
      },
    ),
  );

  void _take(PotChangeKind kind, Portions portions) {
    if (portions > _pot.left) {
      openPage(
        context,
        MoreThanLeftPage(
          pot: _pot,
          pots: widget.pots,
          kind: kind,
          portions: portions,
        ),
      );
      return;
    }
    unawaited(_do(() => widget.pots.take(_pot, kind, portions)));
  }

  /// Only what somebody has set becomes a count.
  void _done(AppTexts texts) {
    if (isSaving || isHasty) return;
    if (_wrong(texts) != null) {
      focusField(_focus);
      return;
    }
    if (_left == _pot.left) return closeUntil(context, PotsPage.name);
    unawaited(_do(() => widget.pots.count(_pot, _left)));
  }

  void _delete(AppTexts texts) {
    if (isSaving || isHasty) return;
    final messenger = ScaffoldMessenger.of(context);
    openPage(
      context,
      DeletePage(
        title: _pot.name,
        question: texts.deletePotQuestion,
        note: _pot.changes.any((it) => it.kind == PotChangeKind.eaten)
            ? texts.eatenStays
            : null,
        onDelete: () => widget.pots.delete(_pot),
        onDone: (from) {
          closeUntil(from, PotsPage.name);
          showNotice(messenger, (texts) => texts.recipeDeleted);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    // Still there while the page closes, when it is in the bin already.
    final wrong = _wrong(texts);
    return PopScope(
      canPop: !isSaving && !_isSet,
      onPopInvokedWithResult: (isClosed, _) {
        if (!isClosed) _back();
      },
      child: AppPage(
        title: _pot.name,
        subtitle: _pot.isEmpty
            ? texts.nothingLeft
            : texts.portionsLeft(_pot.left.number),
        onBack: _back,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          // Read out with each step of the buttons, as the field is not. One
          // node, so that the text is part of it.
          MergeSemantics(
            child: Semantics(
              liveRegion: true,
              child: AppButton(
                wrong == null && _isSet
                    ? texts.saveLeft(_left.number)
                    : texts.done,
                onTap: () => _done(texts),
              ),
            ),
          ),
          AppButton(
            texts.deletePot,
            kind: ButtonKind.quiet,
            onTap: () => _delete(texts),
          ),
        ],
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!_pot.isEmpty) ...[
                _row(
                  texts.ateHalf,
                  () => _take(PotChangeKind.eaten, Portions.half),
                ),
                _row(
                  texts.ateTwo,
                  () => _take(PotChangeKind.eaten, Portions.two),
                ),
                _row(
                  texts.someoneAte,
                  () => _take(PotChangeKind.given, Portions.one),
                  text: texts.someoneAteText,
                ),
                _row(
                  texts.throwRest,
                  () => unawaited(_do(() => widget.pots.throwRest(_pot))),
                ),
              ],
              if (_pot.changes.firstOrNull case final last?)
                _row(
                  texts.takeBackLast,
                  () => unawaited(_do(() => widget.pots.undo(_pot, last))),
                  text: [
                    potChangeText(texts, last),
                    '${texts.recentDay(DateTime.parse(last.day), today: DateTime.now())}, '
                        '${last.time}',
                  ].join('\n'),
                ),
              AppRow(
                texts.whatsInPot,
                isLast: widget.onRecipe == null,
                onTap: () => isSaving || isHasty
                    ? null
                    : openPage(
                        context,
                        PotContentsPage(
                          id: _pot.id,
                          pots: widget.pots,
                          openFoods: widget.openFoods,
                        ),
                      ),
              ),
              if (widget.onRecipe case final onRecipe?)
                AppRow(
                  texts.seeRecipe,
                  isLast: true,
                  onTap: () => isSaving || isHasty ? null : onRecipe(context),
                ),
            ],
          ),
          AppStepper.small(
            _pot.isEmpty ? texts.setLeftOnly : texts.setLeft,
            name: texts.leftName,
            value: _controller.text,
            field: StepperField(
              name: texts.leftName,
              controller: _controller,
              focus: _focus,
              style: AppTextStyle.smallStepperNumber,
              hasDecimals: true,
              onChanged: _onTyped,
              onDone: _focus.unfocus,
            ),
            onLess: () => _step(_left.lessBy(_pot.left)),
            onMore: () => _step(_left.moreBy(_pot.left)),
          ),
          if (wrong != null)
            Semantics(
              liveRegion: true,
              child: AppNote(wrong, icon: AppIcons.warning, isWarning: true),
            ),
        ],
      ),
    );
  }

  Widget _row(String title, VoidCallback action, {String? text}) =>
      AppRow(title, text: text, hasArrow: false, onTap: () => _doRow(action));
}

/// Asks what becomes of a number that was set as what is left, but not saved.
class LeftNotSavedPage extends StatefulWidget {
  const LeftNotSavedPage({
    super.key,
    required this.title,
    required this.left,
    required this.onSave,
    required this.onDrop,
  });

  final String title;

  /// Null if what was typed is no such number. It can't be saved then.
  final Portions? left;
  final Future<void> Function() onSave;

  /// Called when this page is closed.
  final VoidCallback onDrop;

  @override
  State<LeftNotSavedPage> createState() => _LeftNotSavedPageState();
}

class _LeftNotSavedPageState extends State<LeftNotSavedPage> with Saving {
  Future<void> _save() async {
    if (isSaving || isHasty) return;
    final isSaved = await save(widget.onSave);
    if (!isSaved || !mounted) return;
    beginHasty();
    closeUntil(context, PotsPage.name);
  }

  void _drop() {
    if (isSaving || isHasty) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    closePage(context);
    widget.onDrop();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final left = widget.left?.number;
    return stayWhileSaving(
      AppPage(
        title: widget.title,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          if (left == null)
            AppButton(texts.goOnTyping, onTap: goBack)
          else
            AppButton(texts.saveLeft(left), onTap: () => unawaited(_save())),
          AppButton(texts.dontSave, kind: ButtonKind.secondary, onTap: _drop),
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
          AppText(
            left == null ? texts.notSavedYetText : texts.countedNote(left),
            AppTextStyle.lead,
          ),
        ],
      ),
    );
  }
}

/// Asks once before more is taken out of a pot than is in it. It may be right:
/// the number of portions was only a guess.
class MoreThanLeftPage extends StatefulWidget {
  const MoreThanLeftPage({
    super.key,
    required this.pot,
    required this.pots,
    required this.kind,
    required this.portions,
    this.counted = Portions.none,
    this.onTake,
  });

  final Pot pot;
  final Pots pots;
  final PotChangeKind kind;
  final Portions portions;

  /// How many of them were taken out before, if that is corrected.
  final Portions counted;

  /// Takes them out instead of [pots], for a page that does more with it.
  final Future<void> Function(Portions portions)? onTake;

  @override
  State<MoreThanLeftPage> createState() => _MoreThanLeftPageState();
}

class _MoreThanLeftPageState extends State<MoreThanLeftPage> with Saving {
  Future<void> _take(Portions portions) async {
    if (isSaving || isHasty) return;
    final isTaken = await save(
      () =>
          widget.onTake?.call(portions) ??
          widget.pots.take(widget.pot, widget.kind, portions),
    );
    if (!isTaken || !mounted) return;
    beginHasty();
    closeUntil(context, PotsPage.name);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final left = widget.pot.left + widget.counted;
    return stayWhileSaving(
      AppPage(
        title: widget.pot.name,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.countAnyway(texts.portions(widget.portions.number)),
            onTap: () => unawaited(_take(widget.portions)),
          ),
          AppButton(
            texts.onlyTheRest(texts.portions(left.number)),
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_take(left)),
          ),
          AppButton(texts.cancel, kind: ButtonKind.quiet, onTap: goBack),
        ],
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: AppIcon(
              AppIcons.pot,
              size: AppSizes.bigIcon,
              color: context.colors.accent,
            ),
          ),
          AppHeading(texts.moreThanLeft),
          AppText(
            widget.counted == Portions.none
                ? texts.portionsLeft(left.number)
                : texts.leftWithEntry(texts.portions(left.number)),
            AppTextStyle.lead,
          ),
        ],
      ),
    );
  }
}

/// What was in the pot and what a portion of it has, only to look at.
class PotContentsPage extends StatefulWidget {
  const PotContentsPage({
    super.key,
    required this.id,
    required this.pots,
    required this.openFoods,
  });

  final String id;
  final Pots pots;
  final OpenFoods openFoods;

  @override
  State<PotContentsPage> createState() => _PotContentsPageState();
}

class _PotContentsPageState extends State<PotContentsPage> {
  OpenMeal? _meal;
  var _isUnread = false;

  @override
  void initState() {
    super.initState();
    unawaited(_read());
  }

  Future<void> _read() async {
    OpenMeal? meal;
    try {
      meal = (await widget.pots.read(widget.id)).meal;
    } catch (_) {
      // The page says so.
    }
    if (!mounted) return;
    setState(() {
      _meal = meal;
      _isUnread = meal == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    void back() => closePage(context);
    return FoodsGate(
      openFoods: widget.openFoods,
      title: texts.whatsInPot,
      onBack: back,
      builder: (context, foods) => AppPage(
        title: texts.whatsInPot,
        onBack: back,
        foot: [
          if (_isUnread)
            AppButton(
              texts.tryAgain,
              kind: ButtonKind.secondary,
              onTap: () => unawaited(_read()),
            ),
        ],
        children: [
          if (_isUnread)
            AppNote(
              texts.recipesUnread,
              icon: AppIcons.warning,
              isWarning: true,
            )
          else if (_meal case final meal?)
            ...mealContents(
              context,
              meal,
              foods,
              onOpen: (page) => openPage(context, page),
            ),
        ],
      ),
    );
  }
}
