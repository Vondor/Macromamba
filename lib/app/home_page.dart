// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/food_catalogue.dart';
import '../l10n/generated/app_texts.dart';
import '../platform/user_files.dart';
import '../screens/cook_page.dart';
import '../screens/data_file_pages.dart';
import '../screens/day_page.dart';
import '../screens/eating_pages.dart';
import '../screens/meal_pages.dart';
import '../screens/more_page.dart';
import '../screens/receive_page.dart';
import '../screens/recipes_page.dart';
import '../screens/saving.dart';
import '../screens/scan_pages.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_tabs.dart';
import '../widgets/navigation.dart';
import 'data_moving.dart';
import 'settings.dart';
import 'start_tab.dart';

/// The tabs. A page opened from one of them covers them.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.settings,
    required this.store,
    required this.openFoods,
    this.openScan = ScanPages.new,
    this.now = DateTime.now,
  });

  final AppSettings settings;
  final AppDatabase store;
  final OpenFoods openFoods;
  final OpenScan openScan;

  /// The phone's clock, which a test sets by hand.
  final DateTime Function() now;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const _cook = 0;
  static const _recipes = 1;
  static const _day = 2;
  static const _more = 3;

  /// Where the app began. Another choice in the settings counts from the next
  /// start, so that the way back doesn't change on the way.
  late final int _start = switch (widget.settings.startTab) {
    StartTab.cook => _cook,
    StartTab.recipes => _recipes,
    StartTab.day => _day,
  };
  late int _selected = _start;
  late final _pages = MealPages(
    store: widget.store,
    openFoods: widget.openFoods,
    openScan: widget.openScan,
    now: widget.now,
  );
  late final _dataFiles = DataFilePages(
    meals: _pages,
    moving: DataMoving(widget.store),
    onShowRecipes: _showRecipes,
  );
  late final _received = ReceivePages(
    meals: _pages,
    onShowRecipes: _showRecipes,
    onShowFolder: (id) {
      _showRecipes();
      _pages.openFolder(context, id);
    },
  );
  var _isOpening = false;

  void _showRecipes() {
    _select(_recipes);
    closeToFirst(context);
  }

  @override
  void initState() {
    super.initState();
    // So that the way back leads to where the meal or the recipe is.
    _pages
      ..onBegun = (() => _select(_cook))
      ..onSaved = (() => _select(_recipes))
      ..onTargetSet = () {
        unawaited(_pages.day.openToday());
        _select(_day);
      };
    unawaited(_goOnWithFile().whenComplete(_showOpened));
    whenFileOpened(() => unawaited(_showOpened()));
  }

  /// The files that other apps have handed over, each above the one before, and
  /// above whatever is open: nothing there is closed or lost.
  Future<void> _showOpened() async {
    if (_isOpening) return;
    _isOpening = true;
    try {
      while (mounted) {
        if (Saving.isAnySaving) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          continue;
        }
        final file = await takeOpened();
        if (file == null || !mounted) return;
        _received.open(context, file);
      }
    } on UserFileException {
      // There is none then.
    } finally {
      _isOpening = false;
    }
  }

  /// Android may close the app while somebody picks a file in its window.
  Future<void> _goOnWithFile() async {
    final PickedFile? picked;
    try {
      picked = await takePicked();
    } on UserFileException {
      return;
    }
    if (picked == null || !mounted) return;
    _select(_more);
    _dataFiles.goOn(context, picked);
  }

  void _select(int index) {
    if (!mounted) return;
    setState(() => _selected = index);
  }

  @override
  void dispose() {
    whenFileOpened(null);
    _pages.dispose();
    super.dispose();
  }

  /// The tab My day always leads to today: that is what most people want there.
  void _onTab(int index) {
    if (index == _day && (!_pages.day.isToday || _pages.day.isFromWeeks)) {
      unawaited(_pages.day.openToday());
    }
    _select(index);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _pages.day,
    builder: (context, _) => _home(
      AppTexts.of(context),
      hasEarlierDay:
          _selected == _day && (!_pages.day.isToday || _pages.day.isFromWeeks),
    ),
  );

  Widget _home(AppTexts texts, {required bool hasEarlierDay}) {
    return PopScope(
      // Going back leads to where the app began, and from there out of the app.
      canPop: _selected == _start && !hasEarlierDay,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selected == _day && _pages.day.isFromWeeks) {
          // The weeks open with the one of that day.
          unawaited(_pages.day.open(_pages.day.date));
          return _pages.openWeeks(context);
        }
        // From an earlier day to today, and only then to another tab.
        if (hasEarlierDay) return unawaited(_pages.day.openToday());
        _select(_start);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selected,
          children: [
            CookPage(
              store: widget.store,
              openFoods: widget.openFoods,
              pages: _pages,
            ),
            RecipesPage(pages: _pages),
            DayPage(pages: _pages, isShown: _selected == _day),
            MorePage(
              settings: widget.settings,
              pots: _pages.pots,
              onOpenPots: _pages.openPots,
              targets: _pages.targets,
              onOpenTarget: _pages.openTarget,
              ownFoods: _pages.ownFoods,
              dataFiles: _dataFiles,
              onOpenBin: _pages.openBin,
            ),
          ],
        ),
        bottomNavigationBar: AppTabs(
          tabs: [
            (AppIcons.pot, texts.tabCook),
            (AppIcons.book, texts.tabRecipes),
            (AppIcons.day, texts.tabDay),
            (AppIcons.menu, texts.tabMore),
          ],
          selected: _selected,
          onSelected: _onTab,
        ),
      ),
    );
  }
}
