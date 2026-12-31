// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/store_exception.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';
import '../widgets/navigation.dart';

/// Says beside a button that what it does could not be stored, and what to do.
class NotSavedNote extends StatelessWidget {
  const NotSavedNote(this.problem, {super.key, this.stillCounts = false});

  final StoreProblem problem;

  /// Whether it is in use nevertheless, until the app is closed.
  final bool stillCounts;

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    return Semantics(
      liveRegion: true,
      child: AppNote(
        switch ((problem, stillCounts)) {
          (StoreProblem.diskFull, false) => texts.notSavedFull,
          (StoreProblem.diskFull, true) => texts.settingNotSavedFull,
          (_, false) => texts.notSaved,
          (_, true) => texts.settingNotSaved,
        },
        icon: AppIcons.warning,
        isWarning: true,
      ),
    );
  }
}

/// Tells the second of two quick taps from one that was meant. It is meant for
/// what stood there before: a page that has just opened, or that comes back
/// because the one above it closed, has not been seen yet.
class Haste {
  Timer? _timer;
  var _wasInFront = false;

  bool get isActive => _timer?.isActive ?? false;

  /// Something else comes under the finger.
  void begin() {
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 500), () {});
  }

  /// Begins whenever the page of [context] comes to the front. Belongs into
  /// `didChangeDependencies`, which is called again each time.
  void follow(BuildContext context) {
    final isInFront = ModalRoute.isCurrentOf(context) ?? true;
    if (isInFront && !_wasInFront) begin();
    _wasInFront = isInFront;
  }

  void dispose() => _timer?.cancel();
}

/// For a page whose buttons change the meal: one change at a time, so that a
/// quick second tap does nothing, and why the last one failed. Until a change is
/// stored the page cannot be left: what comes after it depends on it.
mixin Saving<T extends StatefulWidget> on State<T> {
  var _isSaving = false;
  StoreProblem? saveProblem;

  bool get isSaving => _isSaving;

  /// Whether any page is storing something now, and will close itself when that
  /// is done. A page that comes from outside the app has to wait for it.
  static bool get isAnySaving => _savingNow > 0;
  static var _savingNow = 0;

  final _haste = Haste();

  /// Whether a tap now is most likely the second one of two quick ones, meant
  /// for what stood there before. So it is whenever the page comes to the front;
  /// each button that changes something asks for it.
  bool get isHasty => _haste.isActive;

  /// To be called when something else comes under the finger on the same page.
  void beginHasty() => _haste.begin();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _haste.follow(context);
  }

  @override
  void dispose() {
    _haste.dispose();
    super.dispose();
  }

  /// For the arrow at the top.
  void goBack() {
    if (!_isSaving) closePage(context);
  }

  /// For the back of the phone. [closePage] is not held up by it.
  Widget stayWhileSaving(Widget page) =>
      PopScope(canPop: !_isSaving, child: page);

  /// Whether [change] worked and this page is still the one in front.
  Future<bool> save(Future<void> Function() change) async {
    if (_isSaving) return false;
    setState(() => _isSaving = true);
    _savingNow++;
    StoreProblem? problem;
    try {
      await change();
    } catch (error) {
      problem = asStoreException(error).problem;
    } finally {
      _savingNow--;
    }
    _isSaving = false;
    if (!mounted) return false;
    setState(() => saveProblem = problem);
    return problem == null && (ModalRoute.of(context)?.isCurrent ?? false);
  }
}
