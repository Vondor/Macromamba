// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart' show toBeginningOfSentenceCase;

import '../app/theme.dart';
import '../app/unit_weights.dart';
import '../domain/kitchen_unit.dart';
import '../domain/typed_number.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/app_stepper.dart';
import '../widgets/grams_input.dart';

/// What was typed while one unit was chosen. It is still there when the user
/// comes back to that unit.
final class _Draft {
  /// What was typed instead of the number that stood there: how many, or the
  /// grams.
  TypedNumber? count;
  final countText = TypedText();

  /// What was typed for the weight of one.
  TypedNumber? weight;
  final weightText = TypedText();
  var isWeightOpen = false;

  /// Whether the user has gone back to our weight of one.
  var isOurs = false;
}

/// What a page that asks for an amount knows of it: the unit that is chosen and
/// what was typed. [AmountInput] shows it and changes it.
final class AmountEntry {
  /// Begins with [unit], null for grams, or with what is stored: [grams], and
  /// how they were [entered]. With [isGramsFirst] the field for the grams comes
  /// first all the same. As long as nobody types there, the amount stays as it
  /// was entered: only looking at it in grams must not change it.
  AmountEntry({
    KitchenUnit? unit,
    this.grams,
    this.entered,
    this.portions = 1,
    this._origin = WeightOrigin.asPutIn,
    this.isGramsFirst = false,
  }) : _unit = isGramsFirst ? null : entered?.unit ?? unit {
    use(const {}, ours: const {});
  }

  /// Null for a new amount.
  final double? grams;
  final Entered? entered;

  /// In the gym view.
  final bool isGramsFirst;

  /// Of the meal that the amount is for.
  final int portions;

  /// Where the weight of one comes from if it is only in what is stored.
  final WeightOrigin _origin;

  KitchenUnit? _unit;
  final _drafts = <KitchenUnit?, _Draft>{};

  /// Those of the food now.
  Map<KitchenUnit, UnitWeight> _now = const {};

  /// The same, but the stored unit with what the amount was stored with.
  Map<KitchenUnit, UnitWeight> _weights = const {};

  /// What would count without the user's own.
  Map<KitchenUnit, UnitWeight> _ours = const {};

  /// Null for grams, also if the food no longer has the chosen unit.
  KitchenUnit? get unit => _weights.containsKey(_unit) ? _unit : null;

  _Draft get _draft => _drafts[unit] ??= _Draft();

  bool get _isTouched =>
      _draft.count != null || _draft.weight != null || _draft.isOurs;

  /// To be called before anything else, whenever they may have changed. [ours]
  /// are the weights that count without the user's own ones of this food.
  void use(
    Map<KitchenUnit, UnitWeight> weights, {
    required Map<KitchenUnit, UnitWeight> ours,
  }) {
    final stored = _stored;
    final same = weights[stored?.$1];
    _now = weights;
    _ours = ours;
    _weights = {
      for (final unit in KitchenUnit.values)
        if (stored != null && unit == stored.$1)
          unit: same?.grams == stored.$2
              ? same!
              : (
                  grams: stored.$2,
                  origin: _origin,
                  size: sizeOfAny(weights[unit]?.size),
                )
        else
          unit: ?weights[unit],
    };
  }

  /// The stored unit, and what one of it weighed then.
  (KitchenUnit, double)? get _stored => switch ((entered, grams)) {
    (Entered(:final unit, :final count), final grams?) => (
      unit,
      gramsOfOne(count, grams),
    ),
    _ => null,
  };

  bool get _isAsStored => entered?.unit == unit;

  KitchenCount get _firstCount =>
      _isAsStored ? entered?.count ?? KitchenCount.one : KitchenCount.one;

  KitchenCount? get _count => switch (_draft.count) {
    null => _firstCount,
    NumberTyped(:final value) => KitchenCount.of(value),
    _ => null,
  };

  /// Of one of the chosen unit, before anything is typed.
  UnitWeight? get _shownWeight => switch (_draft) {
    _Draft(isOurs: true) => _ours[unit] ?? _weights[unit],
    _ => _weights[unit],
  };

  double? get _weight => switch (_draft.weight) {
    null => _shownWeight?.grams,
    final typed => gramsOf(typed),
  };

