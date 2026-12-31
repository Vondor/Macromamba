// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/built_version.dart';
import '../data/food.dart';
import '../data/open_food_facts.dart';
import '../data/own_food_store.dart';
import '../data/product_store.dart';
import '../domain/barcode.dart';
import '../platform/barcode_camera.dart';
import '../platform/phone_settings.dart';
import '../widgets/navigation.dart';
import 'lookup_page.dart';
import 'own_food_pages.dart';
import 'per_question_page.dart';
import 'scan_page.dart';

typedef OpenScan = ScanPages Function(OwnFoodPages ownFoods);

/// Opens the pages that make a food out of a package, for whatever page needs
/// one: a meal or the day.
final class ScanPages {
  ScanPages(
    this.ownFoods, {
    this.camera = phoneCamera,
    OpenFoodFacts? list,
    this.openSettings = openPhoneSettings,
  }) : list = list ?? OpenFoodFacts(version: builtVersion);

  final OwnFoodPages ownFoods;
  final BarcodeCamera camera;

  /// One for the whole app, as it counts how often it was asked.
  final OpenFoodFacts list;
  final Future<bool> Function() openSettings;

  /// Opens the page with the camera. When there is a food that the user has
  /// confirmed or typed in, all pages above [from] are closed and [onFood] gets
  /// it together with [from], to go on from there. [onSearch] leads from there
  /// to a search; if [from] is one, it has nothing to do. [onJustNumber] leads
  /// from there to a number of calories, for the day: without it nothing offers
  /// one.
  void open(
    BuildContext from, {
    required void Function(BuildContext from, Food food) onFood,
    void Function(BuildContext from)? onSearch,
    void Function(BuildContext from)? onJustNumber,
  }) => openPage(
    from,
    ScanPage(Scanning._(this, from, onFood, onSearch, onJustNumber)),
  );
}

/// One time that somebody looks for the food of a package.
final class Scanning {
  Scanning._(
    this.pages,
    this._from,
    this._onFood,
    this._onSearch,
    this._onJustNumber,
  ) : _start = ModalRoute.of(_from);

  final ScanPages pages;
  final BuildContext _from;
  final Route<void>? _start;
  final void Function(BuildContext from, Food food) _onFood;
  final void Function(BuildContext from)? _onSearch;
  final void Function(BuildContext from)? _onJustNumber;

  void _close(BuildContext page) =>
      Navigator.of(page).popUntil((route) => route == _start || route.isFirst);

  /// Each of these gets the context of the page in front.
  void finish(BuildContext page, Food food) {
    _close(page);
    if (_from.mounted) _onFood(_from, food);
  }

  void search(BuildContext page) {
    _close(page);
    if (_from.mounted) _onSearch?.call(_from);
  }

  /// Whether a number of calories is enough where the food is needed.
  bool get takesJustNumber => _onJustNumber != null;

  void justNumber(BuildContext page) {
    _close(page);
    if (_from.mounted) _onJustNumber?.call(_from);
  }

  /// What the user has already needs no internet and no second yes.
  void _go(
    BuildContext page,
    String barcode,
    void Function(Widget next) open,
    bool isTyped,
  ) {
    final known = pages.ownFoods.foods.withBarcode(barcode);
    if (known != null && known.isPer100Millilitres == null) {
      return open(
        PerQuestionPage(
          this,
          food: known,
          name: switch (known) {
            Product(:final name) || OwnFood(:final name) => name,
            _ => barcode,
          },
        ),
      );
    }
    if (known != null) return finish(page, known);
    open(LookupPage(this, barcode: barcode, isTyped: isTyped));
  }

  /// The page with the camera makes room: on the way back it would read the
  /// same package again at once. False if that was no barcode of a product.
  bool onScanned(BuildContext page, String digits) {
    final read = TypedBarcode.read(digits);
    if (read is! RightBarcode) return false;
    _go(page, read.barcode, (next) => replacePage(page, next), false);
    return true;
  }

  /// The page with the typed number stays, to correct it.
  void onTyped(BuildContext page, RightBarcode typed) =>
      _go(page, typed.barcode, (next) => openPage(page, next), true);

  void scanAgain(BuildContext page) => replacePage(page, ScanPage(this));
}
