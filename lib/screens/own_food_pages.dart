// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/own_foods.dart';
import '../data/basic_foods.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/nutrition/amount.dart';
import '../domain/nutrition/nutrient.dart';
import '../domain/nutrition/nutrients.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/food_names.dart';
import '../widgets/navigation.dart';
import 'food_info_page.dart';
import 'my_foods_page.dart';
import 'own_food_form.dart';
import 'unit_weights_page.dart';

/// Opens the pages about the user's own foods, for whatever page leads there.
final class OwnFoodPages {
  const OwnFoodPages(this.foods, {this.openFoods});

  final OwnFoods foods;

  /// For the weights of a food that is a copy of a basic one.
  final OpenFoods? openFoods;

  /// The list. With [onPick] a tap picks a food for a meal, otherwise it opens
  /// the food to change or delete it.
  void openList(
    BuildContext from, {
    void Function(BuildContext context, Food food)? onPick,
  }) => openPage(from, MyFoodsPage(pages: this, onPick: onPick));

  /// Asks for a new food called [name], for the package with this [barcode] if
  /// it was scanned. [onSaved] gets it when the form is closed again.
  void openNew(
    BuildContext from, {
    String name = '',
    String? barcode,
    required ValueChanged<OwnFood> onSaved,
  }) => openPage(
    from,
    OwnFoodForm(
      foods: foods,
      initialName: name,
      barcode: barcode,
      onSaved: (form, food) {
        closePage(form);
        onSaved(food);
      },
    ),
  );

  /// Makes an own food out of a [product], with the values as they are on the
  /// package. From then on it takes the product's place.
  void openCorrection(
    BuildContext from,
    Food product,
    String name, {
    required String barcode,
    required ValueChanged<OwnFood> onSaved,
  }) => openPage(
    from,
    OwnFoodForm(
      foods: foods,
      initialName: name,
      initial: product.per100Grams,
      copyOf: product,
      barcode: barcode,
      onSaved: (form, food) {
        closePage(form);
        onSaved(food);
      },
    ),
  );

  /// The page about a [product]. [per100Grams] are the values that count where
  /// it is opened. [onOther] gets the own food if the user corrects it; this
  /// page is closed then.
  void openProduct(
    BuildContext from,
    Food product, {
    required String name,
    required Nutrients per100Grams,
    Widget? weights,
    ValueChanged<OwnFood>? onOther,
  }) {
    final barcode = Product.barcodeOf(product.key);
    openPage(
      from,
      ProductInfoPage(
        name: name,
        per100Grams: per100Grams,
        isPer100Millilitres: foods.isPer100Millilitres(
          product.source,
          product.key,
        ),
        weights: weights,
        onCorrect: (page) {
          void done(OwnFood food) {
            if (!page.mounted) return;
            closePage(page);
            onOther?.call(food);
          }

          // A meal can still have the product after it was corrected.
          if (foods.withBarcode(barcode) case final OwnFood corrected) {
            return openChange(
              page,
              corrected,
              onSaved: (form, food) {
                closePage(form);
                done(food);
              },
            );
          }
          openCorrection(page, product, name, barcode: barcode, onSaved: done);
        },
      ),
    );
  }

  /// Without [onDeleted] the food can't be deleted there.
  void openChange(
    BuildContext from,
    OwnFood food, {
    bool startsAtCalories = false,
    ValueChanged<OwnFood>? onDeleted,
    void Function(BuildContext form, OwnFood food)? onSaved,
  }) => openPage(
    from,
    OwnFoodForm(
      foods: foods,
      food: food,
      initialName: food.name,
      initial: food.per100Grams,
      startsAtCalories: startsAtCalories,
      onWeights: switch (openFoods) {
        final open? => (form) => openWeights(form, open, food, food.name),
        null => null,
      },
      onSaved: onSaved ?? (form, _) => closePage(form),
      onDeleted: onDeleted == null
          ? null
          : (form) {
              closePage(form);
              onDeleted(food);
            },
    ),
  );

  /// Leads back to an own food that was saved without calories, or null if
  /// [food] is none. As with [infoAction], [onOther] gets a new food if the
  /// user makes one of it.
  Widget? missingCalories(
    BuildContext context, {
    required Food food,
    required bool Function() isSaving,
    required ValueChanged<OwnFood> onOther,
  }) {
    final own = foods.withCode(food.code);
    if (own == null || own.per100Grams[Nutrient.calories] is! UnknownAmount) {
      return null;
    }
    final texts = AppTexts.of(context);
    return AppRow(
      texts.noCaloriesYet(own.name),
      text: texts.typeThemIn,
      icon: AppIcons.edit,
      isLast: true,
      onTap: () {
        if (isSaving()) return;
        openChange(
          context,
          own,
          startsAtCalories: true,
          onSaved: (form, saved) {
            closePage(form);
            if (saved.id != own.id) onOther(saved);
          },
        );
      },
    );
  }