  /// The grams of the whole amount, or null as long as they can't go into a
  /// meal.
  double? get wholeGrams {
    final typed = _draft.count;
    if (unit == null) return typed == null ? grams : gramsOf(typed);
    // Untouched it is what is stored, to the last thousandth.
    if (_isAsStored && !_isTouched) return grams;
    return switch ((_count, _weight)) {
      (final count?, final weight?) => switch (gramsOfCount(count, weight)) {
        final all when all > 0 => all,
        _ => null,
      },
      _ => null,
    };
  }

  /// How it was entered. Only if there are [wholeGrams].
  Entered? get enteredNow => switch (unit) {
    null when isGramsFirst && _draft.count == null => entered,
    null => null,
    final unit => Entered(unit, _count!),
  };

  /// Whether it is another amount than the stored one, or the same entered
  /// otherwise.
  bool get isChanged =>
      wholeGrams != null && (wholeGrams != grams || enteredNow != entered);

  /// What the user has typed in for one of the chosen unit, to be used from now
  /// on, or null to go back to ours. Empty if that counts already, whatever the
  /// ingredient was put in with.
  Map<KitchenUnit, double?> get newWeight {
    final typed = _newWeightOf(unit);
    final shown = _shownWeight?.grams;
    // The one from before stands in the field that says so.
    return typed.isEmpty &&
            _draft.isWeightOpen &&
            _draft.weight == null &&
            shown != _now[unit]?.grams
        ? {unit!: shown}
        : typed;
  }

  Map<KitchenUnit, double?> _newWeightOf(KitchenUnit? unit) {
    final now = _now[unit];
    return switch (_drafts[unit]) {
      _ when unit == null => const {},
      _Draft(isOurs: true) when now?.origin == WeightOrigin.own => {unit: null},
      _Draft(:final weight?) => switch (gramsOf(weight)) {
        final grams? when grams != now?.grams => {unit: grams},
        _ => const {},
      },
      _ => const {},
    };
  }

  /// Whether a weight was typed, in whatever unit, that is gone if the page is
  /// left without its button.
  bool get hasNewWeight => _drafts.entries.any(
    (it) =>
        _newWeightOf(it.key).isNotEmpty ||
        switch (it.value.weight) {
          null || NothingTyped() => false,
          final typed => gramsOf(typed) == null,
        },
  );

  /// Our weight of one, if the user's own counts and is another one.
  double? get _wayBack => switch ((_now[unit], _ours[unit])) {
    ((:final grams, origin: WeightOrigin.own, size: _), final ours?)
        when grams != ours.grams && !_draft.isOurs =>
      ours.grams,
    _ => null,
  };

  /// The number that was typed for the pieces or spoons, if it most likely
  /// means grams.
  double? get _meantGrams => switch ((unit, _count, wholeGrams)) {
    (final unit?, final count?, final all?)
        when _draft.count != null && _isMeantAsGrams(unit, count, all) =>
      count.number.toDouble(),
    _ => null,
  };

  bool _isMeantAsGrams(KitchenUnit unit, KitchenCount count, double all) =>
      switch ((entered, grams)) {
        (Entered(count: final before), final gramsBefore?) when _isAsStored =>
          isNewlyMeantAsGrams(
            unit,
            count,
            all,
            before: before,
            gramsBefore: gramsBefore,
            portions: portions,
          ),
        _ => isMeantAsGrams(unit, count, all),
      };

  void _takeAsGrams(String text) {
    _unit = null;
    _draft
      ..count = TypedNumber.read(text)
      ..countText.text = text;
  }

  void _goBackToOurs() {
    _draft
      ..isOurs = true
      ..isWeightOpen = false
      ..weight = null
      ..weightText.text = null;
  }

  void _typeWeight(TypedNumber typed) {
    _draft
      ..isOurs = false
      ..weight = typed;
  }

  /// Where the button leads as long as something is missing.
  FocusNode missingField({
    required FocusNode focus,
    required FocusNode weightFocus,
  }) => switch (_draft.weight) {
    final typed? when gramsOf(typed) == null => weightFocus,
    _ => focus,
  };

