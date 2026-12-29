// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../data/app_database.dart';
import '../data/food_catalogue.dart';
import '../l10n/generated/app_texts.dart';
import '../screens/cook_page.dart';
import '../screens/more_page.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_tabs.dart';
import 'settings.dart';

/// The tabs. Steps M3.3 and M5.2 of docs/BUILD_PLAN.md add Recipes and My day
/// between the two; until then nothing leads to a page that is not there. A page
/// opened from one of them covers the tabs.
class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.settings,
    required this.store,
    required this.openFoods,
  });

  final AppSettings settings;
  final AppDatabase store;
  final OpenFoods openFoods;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  var _selected = 0;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return PopScope(
      // Going back leads to the first tab, and from there out of the app.
      canPop: _selected == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _selected = 0);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _selected,
          children: [
            CookPage(store: widget.store, openFoods: widget.openFoods),
            MorePage(settings: widget.settings),
          ],
        ),
        bottomNavigationBar: AppTabs(
          tabs: [(AppIcons.pot, texts.tabCook), (AppIcons.menu, texts.tabMore)],
          selected: _selected,
          onSelected: (index) => setState(() => _selected = index),
        ),
      ),
    );
  }
}
