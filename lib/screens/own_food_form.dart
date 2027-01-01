// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/own_foods.dart';
import '../app/theme.dart';
import '../data/food.dart';
import '../data/open_food_facts.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/label_check.dart';
import '../domain/label_number.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../domain/recipe_names.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../l10n/weights.dart';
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
    this.barcode,
    this.initialName = '',
    this.initial,
    this.startsAtCalories = false,
    this.onWeights,
    required this.onSaved,
    this.onDeleted,
  });

  final OwnFoods foods;

  /// The food to change, or null for a new one.
  final OwnFood? food;

  /// What a new one is copied from.
  final Food? copyOf;

  /// The number on the package of a new one, so that a scan finds it.
  final String? barcode;
  final String initialName;

  /// The values to begin with. Those without a field stay as they are.
  final Nutrients? initial;

  /// For a food whose calories are asked for.
  final bool startsAtCalories;

  /// Asks what a piece or a spoon of [food] weighs. Gets the context of this
  /// page. A new food has to be stored first.
  final void Function(BuildContext context)? onWeights;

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
  _Value(this.nutrient, this.initial, {required this.isCopied}) {
    focus.addListener(_selectWord);
  }

  final Nutrient nutrient;
  final Amount initial;

  /// Then [initial] can come from a table with more decimals than a package.
  final bool isCopied;
  final controller = TextEditingController();
  final focus = FocusNode();
  var _initialText = '';

  /// Keeps the field in its state when it moves to another row.
  final key = GlobalKey();

  bool get _isEnergy => nutrient.unit == NutrientUnit.kilocalorie;

  void show(AppTexts texts) {
    controller.text = _initialText = switch (initial) {
      KnownAmount(:final value) => texts.fieldNumber(
        isCopied ? _asOnPackage(value) : value,
      ),
      // An empty field would say that nothing is known.
      TracesAmount() => texts.traces,
      AtLeastAmount(:final value) => texts.atLeast(
        _isEnergy
            ? texts.kilocalories(texts.number(value))
            : texts.grams(texts.shortNumber(value)),
      ),
      UnknownAmount() => '',
    };
  }

  /// Only for the eye: the value stays exact as long as nobody touches it.
  static double _asOnPackage(double value) {
    double rounded(int decimals) =>
        double.parse(value.toStringAsFixed(decimals));
    if (value == rounded(2)) return value;
    if (value >= 1) return rounded(1);
    // Never a 0 for what is more.
    return value >= 0.01
        ? rounded(2)
        : double.parse(value.toStringAsPrecision(1));
  }

  /// A word gives way to the first digit.
  void _selectWord() {
    if (!focus.hasFocus || isTouched) return;
    if (initial case TracesAmount() || AtLeastAmount()) {
      controller.selection = TextSelection(
        baseOffset: 0,
        extentOffset: controller.text.length,
      );
    }
  }

  bool get isTouched => controller.text.trim() != _initialText;

  LabelNumber get typed =>
      LabelNumber.read(controller.text, isEnergy: _isEnergy);

  /// Null as long as the number can't be read.
  Amount? get amount => !isTouched
      ? initial
      : switch (typed) {
          UsualNumber(typed: NothingTyped()) => const Amount.unknown(),
          UsualNumber(typed: NumberTyped(:final value)) => Amount.known(value),
          _ => null,
        };

  /// What is wrong with the number. The page itself says what to do about kJ.
  String? problem(AppTexts texts) => !isTouched
      ? null
      : switch (typed) {
          UsualNumber(:final typed) => texts.numberProblem(typed),
          LessThanNumber(:final limit) => texts.lessThanTyped(
            texts.numberToType(limit),
          ),
          KilojoulesTyped() => null,
        };

  void dispose() {
    controller.dispose();
    focus.dispose();
  }
}

