// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../app/eating.dart';
import '../app/gym_view.dart';
import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../data/day_store.dart';
import '../data/food.dart';
import '../data/pot_store.dart';
import '../domain/kitchen_unit.dart';
import '../domain/nutrition/meal.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/pot.dart';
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
import '../widgets/calories_number.dart';
import '../widgets/grams_input.dart';
import '../widgets/navigation.dart';
import 'amount_entry.dart';
import 'eaten_at.dart';
import 'eating_pages.dart';
import 'finished_page.dart';
import 'foods_gate.dart';
import 'meal_pages.dart';
import 'own_food_questions.dart';
import 'pot_page.dart';
import 'saving.dart';

/// Asks how much of something was eaten, and when: before it comes to the day,
/// or to correct an entry. What it asks for depends on what it was: portions or
/// a weighed plate of a dish, an amount of a food, or just a number.
class EatenPage extends StatefulWidget {
  /// For something new, beginning with the amount of [eaten].
  const EatenPage.add({
    super.key,
    required this.pages,
    required Eaten this.eaten,
  }) : entry = null,
       _name = '';

  const EatenPage.change({
    super.key,
    required this.pages,
    required DayEntry this.entry,
  }) : eaten = null,
       _name = '';

  /// A number of calories that somebody guesses. [name] is what they have typed
  /// already.
  const EatenPage.number({super.key, required this.pages, this._name = ''})
    : entry = null,
      eaten = null;

  final MealPages pages;

  /// Null for a new number.
  final Eaten? eaten;
  final DayEntry? entry;
  final String _name;

  @override
  State<EatenPage> createState() => _EatenPageState();
}

class _EatenPageState extends State<EatenPage> with Saving {
  /// What most plates and pots are eaten in.
  static final _portionChips = [
    KitchenCount.half,
    KitchenCount.one,
    KitchenCount.of(1.5)!,
    const KitchenCount.whole(2),
  ];

  /// A snack, a meal, a large one and a feast: our own choice.
  static const _calorieChips = [400.0, 700.0, 1000.0, 1500.0];

  /// What the page begins with; null for a new number.
  late final Eaten? _first = widget.entry?.eaten ?? widget.eaten;
  late final _at = EatenAt(
    _eating.day.now,
    widget.entry?.at ?? _eating.day.timeFor(_first?.lastTime),
  );

  final _focus = FocusNode();
  final _otherFocus = FocusNode();

  /// Goes up when something else than typing changes a field.
  var _version = 0;

  /// What was typed, each null as long as nobody has.
  TypedNumber? _portions, _plate, _pot, _calories;
  final _portionsText = TypedText();
  final _plateText = TypedText();
  final _caloriesText = TypedText();

  late var _isWeighed = _isDish && !_first!.isInPortions;

  /// The portions or the plate of a dish: what the page began with, or what was
  /// typed before the other of the two was chosen.
  late Eaten? _dish = _first;

  /// Whether the field for the weight of the finished pot is there.
  late var _asksForPot = _first?.wholeGrams == null;

  late final _food = AmountEntry(
    grams: _first?.grams,
    entered: _first?.entered,
    origin: WeightOrigin.asLogged,
    isGramsFirst: GymView.of(context),
    isNew: _isNew,
  );
  late final _name = TextEditingController(text: _first?.name ?? widget._name);

  Eating get _eating => widget.pages.eating;
  bool get _isNew => widget.entry == null;
  bool get _isFood => _first?.kind.isFood ?? false;
  bool get _isNumber => _first == null || _first.kind == DayEntryKind.number;
  bool get _isDish => !_isFood && !_isNumber;

  @override
  void dispose() {
    _focus.dispose();
    _otherFocus.dispose();
    _name.dispose();
    _at.dispose();
    super.dispose();
  }

  bool get _isTyped => _portions != null || _plate != null || _pot != null;

