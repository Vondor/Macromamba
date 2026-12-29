// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/app_database.dart';
import '../data/database_file.dart';
import '../data/store_exception.dart';
import '../l10n/generated/app_texts.dart';
import '../screens/store_problem_page.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import 'home_page.dart';
import 'settings.dart';
import 'theme.dart';

typedef OpenStore = Future<AppDatabase> Function({WhenLost whenLost});

/// Opens the user's data, then shows the app, or says why that didn't work.
class StartPage extends StatefulWidget {
  const StartPage({super.key, required this.settings, required this.openStore});

  final AppSettings settings;
  final OpenStore openStore;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  StoreProblem? _problem;
  var _isOpen = false;
  var _hasNoCopy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_open(WhenLost.report));
  }

  Future<void> _open(WhenLost whenLost) async {
    StoreProblem? problem;
    try {
      final store = await widget.openStore(whenLost: whenLost);
      await widget.settings.load(store);
    } catch (error) {
      // Whatever it is, the user gets a page and not an empty screen.
      problem = asStoreException(error).problem;
    }
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _isOpen = problem == null;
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
    if (_isOpen) return HomePage(settings: widget.settings);
    final problem = _problem;
    if (problem == null) return const _OpeningPage();
    return StoreProblemPage(
      problem: problem,
      hasNoCopy: _hasNoCopy,
      onOpen: _openAgain,
    );
  }
}

/// Usually there for a moment only, so it stays empty for the first second.
class _OpeningPage extends StatefulWidget {
  const _OpeningPage();

  @override
  State<_OpeningPage> createState() => _OpeningPageState();
}

class _OpeningPageState extends State<_OpeningPage> {
  late final Timer _timer;
  var _isSlow = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer(
      const Duration(seconds: 1),
      () => setState(() => _isSlow = true),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppPage(
    isCentered: true,
    children: [
      if (_isSlow)
        AppText(
          AppTexts.of(context).openingData,
          AppTextStyle.lead,
          align: TextAlign.center,
        ),
    ],
  );
}