class _OwnFoodFormState extends State<OwnFoodForm> with Saving {
  /// In the order in which packages in the EU have them, so that nobody swaps
  /// two numbers. The others stand in between, where they belong.
  static const _order = [
    Nutrient.calories,
    Nutrient.fat,
    Nutrient.saturatedFat,
    Nutrient.carbohydrates,
    Nutrient.sugar,
    Nutrient.fibre,
    Nutrient.protein,
    Nutrient.salt,
  ];
  static const _mainOnes = [
    Nutrient.calories, Nutrient.fat, //
    Nutrient.carbohydrates, Nutrient.protein,
  ];

  late final _initial = widget.initial ?? Nutrients(const {});
  late final _name = TextEditingController(text: widget.initialName);
  final _nameFocus = FocusNode();
  late final _all = [
    for (final it in _order)
      _Value(
        it,
        _initial[it],
        isCopied:
            widget.copyOf != null || widget.food?.copiedFromSource != null,
      ),
  ];
  late var _showsMore =
      widget.foods.showsMoreFields ||
      _all.any(
        (it) =>
            !_mainOnes.contains(it.nutrient) && it.initial is! UnknownAmount,
      );
  var _isFilled = false;

  /// Whether the values are for 100 ml, as far as it is known.
  late final bool? _wasPerMillilitres = switch ((widget.food, widget.copyOf)) {
    (final food?, _) => food.isPer100Millilitres,
    (_, final ListedProduct it) => it.isPer100Millilitres,
    (_, final it?) =>
      widget.foods.isPer100Millilitres(it.source, it.key) ??
          it.isPer100Millilitres,
    // The user looks at the package now and can say it.
    _ => widget.barcode == null ? false : null,
  };
  late var _isPerMillilitres = _wasPerMillilitres;

  /// Not for a copy of a basic food: an onion has no package.
  bool get _hasPackage =>
      (widget.food?.copiedFromSource ?? widget.copyOf?.source) != 'basic';

  /// What the user has said is right although it looks wrong.
  Nutrients? _accepted;

  late final _mostLetters = math.max(100, widget.initialName.characters.length);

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

  String get _typedName => trimmedName(_name.text);

  bool get _hasOtherNumbers => _all.any((it) => it.isTouched);

  bool get _isTouched =>
      _hasOtherNumbers ||
      _isPerMillilitres != _wasPerMillilitres ||
      _typedName != widget.initialName.trim();

  /// All values, also those that have no field here. Only if all numbers can be
  /// read.
  Nutrients get _values => Nutrients({
    for (final nutrient in _initial.nutrients) nutrient: _initial[nutrient],
    for (final it in _all) it.nutrient: it.amount!,
  });

  _Value get _calories => _all.first;

  /// What the calories were converted to. It is not asked about again.
  String? _converted;

  /// Whether nobody needs to ask if the number is in kJ.
  bool get _isSurelyCalories =>
      !_calories.isTouched ||
      _calories.controller.text == _converted ||
      switch (_calories.typed) {
        UsualNumber(:final saysCalories) => saysCalories,
        _ => false,
      };

  /// What the page says about kJ while somebody types: what it would be in
  /// kcal, or only the question.
  ({double? calories})? get _kilojoules {
    if (!_calories.isTouched) return null;
    if (_calories.typed case KilojoulesTyped(:final calories)) {
      return (calories: calories);
    }
    final typed = Nutrients({
      for (final it in _all) it.nutrient: it.amount ?? const Amount.unknown(),
    });
    for (final doubt in checkLabel(
      typed,
      isSurelyCalories: _isSurelyCalories,
    )) {
      if (doubt case LooksLikeKilojoules(:final calories)) {
        return (calories: calories);
      }
      if (doubt is MaybeKilojoules) return (calories: null);
    }
    return null;
  }

  /// Whole ones, but not 0 for a drink that has some.
  static double _rounded(double calories) => calories < 10
      ? double.parse(calories.toStringAsFixed(1))
      : calories.roundToDouble();

  void _convert(double calories) => setState(() {
    _converted = AppTexts.of(context).fieldNumber(_rounded(calories));
    _calories.controller.text = _converted!;
  });

  void _changed() => setState(() {});