  /// Whether an entry is only looked at in the other way, as plate or portions.
  bool get _isOnlyShown =>
      _isDish && !_isNew && !_isTyped && _isWeighed == _dish!.isInPortions;

  /// The amount of an entry in the other way, so many of [per] for each of the
  /// [whole]. Null if nobody knows it, or if there is nothing yet to change.
  static double? _other(num? amount, num? per, num? whole) =>
      amount == null || per == null || whole == null || whole <= 0
      ? null
      : (amount * per / whole * 1000).round() / 1000;

  KitchenCount get _firstCount {
    final dish = _dish!;
    final portions = dish.isInPortions
        ? dish.amount
        : _isNew
        ? null
        : _other(dish.grams, dish.wholePortions, dish.wholeGrams);
    return KitchenCount.of(portions ?? 1) ?? KitchenCount.one;
  }

  double? get _firstPlate {
    final dish = _dish!;
    return !dish.isInPortions
        ? dish.grams
        : _isNew
        ? null
        : _other(dish.amount, dish.wholeGrams, dish.wholePortions);
  }

  /// Shows the plate instead of the portions, or the other way round. That alone
  /// does not change an entry: with nothing in the field, or with something that
  /// can't be right, the amount is the one before.
  void _showOther() {
    if (!_isNew && _isTyped) {
      _dish = _eaten(AppTexts.of(context)) ?? _dish;
      _portions = _plate = _pot = null;
      _portionsText.forget();
      _plateText.forget();
    }
    _isWeighed = !_isWeighed;
  }

  KitchenCount? get _count => switch (_portions) {
    null => _firstCount,
    NumberTyped(:final value) => KitchenCount.of(value),
    _ => null,
  };

  double? get _plateGrams {
    final plate = switch (_plate) {
      null => _firstPlate,
      final typed => gramsOf(typed),
    };
    final pot = _isTyped ? _potGrams : null;
    return plate == null || pot == null
        ? plate
        : AppTexts.of(context).units.weight.partOf(pot, plate);
  }

  double? get _potGrams => switch (_pot) {
    null => _dish!.wholeGrams,
    final typed => gramsOf(typed),
  };

  double? get _guess => switch (_calories) {
    null => _first?.amount?.toDouble(),
    NumberTyped(:final value) => value,
    _ => null,
  };

  /// Whether the finished dish can't weigh what stands there.
  bool get _isPotWrong => switch (_potGrams) {
    final pot? when _isWeighed => !_wholeCanWeigh(_first!, pot),
    _ => false,
  };

  /// Whether more is on the plate than there was.
  bool get _isPlateWrong => switch ((_plateGrams, _potGrams)) {
    (final plate?, final pot?) when _isWeighed => plate > pot,
    _ => false,
  };

  /// What would be stored, or null as long as something is missing or can't be
  /// right.
  Eaten? _eaten(AppTexts texts) {
    final eaten = _entered(texts);
    return eaten != null && _isOnlyShown ? _dish : eaten;
  }

  /// The same for the button, which also takes the unit, or the plate instead of
  /// the portions, if that is exactly the amount.
  Eaten? _byButton(AppTexts texts) {
    if (_isFood) {
      return switch (_food.wholeGrams) {
        final grams? => _first!.inGrams(grams, entered: _food.enteredByButton),
        null => null,
      };
    }
    final eaten = _entered(texts);
    return eaten != null &&
            _isOnlyShown &&
            !eaten.nutrients.isSameAs(_dish!.nutrients)
        ? _dish
        : eaten;
  }

  Eaten? _entered(AppTexts texts) {
    if (_isNumber) {
      final name = trimmedName(_name.text);
      return switch (_guess) {
        final calories? => Eaten.number(
          hasVisible(name) ? name : texts.unnamedMeal,
          calories,
        ),
        null => null,
      };
    }
    if (_isFood) {
      return switch (_food.wholeGrams) {
        final grams? => _first!.inGrams(grams, entered: _food.enteredNow),
        null => null,
      };
    }
    if (_isWeighed) {
      if (_isPotWrong || _isPlateWrong) return null;
      return switch ((_plateGrams, _potGrams)) {
        (final plate?, final pot?) => _first!.weighed(plate, wholeGrams: pot),
        _ => null,
      };
    }
    return switch (_count) {
      final count? => _first!.inPortions(count.number),
      null => null,
    };
  }