  /// Asks what one piece or spoon of [food] weighs.
  void openWeights(
    BuildContext from,
    OpenFoods openFoods,
    Food food,
    String name,
  ) => openPage(
    from,
    UnitWeightsPage(foods: foods, openFoods: openFoods, food: food, name: name),
  );

  /// Leads there from a page that knows only grams of [food].
  Widget usePieces(
    BuildContext context,
    FoodCatalogue basic, {
    required Food food,
    required String name,
    required bool Function() isSaving,
  }) => AppButton(
    AppTexts.of(context).usePieces,
    kind: ButtonKind.quiet,
    onTap: () {
      if (!isSaving()) openWeights(context, (_) => basic, food, name);
    },
  );

  /// The i at the top of a page that is about [food]. [per100Grams] are the
  /// values that count there. If the user makes another food out of it, all
  /// pages above that one close and [onOther] gets the new one.
  IconAction infoAction(
    BuildContext context,
    FoodCatalogue basic, {
    required Food food,
    required Nutrients per100Grams,
    required String name,
    required bool Function() isSaving,
    required ValueChanged<OwnFood> onOther,
  }) {
    final page = ModalRoute.of(context);
    void other(BuildContext form, OwnFood made) {
      Navigator.of(form).popUntil((route) => route == page || route.isFirst);
      onOther(made);
    }

    return IconAction(
      AppIcons.info,
      label: AppTexts.of(context).whereFrom,
      onTap: () {
        // A page above this one would keep it from closing once it is stored.
        if (isSaving()) return;
        if (food.source == Product.sourceName) {
          return openProduct(
            context,
            food,
            name: name,
            per100Grams: per100Grams,
            weights: FoodWeights(foods, basic, food, name),
            onOther: onOther,
          );
        }
        openPage(
          context,
          food is BasicFood
              ? FoodInfoPage(
                  name: name,
                  translation: basic.translationOf(food),
                  food: food,
                  per100Grams: per100Grams,
                  weights: FoodWeights(foods, basic, food, name),
                  onCopy: (from) => openPage(
                    from,
                    OwnFoodForm(
                      foods: foods,
                      initialName: AppTexts.of(from).nameOfCopy(name),
                      initial: per100Grams,
                      copyOf: food,
                      onSaved: other,
                    ),
                  ),
                )
              : ListenableBuilder(
                  listenable: foods,
                  builder: (context, _) {
                    final now = foods.withCode(food.code);
                    return OwnFoodInfoPage(
                      name: now?.name ?? name,
                      per100Grams: now?.per100Grams ?? per100Grams,
                      weights: now == null
                          ? null
                          : FoodWeights(foods, basic, now, now.name),
                      origin: now == null ? null : _originOf(basic, now),
                      isPer100Millilitres: now?.isPer100Millilitres,
                      isFromBasicFood: now != null && _comesFromBasic(now),
                      onChange: now == null
                          ? null
                          : (from) => openChange(
                              from,
                              now,
                              onSaved: (form, saved) => saved.id == now.id
                                  ? closePage(form)
                                  : other(form, saved),
                            ),
                    );
                  },
                ),
        );
      },
    );
  }

  Food? _copied(FoodCatalogue basic, OwnFood food) =>
      switch (food.copiedFromSource) {
        null => null,
        'basic' => basic.foods[food.copiedFromKey!],
        final source => foods.withCode(foodCode(source, food.copiedFromKey!)),
      };

  FoodOrigin _originOf(FoodCatalogue basic, OwnFood food) {
    if (food.copiedFromSource == null) return const TypedIn();
    if (food.copiedFromSource == Product.sourceName) return const Corrected();
    final from = _copied(basic, food);
    if (from == null) return const CopiedFrom(null, isChanged: false);
    return CopiedFrom(
      foodName(basic, from),
      isChanged: !from.per100Grams.isSameAs(food.per100Grams),
    );
  }

  /// Also through other copies, as long as they are there: the source of the
  /// values wants to be credited.
  bool _comesFromBasic(OwnFood food) {
    OwnFood? it = food;
    for (var i = 0; it != null && i < 20; i++) {
      if (it.copiedFromSource == null) return false;
      if (it.copiedFromSource == 'basic') return true;
      it = foods.withCode(foodCode(it.copiedFromSource!, it.copiedFromKey!));
    }
    return false;
  }
}