  void _openMore() {
    final first = _all.firstWhere((it) => !_mainOnes.contains(it.nutrient));
    // Whoever types in one package after the other wants them each time.
    widget.foods.showsMoreFields = true;
    setState(() => _showsMore = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focusField(first.focus);
    });
  }

  void _save() {
    if (isSaving) return;
    if (!hasVisible(_typedName)) return focusField(_nameFocus);
    for (final it in _all) {
      if (it.amount == null) return focusField(it.focus);
    }
    final values = _values;
    final isAccepted =
        !_hasOtherNumbers || (_accepted?.isSameAs(values) ?? false);
    final doubts = isAccepted
        ? const <LabelDoubt>[]
        : checkLabel(values, isSurelyCalories: _isSurelyCalories);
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
    Future<OwnFood> add([String? otherName]) => widget.foods.add(
      otherName ?? name,
      values,
      copyOf: widget.food ?? widget.copyOf,
      // Beside the product, which keeps its package.
      barcode: otherName == null ? widget.barcode : null,
      isFromPackage: widget.barcode != null,
      isPer100Millilitres: _isPerMillilitres,
    );
    final food = widget.food;
    // A product is corrected like an own food, but its values can't be changed:
    // the new food takes its place.
    final corrected = widget.copyOf?.source == Product.sourceName
        ? widget.copyOf
        : null;
    final before = food ?? corrected;
    if (before == null) return _finish(add);
    final isSame =
        name == widget.initialName && values.isSameAs(before.per100Grams);
    if (food != null && isSame && _isPerMillilitres == _wasPerMillilitres) {
      return widget.onSaved(context, food);
    }
    Future<OwnFood> change() => food != null
        ? widget.foods.change(
            food,
            name,
            values,
            isPer100Millilitres: _isPerMillilitres,
          )
        : widget.foods.add(
            name,
            values,
            copyOf: corrected,
            barcode: widget.barcode,
            takesPlace: true,
            isPer100Millilitres: _isPerMillilitres,
          );
    // Nobody sees a difference in a meal.
    if (isSame) return _finish(change);
    final users = await _readUsers(before);
    if (users == null || !mounted) return;
    if (users.recipes.isEmpty && !users.isInOpenMeal) return _finish(change);
    openPage(
      context,
      FoodUsedPage(
        name: widget.initialName,
        users: users,
        onChange: change,
        onNew: () => add(_nameBeside(widget.initialName)),
        onDone: (saved) => widget.onSaved(context, saved),
      ),
    );
  }

  /// The name of a new food beside the one called [old], which stays. Two with
  /// the same name could not be told apart; whoever typed another one gets that.
  String _nameBeside(String old) {
    var name = _typedName;
    if (plainName(name) != plainName(old)) return name;
    final texts = AppTexts.of(context);
    do {
      name = texts.nameOfCopy(name);
    } while (widget.foods.hasName(name));
    return name;
  }

  Future<void> _finish(Future<OwnFood> Function() store) async {
    late final OwnFood saved;
    final isSaved = await save(() async => saved = await store());
    if (isSaved && mounted) widget.onSaved(context, saved);
  }

  /// Null if they could not be read, which the page says then.
  Future<FoodUsers?> _readUsers(Food food) async {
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
        hasProductBehind: widget.foods.productBehind(food) != null,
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
    final kilojoules = _kilojoules;
    final rows = _rows;
    final hasRest = _initial.nutrients.any(
      (it) => !_order.contains(it) && _initial[it] is! UnknownAmount,
    );
    return AppPage(
      title:
          food?.name ??
          switch (widget.copyOf?.source) {
            null => texts.addOwnFood,
            Product.sourceName => texts.correctIt,
            _ => texts.copyAndChange,
          },
      onBack: _back,
      foot: [
        if (saveProblem case final problem?) NotSavedNote(problem),
        AppButton(
          !hasVisible(_typedName)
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
          onDone: _calories.focus.requestFocus,
        ),
        if (hasVisible(_typedName) &&
            widget.foods.hasName(_typedName, except: food))
          Semantics(liveRegion: true, child: AppNote(texts.nameTaken)),
        AppHeading(_perHundred(texts), style: AppTextStyle.sectionTitle),
        if (_hasPackage) _perChoice(texts),
        _row(texts, rows.first),
        if (kilojoules != null) ...[
          Semantics(
            liveRegion: true,
            child: AppNote(
              kilojoules.calories == null
                  ? texts.maybeKilojoules
                  : texts.looksLikeKilojoules,
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
          if (kilojoules.calories case final calories?)
            AppButton(
              texts.convertTo(
                texts.kilocalories(
                  texts.number(calories, decimals: calories < 10 ? 1 : 0),
                ),
              ),
              kind: ButtonKind.secondary,
              onTap: () => _convert(calories),
            ),
        ],
        for (final row in rows.skip(1)) _row(texts, row),
        AppText(texts.leaveEmpty, AppTextStyle.body, color: muted),
        if (!_showsMore)
          AppRow(
            texts.moreFields,
            text: texts.onlyIfYouLike,
            icon: AppIcons.plus,
            hasArrow: false,
            isLast: true,
            onTap: _openMore,
          ),
        if (widget.onWeights case final onWeights?)
          AppRow(
            texts.unitWeights,
            text: texts.usePieces,
            isLast: true,
            onTap: () {
              if (isSaving || isHasty) return;
              onWeights(context);
            },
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

  String _perHundred(AppTexts texts) => switch (_isPerMillilitres) {
    _ when !_hasPackage => texts.withOunces(texts.hundredGramsHave),
    true => texts.perHundredMillilitresFromPackage,
    false => texts.perHundredFromPackage,
    null => texts.perHundredOfEither,
  };

  /// Only the user can say it: the numbers don't, and nothing is converted.
  Widget _perChoice(AppTexts texts) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 8,
    children: [
      if (_isPerMillilitres == null)
        AppText(texts.whichOnPackage, AppTextStyle.body),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (text, isMillilitres) in [
            (texts.perHundredGramsChoice, false),
            (texts.perHundredMillilitresChoice, true),
          ])
            AppChip(
              text,
              isSelected: _isPerMillilitres == isMillilitres,
              onTap: () {
                if (!isSaving) {
                  setState(() => _isPerMillilitres = isMillilitres);
                }
              },
            ),
        ],
      ),
      if (_isPerMillilitres ?? false)
        AppText(
          texts.millilitresAsGrams,
          AppTextStyle.note,
          color: context.colors.muted,
        ),
    ],
  );

  List<_Value> get _shown => [
    for (final it in _all)
      if (_showsMore || _mainOnes.contains(it.nutrient)) it,
  ];

  /// Read line by line they have the order of the package; what is a part
  /// stands beside its whole.
  List<List<_Value>> get _rows {
    final it = _shown;
    return _showsMore
        ? [
            [it[0]],
            [it[1], it[2]],
            [it[3], it[4]],
            [it[5], it[6]],
            [it[7]],
          ]
        : [
            [it[0], it[1]],
            [it[2], it[3]],
          ];
  }

  /// Side by side, or one below the other with large text.
  Widget _row(AppTexts texts, List<_Value> values) =>
      context.hasLargeText || values.length == 1
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSizes.gap,
          children: [for (final it in values) _field(texts, it)],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            for (final it in values) Expanded(child: _field(texts, it)),
          ],
        );

  Widget _field(AppTexts texts, _Value value) {
    // The last one in sight saves, as the key on the other pages does.
    final shown = _shown;
    final i = shown.indexOf(value);
    final next = i + 1 < shown.length ? shown[i + 1] : null;
    return AppField(
      _label(texts, value.nutrient),
      key: value.key,
      controller: value.controller,
      focus: value.focus,
      hint: texts.unknown,
      hasFocusAtFirst:
          i == 0 &&
          (widget.startsAtCalories || widget.initialName.isNotEmpty && _isNew),
      action: next == null ? TextInputAction.done : TextInputAction.next,
      onDone: next == null ? _save : next.focus.requestFocus,
      keyboard: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [LengthLimitingTextInputFormatter(40)],
      error: value.problem(texts),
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