  /// What the button says: [ready], or what is missing.
  String _button(AppTexts texts, String ready) {
    if (_isFood) return _food.button(texts, ready);
    if (_eaten(texts) != null) return ready;
    if (_isNumber) {
      return switch (_calories) {
        null || NothingTyped() => texts.caloriesMissing,
        _ => texts.checkNumbers,
      };
    }
    if (_isPotWrong || _isPlateWrong) return texts.checkNumbers;
    if (_isWeighed) {
      return _potGrams == null
          ? gramsButton(texts, _pot ?? const NothingTyped(), ready)
          : gramsButton(texts, _plate ?? const NothingTyped(), ready);
    }
    return switch (_portions) {
      NothingTyped() => texts.howManyMissing,
      NumberTyped() => texts.tooLittle,
      _ => texts.checkNumbers,
    };
  }

  Future<void> _store() async {
    final texts = AppTexts.of(context);
    final eaten = _byButton(texts);
    if (eaten == null) {
      if (_isWeighed && (_potGrams == null || _isPotWrong)) {
        return _askForPot();
      }
      return focusField(_focus);
    }
    if (_morePortionsThanLeft(eaten) case final pot?) {
      return _askAboutPot(pot, eaten);
    }
    final isStored = await save(() async {
      if (widget.entry case final entry?) {
        if (!eaten.isSameAs(_first!) || _at.value != entry.at) {
          await _eating.change(entry, eaten, _at.value!);
        }
      } else {
        await _eating.add(eaten, at: _at.value);
      }
    });
    if (isStored && mounted) closeToFirst(context);
  }

