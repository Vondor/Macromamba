// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/app_database.dart';
import '../data/database_file.dart';
import '../data/food_catalogue.dart';
import '../data/store_exception.dart';
import '../screens/scan_pages.dart';
import '../screens/store_problem_page.dart';
import '../widgets/waiting_page.dart';
import 'home_page.dart';
import 'settings.dart';

typedef OpenStore = Future<AppDatabase> Function({WhenLost whenLost});

/// Opens the user's data, then shows the app, or says why that didn't work.
class StartPage extends StatefulWidget {
  const StartPage({
    super.key,
    required this.settings,
    required this.openStore,
    required this.openFoods,
    this.openScan = ScanPages.new,
    this.now = DateTime.now,
  });

  final AppSettings settings;
  final OpenStore openStore;
  final OpenFoods openFoods;
  final OpenScan openScan;

  /// The phone's clock, which a test sets by hand.
  final DateTime Function() now;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  StoreProblem? _problem;
  AppDatabase? _store;
  var _hasNoCopy = false;
  var _attempts = 0;

  /// The store was asked to replace the user's file, or was open already, which
  /// can bring the file to a new version.
  var _mayHaveChanged = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open(WhenLost.report));
  }

  Future<void> _open(WhenLost whenLost) async {
    _attempts++;
    if (whenLost != WhenLost.report) _mayHaveChanged = true;
    StoreProblem? problem;
    AppDatabase? store;
    try {
      store = await widget.openStore(whenLost: whenLost);
      _mayHaveChanged = true;
      await widget.settings.load(store);
    } catch (error) {
      // Whatever it is, the user gets a page and not an empty screen.
      final exception = asStoreException(error);
      problem = exception.problem;
      // For whoever looks into the log of a phone or of tools/smoke-test.sh.
      debugPrint('The store did not open: $exception');
    }
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _store = problem == null ? store : null;
      _hasNoCopy = whenLost == WhenLost.putCopyBack && _isMissing(problem);
    });
  }

  void _openAgain(WhenLost whenLost) {
    setState(() => _problem = null);
    unawaited(_open(whenLost));
  }

  static bool _isMissing(StoreProblem? problem) =>
      problem == StoreProblem.damaged || problem == StoreProblem.lost;

  @override
  Widget build(BuildContext context) {
    if (_store case final store?) {
      return HomePage(
        settings: widget.settings,
        store: store,
        openFoods: widget.openFoods,
        openScan: widget.openScan,
        now: widget.now,
      );
    }
    final problem = _problem;
    if (problem == null) return const WaitingPage();
    return StoreProblemPage(
      // A new page for each answer, even if no frame was drawn in between.
      // Otherwise it would still ask what the user has just answered.
      key: ValueKey(_attempts),
      problem: problem,
      hasNoCopy: _hasNoCopy,
      mayHaveChanged: _mayHaveChanged,
      onOpen: _openAgain,
    );
  }
}
