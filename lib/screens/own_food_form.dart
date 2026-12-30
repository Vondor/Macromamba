// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/own_foods.dart';
import '../app/theme.dart';
import '../data/food.dart';
import '../data/own_food_store.dart';
import '../domain/label_check.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_field.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/app_text.dart';
import '../widgets/navigation.dart';
import 'own_food_questions.dart';
import 'saving.dart';

/// Types in a food of one's own, or changes one. An empty field is an unknown
/// value, never a 0.
class OwnFoodForm extends StatefulWidget {
  const OwnFoodForm({
    super.key,
    required this.foods,
    this.food,
    this.copyOf,
    this.initialName = '',
    this.initial,
    required this.onSaved,
    this.onDeleted,
  });

  final OwnFoods foods;

  /// The food to change, or null for a new one.
  final OwnFood? food;

  /// What a new one is copied from.
  final Food? copyOf;
  final String initialName;

  /// The values to begin with. Those without a field stay as they are.
  final Nutrients? initial;

  /// Gets the context of this page, which is still open, and what was stored.
  /// That can be a new food although one was to be changed.
  final void Function(BuildContext context, OwnFood food) onSaved;

  /// Gets the context of this page. Without it there is no way to delete.
  final void Function(BuildContext context)? onDeleted;

  @override
  State<OwnFoodForm> createState() => _OwnFoodFormState();
}

/// One of the numbers.
class _Value {
  _Value(this.nutrient, this.initial);

  final Nutrient nutrient;
  final Amount initial;
  final controller = TextEditingController();
  final focus = FocusNode();
  var _initialText = '';

  void show(AppTexts texts) {
    _initialText = switch (initial) {
      // A copied value can have more decimals than any package. It stays exact
      // unless it is touched.
      KnownAmount(:final value) => texts.fieldNumber(
        value < 1 ? value : double.parse(value.toStringAsFixed(2)),
      ),
      _ => '',
    };
    controller.text = _initialText;
  }

  bool get isTouched => controller.text.trim() != _initialText;

  TypedNumber get typed => TypedNumber.read(
    controller.text,
    unit: nutrient.unit == NutrientUnit.kilocalorie ? 'kcal' : 'g',
  );

  /// Null as long as the number can't be read.
  Amount? get amount => !isTouched
      ? initial
      : switch (typed) {
          NothingTyped() => const Amount.unknown(),
          NumberTyped(:final value) => Amount.known(value),
          _ => null,
        };

  /// What an empty field means.
  String hint(AppTexts texts) => switch (initial) {
    TracesAmount() => texts.traces,
    AtLeastAmount(:final value) => texts.atLeast(texts.enteredGrams(value)),
    _ => texts.unknown,
  };

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _OwnFoodFormState extends State<OwnFoodForm> with Saving {
  static const _mainOnes = [
    Nutrient.calories, Nutrient.carbohydrates, //
    Nutrient.fat, Nutrient.protein,
  ];
  static const _moreOnes = [
    Nutrient.sugar, Nutrient.saturatedFat, //
    Nutrient.fibre, Nutrient.salt,
  ];

  late final _initial = widget.initial ?? Nutrients(const {});
  late final _name = TextEditingController(text: widget.initialName);
  final _nameFocus = FocusNode();
  late final _main = [for (final it in _mainOnes) _Value(it, _initial[it])];
  late final _more = [for (final it in _moreOnes) _Value(it, _initial[it])];
  late var _showsMore = _more.any((it) => it.initial is! UnknownAmount);
  var _isFilled = false;

  /// What the user has said is right although it looks wrong.
  Nutrients? _accepted;

  late final _mostLetters = math.max(100, widget.initialName.characters.length);

  Iterable<_Value> get _all => _main.followedBy(_more);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_isFilled) return;
    _isFilled = true;
    for (final it in _all) {
      it.show(AppTexts.of(context));
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    for (final it in _all) {
      it.dispose();
    }
    super.dispose();
  }

  String get _typedName => _name.text.trim();

  bool get _hasOtherNumbers => _all.any((it) => it.isTouched);

  bool get _isTouched =>
      _hasOtherNumbers || _typedName != widget.initialName.trim();