  /// Shows the field for the weight of the finished pot and goes there.
  void _askForPot() {
    if (_asksForPot) return focusField(_otherFocus);
    _set(() => _asksForPot = true);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => focusField(_otherFocus),
    );
  }

  /// How many portions its pot has less because of the entry. None if somebody
  /// has counted the pot since, and null if it doesn't know the entry.
  Portions? _countedIn(Pot pot) => switch (pot.changes
      .where((it) => it.id == widget.entry?.potChangeId)
      .firstOrNull) {
    final it? => pot.takesOff(it.id) ? it.portions : Portions.none,
    null => null,
  };

  /// The pot of the entry if it does not have so many more portions, as for "I
  /// ate one".
  Pot? _morePortionsThanLeft(Eaten eaten) {
    if (_first?.kind != DayEntryKind.pot || !eaten.isInPortions) return null;
    final pot = widget.pages.pots.withId(_first!.sourceKey ?? '');
    final counted = pot == null ? null : _countedIn(pot);
    if (counted == null) return null;
    final at = _at.value!;
    final takesOff = at == widget.entry!.at
        ? pot!.takesOff(widget.entry!.potChangeId)
        : pot!.wouldTakeOff(at);
    if (!takesOff) return null;
    final now = Portions.of(eaten.amount!);
    return now > counted && now > pot.left + counted ? pot : null;
  }

  /// When its pot was cooked, if that was after the day on which this was eaten.
  /// Only the user knows which of the two is wrong, so it can be stored.
  DateTime? get _cookedLater {
    if (_first?.kind != DayEntryKind.pot) return null;
    final pot = widget.pages.pots.withId(_first!.sourceKey ?? '');
    return switch ((pot?.cookedOn, _at.value)) {
      (final cooked?, final at?) when storedDay(cooked).compareTo(at.day) > 0 =>
        cooked,
      _ => null,
    };
  }

  void _askAboutPot(Pot pot, Eaten eaten) => unawaited(
    openPage(
      context,
      MoreThanLeftPage(
        pot: pot,
        pots: widget.pages.pots,
        kind: PotChangeKind.eaten,
        portions: Portions.of(eaten.amount!),
        counted: _countedIn(pot)!,
        onTake: (portions) => _eating.change(
          widget.entry!,
          eaten.inPortions(portions.number),
          _at.value!,
        ),
      ),
    ),
  );

  bool _isChanged(AppTexts texts) {
    final eaten = _isOnlyShown ? _dish : _eaten(texts);
    return eaten == null ||
        !eaten.isSameAs(_first!) ||
        _at.value != widget.entry!.at;
  }

  /// Whether something would be lost by going back: a correction, or a number
  /// that somebody has thought about. Anything else new is quickly there again.
  bool _hasWork(AppTexts texts) {
    if (!_isNew) return _isChanged(texts);
    if (!_isNumber) return false;
    final hasNumber = switch (_calories) {
      null || NothingTyped() => false,
      _ => _guess == null || _guess != _first?.amount,
    };
    final name = trimmedName(_name.text);
    return hasNumber ||
        (hasVisible(name) && name != trimmedName(_first?.name ?? widget._name));
  }

  /// It is not thrown away without a word.
  void _back() {
    if (isSaving) return;
    if (!_hasWork(AppTexts.of(context))) return goBack();
    openPage(context, LeaveFormPage(onLeave: () => closePage(context)));
  }

  Future<void> _remove() async {
    if (isHasty) return;
    final entry = widget.entry!;
    var isFromPot = false;
    final isDone = await save(() async {
      isFromPot = await _eating.isFromPot(entry);
      if (!isFromPot) await _eating.remove(entry);
    });
    if (!isDone || !mounted) return;
    if (!isFromPot) return closeToFirst(context);
    unawaited(
      openPage(context, RemovePortionPage(entry: entry, eating: _eating)),
    );
  }

  void _set(VoidCallback change) {
    if (isSaving || isHasty) return;
    _focus.unfocus();
    setState(() {
      change();
      _version++;
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _at,
    builder: (context, _) {
      final texts = AppTexts.of(context);
      final canPop = !isSaving && !_hasWork(texts);
      return PopScope(
        canPop: canPop,
        onPopInvokedWithResult: (isClosed, _) {
          if (!isClosed) _back();
        },
        child: _isFood ? _foodPage(texts) : _page(texts),
      );
    },
  );

  /// The units of a food come from the list of foods. One that is gone keeps the
  /// unit it was logged with.
  Widget _foodPage(AppTexts texts) {
    final weights = widget.pages.ownFoods.foods.weights;
    final code = switch (_first!.sourceKey) {
      final key? => foodCode(_first.kind.name, key),
      null => null,
    };
    return FoodsGate(
      openFoods: widget.pages.openFoods,
      title: _first.name,
      onBack: _back,
      builder: (context, foods) => ListenableBuilder(
        listenable: weights,
        builder: (context, _) {
          final units = code == null
              ? const <KitchenUnit, UnitWeight>{}
              : weights.of(foods, code);
          _food.use(units, ours: units, units: texts.units);
          return _page(texts);
        },
      ),
    );
  }

  Widget _page(AppTexts texts) => AppPage(
    title: _first?.name ?? texts.justNumber,
    subtitle: switch (widget.entry) {
      final entry? => dayTimeText(
        texts,
        entry.at,
        today: _eating.day.now().toLocal(),
      ),
      null => widget.pages.earlierDay(texts),
    },
    onBack: _back,
    foot: [
      if (saveProblem case final problem?) NotSavedNote(problem),
      AppButton(
        _button(texts, _isNew ? addButton(texts, _at) : texts.save),
        onTap: () {
          if (!isHasty) unawaited(_store());
        },
      ),
    ],
    children: [
      const SizedBox(height: AppSizes.gap),
      if (_isNumber)
        ..._numberFields(texts)
      else if (_isFood)
        AmountInput(
          _food,
          foodName: _first!.name,
          gramsLabel: null,
          focus: _focus,
          weightFocus: _otherFocus,
          isHasty: () => isHasty || isSaving,
          // Here it is about what was eaten, not about the food.
          canChangeWeight: false,
          onChanged: () => setState(() {}),
          onDone: () => unawaited(_store()),
        )
      else if (_isWeighed)
        ..._plateFields(texts)
      else
        ..._portionFields(texts),
      if (!_isNumber) _caloriesOf(texts),
      if (_isDish) ...[
        if (!_isWeighed)
          _chips([
            for (final it in _portionChips)
              AppChip(
                texts.kitchenCount(it),
                isSelected: _count == it,
                onTap: () => _set(() {
                  _portionsText.write(texts.fieldCount(it));
                  _portions = KitchenCount.read(_portionsText.text!);
                }),
              ),
          ]),
        // A portion from a pot is counted there, so it stays one.
        if (_first!.kind == DayEntryKind.recipe)
          AppButton(
            _isWeighed ? texts.countPortions : texts.weighedInstead,
            kind: ButtonKind.link,
            onTap: () => _set(_showOther),
          ),
      ],
      WhenRow(_at, isSaving: () => isSaving || isHasty),
      if (_cookedLater case final day?)
        Semantics(
          liveRegion: true,
          child: AppNote(
            texts.potLater(
              texts.dayAndMonth(day, today: _eating.day.now().toLocal()),
            ),
          ),
        ),
      if (!_isNew) ...[
        if (_isDish) AppNote(texts.entryStays),
        AppButton(
          texts.removeFromDay,
          kind: ButtonKind.secondary,
          icon: AppIcons.bin,
          isWarning: true,
          onTap: () => unawaited(_remove()),
        ),
      ],
    ],
  );

  Widget _chips(List<Widget> chips) => Wrap(
    alignment: WrapAlignment.center,
    spacing: AppSizes.smallGap,
    runSpacing: AppSizes.smallGap,
    children: chips,
  );

  List<Widget> _portionFields(AppTexts texts) => [
    CountInput(
      texts.portionsName,
      key: ValueKey(('portions', _version)),
      initialCount: _firstCount,
      typed: _portionsText,
      focus: _focus,
      isIgnoring: () => isHasty || isSaving,
      onChanged: (typed) => setState(() => _portions = typed),
      onDone: () => unawaited(_store()),
    ),
  ];

  List<Widget> _plateFields(AppTexts texts) {
    final pot = _dish!.wholeGrams;
    return [
      if (_asksForPot) ...[
        NumberField(
          texts.potWeightField,
          initialValue: pot,
          isWeight: true,
          focus: _otherFocus,
          hasFocusAtFirst: pot == null,
          onChanged: (typed) => setState(() => _pot = typed),
          onDone: () => focusField(_focus),
        ),
        if (_potGrams == null) AppNote(texts.potWeightNeeded),
      ],
      GramsInput(
        texts.onYourPlate,
        key: ValueKey(('plate', _version)),
        initialGrams: _firstPlate,
        typed: _plateText,
        focus: _focus,
        hasFocusAtFirst: !_asksForPot && _firstPlate == null,
        isIgnoring: () => isHasty || isSaving,
        onChanged: (typed) => setState(() => _plate = typed),
        onDone: () => unawaited(_store()),
      ),
    ];
  }

  List<Widget> _numberFields(AppTexts texts) => [
    AppField(
      texts.whatWasIt,
      controller: _name,
      hint: texts.unnamedMeal,
      action: TextInputAction.next,
      inputFormatters: [
        LengthLimitingTextInputFormatter(100),
        FilteringTextInputFormatter.singleLineFormatter,
      ],
      onChanged: (_) => setState(() {}),
      onDone: () => focusField(_focus),
    ),
    CaloriesInput(
      texts.howManyCalories,
      key: ValueKey(('calories', _version)),
      initialCalories: _first?.amount?.toDouble(),
      typed: _caloriesText,
      focus: _focus,
      isIgnoring: () => isHasty || isSaving,
      onChanged: (typed) => setState(() => _calories = typed),
      onDone: () => unawaited(_store()),
    ),
    _chips([
      for (final it in _calorieChips)
        AppChip(
          texts.number(it),
          isSelected: _guess == it,
          onTap: () => _set(() {
            _caloriesText.write(texts.fieldNumber(it));
            _calories = TypedNumber.read(_caloriesText.text!);
          }),
        ),
    ]),
    AppNote(texts.guessIsFine),
  ];

  /// What the amount has, and for a weighed plate what 100 g have.
  Widget _caloriesOf(AppTexts texts) {
    final eaten = _eaten(texts);
    final pot = _potGrams;
    final isGym = GymView.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (eaten != null && isGym)
                GymValues(eaten.nutrients, isCentred: true)
              else if (eaten != null)
                AppText(
                  texts.shownServing(eaten.nutrients, Nutrient.calories),
                  AppTextStyle.smallStepperNumber,
                  align: TextAlign.center,
                ),
              if (_isFood && eaten != null)
                if (_food.inGrams(texts) case final amount?)
                  AppText(
                    amount,
                    AppTextStyle.unit,
                    color: context.colors.muted,
                    align: TextAlign.center,
                  ),
              if (_isWeighed && pot != null && !_isPotWrong)
                AppText(
                  texts.valuesPer100Grams(
                    _first!.whole.scaled(100, pot),
                    isGym: isGym,
                  ),
                  AppTextStyle.note,
                  color: context.colors.muted,
                  align: TextAlign.center,
                ),
            ],
          ),
        ),
        if (_isWeighed && pot != null && !_asksForPot)
          AppRow(
            texts.finishedWeight,
            text: texts.enteredGrams(pot),
            changeLabel: texts.change,
            onTap: () => _set(() => _asksForPot = true),
          ),
        if (_isPotWrong)
          const ImpossibleWeight()
        else if (_isPlateWrong)
          Semantics(
            liveRegion: true,
            child: AppNote(
              texts.plateTooHeavy,
              icon: AppIcons.warning,
              isWarning: true,
            ),
          ),
      ],
    );
  }

  static bool _wholeCanWeigh(Eaten eaten, double grams) =>
      Meal([Ingredient(per100Grams: eaten.whole, grams: 100)]).canWeigh(grams);
}

