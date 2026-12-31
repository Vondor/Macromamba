// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/day_store.dart';
import '../data/food.dart';
import '../data/food_catalogue.dart';
import '../domain/calendar.dart';
import '../l10n/generated/app_texts.dart';
import '../l10n/numbers.dart';
import '../widgets/navigation.dart';
import 'add_eaten_page.dart';
import 'amount_page.dart';
import 'eaten_at.dart';
import 'eaten_page.dart';
import 'meal_pages.dart';
import 'month_page.dart';
import 'search_page.dart';
import 'weeks_page.dart';

/// Opens the pages from "What did you eat?" to the entry of the day, each from
/// the one before it. All of them end on the day.
extension EatingPages on MealPages {
  /// The weeks, with the one of the open day in front.
  void openWeeks(BuildContext from) =>
      unawaited(openPage(from, WeeksPage(pages: this)));

  /// Any day at all.
  void openMonth(BuildContext from) =>
      unawaited(openPage(from, MonthPage(pages: this)));

  /// Which day something is added to, below the title of the page that asks for
  /// it. Null for today, which needs no word.
  String? earlierDay(AppTexts texts) => day.isToday
      ? null
      : texts.dayNameAndDate(dateOf(day.date), today: dateOf(day.today));

  void openAddEaten(BuildContext from) =>
      unawaited(openPage(from, AddEatenPage(pages: this)));

  void openEatenBefore(BuildContext from) =>
      unawaited(openPage(from, EatenBeforePage(pages: this)));

  void openPickRecipe(BuildContext from) =>
      unawaited(openPage(from, PickRecipePage(pages: this)));

  /// A single food, from the search on.
  void openEatFood(BuildContext from) {
    final opening = openFoods(Localizations.localeOf(from).languageCode);
    if (opening is Future<FoodCatalogue>) opening.ignore();
    unawaited(
      openPage(
        from,
        SearchPage(
          openFoods: openFoods,
          ownFoods: ownFoods,
          oftenUsed: oftenEatenOf(opening is FoodCatalogue ? opening : null),
          onPick: openEatAmount,
          onScan: (from) => scan.open(
            from,
            onFood: openEatAmount,
            onJustNumber: openJustNumber,
          ),
          onJustNumber: (from, name) => openJustNumber(from, name: name),
        ),
      ),
    );
  }

  /// Something from a package, scanned right after it was eaten. A product that
  /// is known goes straight to its amount.
  void openEatPackage(BuildContext from) => scan.open(
    from,
    onFood: openEatAmount,
    onSearch: openEatFood,
    onJustNumber: openJustNumber,
  );

  void openEatAmount(BuildContext from, Food food) {
    final at = EatenAt(day.now, day.timeFor());
    final last = eating.lastOf(food.source, food.key);
    unawaited(
      openPage(
        from,
        AmountPage(
          food: food,
          openFoods: openFoods,
          ownFoods: ownFoods,
          at: at,
          last: switch (last) {
            Eaten(:final grams?, :final entered) => (
              grams: grams,
              entered: entered,
            ),
            _ => null,
          },
          onPut: (it, {entered}) => eating.add(
            Eaten.food(
              source: it.foodSource,
              key: it.foodKey,
              name: it.foodName,
              per100Grams: it.per100Grams,
              grams: it.grams,
              entered: entered,
            ),
            at: at.value,
          ),
          onDone: closeToFirst,
        ),
      ),
    );
  }

  void openJustNumber(BuildContext from, {String name = ''}) =>
      unawaited(openPage(from, EatenPage.number(pages: this, name: name)));

  /// [eaten] in another amount or at another time.
  void openEaten(BuildContext from, Eaten eaten) =>
      unawaited(openPage(from, EatenPage.add(pages: this, eaten: eaten)));

  void openEntry(BuildContext from, DayEntry entry) =>
      unawaited(openPage(from, EatenPage.change(pages: this, entry: entry)));
}