  /// All values, also those that have no field here. Only if all numbers can be
  /// read.
  Nutrients get _values => Nutrients({
    for (final nutrient in _initial.nutrients) nutrient: _initial[nutrient],
    for (final it in _all) it.nutrient: it.amount!,
  });

  /// The number in the field for the calories in kcal, if it looks like kJ.
  double? get _fromKilojoules {
    if (!_main.first.isTouched || _all.any((it) => it.amount == null)) {
      return null;
    }
    for (final doubt in checkLabel(_values)) {
      if (doubt case LooksLikeKilojoules(:final calories)) return calories;
    }
    return null;
  }

  void _convert(double calories) => setState(() {
    _main.first.controller.text = AppTexts.of(context)
        .fieldNumber(calories.roundToDouble());
  });

  void _changed() => setState(() {});

  void _openMore() {
    setState(() => _showsMore = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focusField(_more.first.focus);
    });
  }

  void _save() {
    if (isSaving) return;
    if (_typedName.isEmpty) return focusField(_nameFocus);
    for (final it in _all) {
      if (it.amount == null) return focusField(it.focus);
    }
    final values = _values;
    final isAccepted =
        !_hasOtherNumbers || (_accepted?.isSameAs(values) ?? false);
    final doubts = isAccepted ? const <LabelDoubt>[] : checkLabel(values);
    if (doubts.isEmpty) return unawaited(_store(values));
    openPage(
      context,
      DoubtsPage(
        name: _typedName,
        doubts: doubts,
        values: values,
        onRight: () {
          _accepted = values;
          unawaited(_store(values));
        },
      ),
    );
  }

  Future<void> _store(Nutrients values) async {
    final name = _typedName;
    Future<OwnFood> add() =>
        widget.foods.add(name, values, copyOf: widget.food ?? widget.copyOf);
    final food = widget.food;
    if (food == null) return _finish(add);
    if (name == food.name && values.isSameAs(food.per100Grams)) {
      return widget.onSaved(context, food);
    }
    Future<OwnFood> change() => widget.foods.change(food, name, values);
    final users = await _readUsers(food);
    if (users == null || !mounted) return;
    if (users.recipes.isEmpty && !users.isInOpenMeal) return _finish(change);
    openPage(
      context,
      FoodUsedPage(
        name: food.name,
        users: users,
        onChange: change,
        onNew: add,
        onDone: (saved) => widget.onSaved(context, saved),
      ),
    );
  }

  Future<void> _finish(Future<OwnFood> Function() store) async {
    late final OwnFood saved;
    final isSaved = await save(() async => saved = await store());
    if (isSaved && mounted) widget.onSaved(context, saved);
  }

  /// Null if they could not be read, which the page says then.
  Future<FoodUsers?> _readUsers(OwnFood food) async {
    FoodUsers? users;
    final isRead = await save(
      () async => users = await widget.foods.usersOf(food),
    );
    return isRead ? users : null;
  }

  Future<void> _delete(OwnFood food) async {
    final users = await _readUsers(food);
    if (users == null || !mounted) return;
    openPage(
      context,
      DeleteFoodPage(
        name: food.name,
        users: users,
        onDelete: () => widget.foods.delete(food),
        onDone: () => widget.onDeleted!(context),
      ),
    );
  }

  /// Asks before anything typed is thrown away.
  void _back() {
    if (isSaving) return;
    if (!_isTouched) return closePage(context);
    openPage(context, LeaveFormPage(onLeave: () => closePage(context)));
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !isSaving && !_isTouched,
    onPopInvokedWithResult: (isClosed, _) {
      if (!isClosed) _back();
    },
    child: ListenableBuilder(
      // For the note about a name that is taken.
      listenable: widget.foods,
      builder: (context, _) => _page(context),
    ),
  );

  Widget _page(BuildContext context) {
    final texts = AppTexts.of(context);
    final muted = context.colors.muted;
    final food = widget.food;
    final kilojoules = _fromKilojoules;
    final hasRest = _initial.nutrients.any(
      (it) =>
          !_mainOnes.contains(it) &&
          !_moreOnes.contains(it) &&
          _initial[it] is! UnknownAmount,
    );
    return AppPage(
      title:
          food?.name ??
          (widget.copyOf == null ? texts.addOwnFood : texts.copyAndChange),
      onBack: _back,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        AppButton(
          _typedName.isEmpty
              ? texts.nameMissing
              : _all.any((it) => it.amount == null)
              ? texts.checkNumbers
              : texts.save,
          onTap: _save,
        ),
      ],
      children: [
        AppField(
          texts.foodName,
          controller: _name,
          focus: _nameFocus,
          hasFocusAtFirst: widget.initialName.isEmpty,
          action: TextInputAction.next,
          inputFormatters: [LengthLimitingTextInputFormatter(_mostLetters)],
          onChanged: (_) => _changed(),
          onDone: _main.first.focus.requestFocus,
        ),
        if (_typedName.isNotEmpty &&
            widget.foods.hasName(_typedName, except: food))
          Semantics(liveRegion: true, child: AppNote(texts.nameTaken)),
        AppHeading(
          // An onion has no package.
          widget.copyOf == null
              ? texts.perHundredFromPackage
              : texts.hundredGramsHave,
          style: AppTextStyle.sectionTitle,
        ),
        _pair(texts, _main[0], _main[1]),
        if (kilojoules != null) ...[
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.looksLikeKilojoules,
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
          AppButton(
            texts.convertTo(texts.kilocalories(texts.number(kilojoules))),
            kind: ButtonKind.secondary,
            onTap: () => _convert(kilojoules),
          ),
        ],
        _pair(texts, _main[2], _main[3]),
        AppText(texts.leaveEmpty, AppTextStyle.body, color: muted),
        if (_showsMore) ...[
          _pair(texts, _more[0], _more[1]),
          _pair(texts, _more[2], _more[3]),
        ] else
          AppRow(
            texts.moreFields,
            text: texts.onlyIfYouLike,
            icon: AppIcons.plus,
            hasArrow: false,
            isLast: true,
            onTap: _openMore,
          ),
        if (hasRest) AppText(texts.restStays, AppTextStyle.body, color: muted),
        if (food != null && widget.onDeleted != null)
          AppButton(
            texts.delete,
            kind: ButtonKind.secondary,
            icon: AppIcons.bin,
            isWarning: true,
            onTap: () => unawaited(_delete(food)),
          ),
      ],
    );
  }

  /// Side by side, or one below the other with large text.
  Widget _pair(AppTexts texts, _Value first, _Value second) =>
      context.hasLargeText
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.gap,
          children: [_field(texts, first), _field(texts, second)],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(child: _field(texts, first)),
            Expanded(child: _field(texts, second)),
          ],
        );

  Widget _field(AppTexts texts, _Value value) {
    // The last one in sight saves, as the key on the other pages does.
    final shown = [..._main, if (_showsMore) ..._more];
    final i = shown.indexOf(value);
    final next = i + 1 < shown.length ? shown[i + 1] : null;
    return AppField(
      _label(texts, value.nutrient),
      controller: value.controller,
      focus: value.focus,
      hint: value.hint(texts),
      hasFocusAtFirst: i == 0 && widget.initialName.isNotEmpty && _isNew,
      action: next == null ? TextInputAction.done : TextInputAction.next,
      onDone: next == null ? _save : next.focus.requestFocus,
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [LengthLimitingTextInputFormatter(40)],
      error: value.isTouched ? texts.numberProblem(value.typed) : null,
      onChanged: (_) => _changed(),
    );
  }

  /// Typed in from nothing but a name. Whoever changes something looks first.
  bool get _isNew => widget.initial == null;

  static String _label(AppTexts texts, Nutrient nutrient) => switch (nutrient) {
    Nutrient.calories => texts.caloriesField,
    Nutrient.carbohydrates => texts.gramsField(texts.carbs),
    Nutrient.fat => texts.gramsField(texts.fat),
    Nutrient.protein => texts.gramsField(texts.protein),
    Nutrient.sugar => texts.gramsField(texts.sugar),
    Nutrient.saturatedFat => texts.gramsField(texts.saturatedFat),
    Nutrient.fibre => texts.gramsField(texts.fibre),
    _ => texts.gramsField(texts.salt),
  };
}