/// Asks what becomes of the portion of [entry]: it came from a pot, and only the
/// user knows whether it is still in there.
class RemovePortionPage extends StatefulWidget {
  const RemovePortionPage({
    super.key,
    required this.entry,
    required this.eating,
  });

  final DayEntry entry;
  final Eating eating;

  @override
  State<RemovePortionPage> createState() => _RemovePortionPageState();
}

class _RemovePortionPageState extends State<RemovePortionPage> with Saving {
  Future<void> _remove({required bool backInPot}) async {
    if (isHasty) return;
    final isDone = await save(
      () => widget.eating.remove(widget.entry, backInPot: backInPot),
    );
    if (isDone && mounted) closeToFirst(context);
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return stayWhileSaving(
      AppPage(
        title: widget.entry.name,
        onBack: goBack,
        isCentered: true,
        foot: [
          if (saveProblem case final problem?) NotSavedNote(problem),
          AppButton(
            texts.backInPot,
            onTap: () => unawaited(_remove(backInPot: true)),
          ),
          AppButton(
            texts.notBackInPot,
            kind: ButtonKind.secondary,
            onTap: () => unawaited(_remove(backInPot: false)),
          ),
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
          AppHeading(texts.backInPotQuestion),
          AppText(texts.backInPotText, AppTextStyle.lead),
        ],
      ),
    );
  }
}