  /// What the button says: [ready], or what is missing.
  String button(AppTexts texts, String ready) {
    if (_draft.weight case final typed? when gramsOf(typed) == null) {
      return gramsButton(texts, typed, ready);
    }
    final typed = _draft.count;
    if (unit == null) {
      return typed == null && wholeGrams != null
          ? ready
          : gramsButton(texts, typed ?? const NothingTyped(), ready);
    }
    return switch (typed) {
      _ when wholeGrams != null => ready,
      NothingTyped() => texts.howManyMissing,
      null || NumberTyped() => texts.tooLittle,
      _ => texts.checkNumbers,
    };
  }
}

/// Asks for an amount: in one of the units that the food has, or in grams. A
/// food without any has only the field for the grams.
class AmountInput extends StatelessWidget {
  const AmountInput(
    this.entry, {
    super.key,
    required this.foodName,
    required this.gramsLabel,
    required this.focus,
    required this.weightFocus,
    required this.isHasty,
    this.canChangeWeight = true,
    required this.onChanged,
    required this.onDone,
  });

  final AmountEntry entry;
  final String foodName;

  /// Above the field for the grams.
  final String gramsLabel;

  /// Of the one large number.
  final FocusNode focus;

  /// Of the weight of one, if that is changed.
  final FocusNode weightFocus;

  /// Whether a tap now was most likely meant for the page before.
  final ValueGetter<bool> isHasty;

  /// Not as long as the user's own weights can't be read: one of them would be
  /// written over unseen.
  final bool canChangeWeight;

  /// Rebuilds the page.
  final VoidCallback onChanged;
  final VoidCallback onDone;

  static const _adds = [10.0, 100.0, 500.0];

  void _choose(KitchenUnit? unit) {
    if (isHasty() || unit == entry.unit) return;
    entry._unit = unit;
    focus.unfocus();
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    final units = entry._weights.keys;
    final unit = entry.unit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSizes.gap,
      children: [
        if (units.isNotEmpty)
          Wrap(
            spacing: AppSizes.smallGap,
            runSpacing: AppSizes.smallGap,
            children: [
              if (entry.isGramsFirst) _chip(null, texts.chooseGrams),
              for (final unit in units)
                _chip(unit, texts.counted(KitchenCount.one, unit)),
              if (!entry.isGramsFirst) _chip(null, texts.chooseGrams),
            ],
          ),
        switch (unit) {
          null => GramsInput(
            gramsLabel,
            key: const ValueKey('grams'),
            initialGrams: entry.grams,
            typed: entry._draft.countText,
            focus: focus,
            // Whoever has chosen grams for a new amount wants to type them.
            hasFocusAtFirst: entry.grams == null,
            isIgnoring: isHasty,
            adds: entry.isGramsFirst ? _adds : const [],
            onChanged: _typed,
            onDone: onDone,
          ),
          _ => CountInput(
            texts.headOf(unit),
            key: ValueKey(unit),
            initialCount: entry._firstCount,
            typed: entry._draft.countText,
            focus: focus,
            isIgnoring: isHasty,
            onChanged: _typed,
            onDone: onDone,
          ),
        },
        if (entry._meantGrams case final grams?) ..._question(texts, grams),
        if (unit != null) ..._weightOfOne(texts, unit),
      ],
    );
  }

  void _typed(TypedNumber typed) {
    entry._draft.count = typed;
    onChanged();
  }

  Widget _chip(KitchenUnit? unit, String text) =>
      AppChip(text, isSelected: entry.unit == unit, onTap: () => _choose(unit));

  /// Asks once, and takes the number as it is all the same.
  List<Widget> _question(AppTexts texts, double grams) {
    final meant = texts.enteredGrams(grams);
    return [
      Semantics(
        liveRegion: true,
        child: AppNote(
          texts.meantGrams(
            texts.enteredAmount(entry.wholeGrams!, entry.enteredNow),
            texts.enteredGrams(entry.wholeGrams!),
            meant,
          ),
        ),
      ),
      AppButton(
        texts.takeGrams(meant),
        kind: ButtonKind.link,
        onTap: () {
          if (isHasty()) return;
          entry._takeAsGrams(texts.fieldNumber(grams));
          focus.unfocus();
          onChanged();
        },
      ),
    ];
  }

  List<Widget> _weightOfOne(AppTexts texts, KitchenUnit unit) {
    final weight = entry._shownWeight!;
    final draft = entry._draft;
    final one = texts.counted(KitchenCount.one, unit);
    if (!draft.isWeightOpen || !canChangeWeight) {
      return [
        AppRow(
          texts.oneWeighs(one, texts.enteredGrams(weight.grams)),
          text: texts.aboutWeight(unit, weight),
          changeLabel: canChangeWeight ? texts.change : null,
          isLast: true,
          onTap: !canChangeWeight
              ? null
              : () {
                  if (isHasty()) return;
                  draft.isWeightOpen = true;
                  onChanged();
                  // Also if the number of them has the keyboard at the moment.
                  WidgetsBinding.instance.addPostFrameCallback(
                    (_) => focusField(weightFocus),
                  );
                },
        ),
        if (draft.isOurs) AppNote(texts.weightCounts(foodName)),
      ];
    }
    return [
      GramsInput(
        texts.oneWeighsField(one),
        key: ValueKey((unit, 'weight')),
        initialGrams: weight.grams,
        typed: draft.weightText,
        focus: weightFocus,
        isIgnoring: isHasty,
        most: mostUnitGrams,
        onChanged: (typed) {
          entry._typeWeight(typed);
          onChanged();
        },
        onDone: onDone,
      ),
      if (entry._wayBack case final grams?)
        AppButton(
          texts.backToWeight(texts.enteredGrams(grams)),
          kind: ButtonKind.link,
          onTap: () {
            if (isHasty()) return;
            entry._goBackToOurs();
            onChanged();
          },
        ),
      AppNote(
        [
          // The row that says so has made room for the field.
          ?texts.sizeOf(unit, sizeOfAny(weight.size)),
          texts.weightCounts(foodName),
        ].join('\n'),
      ),
    ];
  }
}

