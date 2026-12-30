// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import '../domain/food_search.dart';
import '../domain/often_used.dart';
import 'asset_text.dart';
import 'basic_foods.dart';
import 'everyday_names.dart';
import 'kitchen_weights.dart';
import 'polish_names.dart';

/// Foods that fit what was typed, the best first. [total] also counts those
/// that are not in [foods]. [ranks] and [isGuess] as in [FoundFoods].
typedef FoundBasicFoods = ({
  List<BasicFood> foods,
  List<int> ranks,
  int total,
  bool isGuess,
});

/// The foods of the app as people of one language know and find them.
final class FoodCatalogue {
  FoodCatalogue._(
    this.language,
    this.foods,
    this._everydayNames,
    this._translations,
    this._search,
    this.kitchenWeights,
  );

  /// [foods] and their [everydayNames] in [language]. [polishNames] are used
  /// only if that is Polish. Only the app's own foods have [_staples].
  static Future<FoodCatalogue> of(
    String language,
    BasicFoods foods,
    EverydayNames everydayNames, {
    PolishNames? polishNames,
    KitchenWeights kitchenWeights = KitchenWeights.none,
  }) async {
    final translations = language == 'pl' ? polishNames : null;
    final search = await FoodSearch.inPieces([
      for (final food in foods.all)
        SearchableFood(
          code: food.code,
          originalName: food.originalName,
          name: food.ownNameIn(language) ?? translations?.of(food.code),
          everydayNames: everydayNames.of(food.code, language),
          isStaple: _staples.contains(food.code),
          hasMisleadingName:
              language == 'en' && _misleadingInEnglish.contains(food.code),
        ),
    ], language: language);
    return FoodCatalogue._(
      language,
      foods,
      everydayNames,
      translations,
      search,
      kitchenWeights,
    );
  }

  /// Such as `pl`.
  final String language;
  final BasicFoods foods;
  final EverydayNames _everydayNames;
  final PolishNames? _translations;
  final FoodSearch _search;

  /// What a piece or a spoon of the [foods] weighs.
  final KitchenWeights kitchenWeights;

  /// What to call [food]: its everyday name, otherwise the name in the food
  /// file or its translation. Without any of these it is the original one.
  String nameOf(BasicFood food) {
    final names = _everydayNames.of(food.code, language);
    if (names.isEmpty) return _fullNameOf(food);
    final name = names.first;
    return name[0].toUpperCase() + name.substring(1);
  }

  /// What the food file or its translation calls [food], or null if that is
  /// [nameOf] already. It belongs wherever a food is chosen, because it says
  /// exactly which one it is.
  String? exactNameOf(BasicFood food) {
    final name = _fullNameOf(food);
    return name.toLowerCase() == nameOf(food).toLowerCase() ? null : name;
  }

  /// The name of [food] in this language that software translated, or null if
  /// it was not translated. Wherever it is shown to choose a food, the original
  /// name stands below it, because a translation can be wrong.
  /// A word that is the same in both languages is no translation.
  String? translationOf(BasicFood food) {
    if (food.ownNameIn(language) != null) return null;
    final name = _translations?.of(food.code);
    return name?.toLowerCase() == food.originalName.toLowerCase() ? null : name;
  }

  String _fullNameOf(BasicFood food) =>
      translationOf(food) ?? food.nameIn(language);

  /// Foods whose names fit [text]. How they are found and in which order they
  /// stand is described in docs/FOOD_DATA.md.
  FoundBasicFoods find(String text, {int limit = 20}) {
    final found = _search.find(text, limit: limit);
    return (
      foods: [for (final code in found.codes) foods[code]!],
      ranks: found.ranks,
      total: found.total,
      isGuess: found.isGuess,
    );
  }
}

/// Opens the foods for a language. If they are open already, they are there at
/// once. Fails if they can't be loaded.
typedef OpenFoods = FutureOr<FoodCatalogue> Function(String language);

(String, FutureOr<FoodCatalogue>)? _opened;

/// The [OpenFoods] of the app. All callers get the same catalogue until one
/// asks for another language; after a failure the next call tries again.
FutureOr<FoodCatalogue> openFoodCatalogue(String language) {
  if (_opened case (final opened, final catalogue) when opened == language) {
    return catalogue;
  }
  final opening = _open(language);
  final mine = _opened = (language, opening);
  opening.then<void>(
    (catalogue) {
      if (_opened == mine) _opened = (language, catalogue);
    },
    onError: (_) {
      if (_opened == mine) _opened = null;
    },
  );
  return opening;
}

Future<FoodCatalogue> _open(String language) async {
  final foods = await openBasicFoods();
  final names = EverydayNames.parse(
    await assetText('assets/foods/everyday-names.tsv'),
  );
  return FoodCatalogue.of(
    language,
    foods,
    names,
    polishNames: language == 'pl'
        ? PolishNames.parse(await assetText('assets/foods/polish-names.tsv'))
        : null,
    kitchenWeights: KitchenWeights.parse(
      await assetText('assets/foods/kitchen-weights.tsv'),
    ),
  );
}

/// What most people mean if the few letters typed so far fit several foods:
/// "chic" is chicken rather than chicory. Our own choice.
const _staples = {
  ...starterFoods,
  // Flour, sugar, salt, oats, milk, cream, chicken, carrot, tomato, garlic,
  // tuna, beans, chickpeas and lentils, which most buy in a tin.
  'C214100', 'S111000', 'R111000', 'C133000', 'M111300', 'M173800', //
  'V414100', 'V4A6100', 'G620100', 'G561100', 'G490100',
  'T121902', 'H742902', 'H740902', 'H720902', 'H730902',
};

/// The food file calls pure back fat "Pork bacon (loin)", which is not what
/// anybody means by bacon: it has more than twice the calories.
const _misleadingInEnglish = {'W411000', 'W412000'};
