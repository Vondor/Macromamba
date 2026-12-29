// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/store_exception.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_rows.dart';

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
/// quick second tap does nothing, and why the last one failed.
mixin Saving<T extends StatefulWidget> on State<T> {
  var _isSaving = false;
  StoreProblem? saveProblem;

  /// Whether [change] worked and this page is still the one in front.
  Future<bool> save(Future<void> Function() change) async {
    if (_isSaving) return false;
    _isSaving = true;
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