/// The weights of our list count for the amount although the user may have
/// others.
class OwnWeightsUnread extends StatelessWidget {
  const OwnWeightsUnread({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: AppNote(
      AppTexts.of(context).ownWeightsUnread,
      icon: AppIcons.warning,
      isWarning: true,
    ),
  );
}

extension WeightTexts on AppTexts {
  /// What one of a [unit] is, beginning with a capital: "Level, 15 ml" or
  /// "Whole, without peel". Null if its name says it all.
  String? sizeOf(KitchenUnit unit, List<SizeNote> size) => switch (unit) {
    KitchenUnit.teaspoon => levelSpoon('5'),
    KitchenUnit.tablespoon => levelSpoon('15'),
    KitchenUnit.cup => cupHolds('250'),
    _ when size.isEmpty => null,
    _ => toBeginningOfSentenceCase(size.map(_sizeNote).join(', ')),
  };

  String _sizeNote(SizeNote note) => switch (note) {
    SizeNote.whole => sizeWhole,
    SizeNote.stalk => sizeStalk,
    SizeNote.leaf => sizeLeaf,
    SizeNote.scoop => sizeScoop,
    SizeNote.square => sizeSquare,
    SizeNote.forOneBurger => sizeForOneBurger,
    SizeNote.likeFrozen => sizeLikeFrozen,
    SizeNote.eighth => sizeEighth,
    SizeNote.likePita => sizeLikePita(
      // On one line, or "1" stands alone at the end of one.
      counted(KitchenCount.one, KitchenUnit.pack).replaceAll(' ', '\u00a0'),
    ),
    SizeNote.largeLoaf => sizeLargeLoaf,
    SizeNote.noPeel => sizeNoPeel,
    SizeNote.noShell => sizeNoShell,
    SizeNote.noStone => sizeNoStone,
    SizeNote.noBones => sizeNoBones,
    SizeNote.noCob => sizeNoCob,
  };

  /// What one of a [unit] is, and where its weight comes from.
  String aboutWeight(KitchenUnit unit, UnitWeight weight) => [
    ?sizeOf(unit, weight.size),
    switch (weight.origin) {
      WeightOrigin.source => weightFromSource,
      WeightOrigin.estimate => weightEstimate,
      WeightOrigin.own => weightYours,
      WeightOrigin.asPutIn => weightAsPutIn,
      WeightOrigin.asLogged => weightAsLogged,
    },
  ].join('\n');
}
