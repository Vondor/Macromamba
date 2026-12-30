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

/// For a page whose buttons change the meal: one change at a time, so that a
/// quick second tap does nothing, and why the last one failed. Until a change is
/// stored the page cannot be left: what comes after it depends on it.
mixin Saving<T extends StatefulWidget> on State<T> {
  var _isSaving = false;
  StoreProblem? saveProblem;

  bool get isSaving => _isSaving;

  Timer? _hasty;

  /// Whether a tap now is most likely the second one of two quick ones, meant
  /// for what stood there before.
  bool get isHasty => _hasty?.isActive ?? false;

  /// To be called when something else comes under the finger.
  void beginHasty() {
    _hasty?.cancel();
    _hasty = Timer(const Duration(milliseconds: 500), () {});
  }

  @override
  void dispose() {
    _hasty?.cancel();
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
    StoreProblem? problem;
    try {
      await change();
    } catch (error) {
      problem = asStoreException(error).problem;
    }
    _isSaving = false;
    if (!mounted) return false;
    setState(() => saveProblem = problem);
    return problem == null && (ModalRoute.of(context)?.isCurrent ?? false);
  }
}
