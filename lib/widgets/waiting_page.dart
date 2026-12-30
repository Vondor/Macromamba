// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import 'app_page.dart';
import 'app_text.dart';

/// What stands there until something is open. Usually that is a moment only,
/// so for the first second it says nothing.
class WaitingPage extends StatefulWidget {
  const WaitingPage({super.key, this.title, this.hasSign = false, this.onBack});

  final String? title;

  /// As the page has it that comes, so that its title does not jump.
  final bool hasSign;
  final VoidCallback? onBack;

  @override
  State<WaitingPage> createState() => _WaitingPageState();
}

class _WaitingPageState extends State<WaitingPage> {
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
    title: widget.title,
    hasSign: widget.hasSign,
    onBack: widget.onBack,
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
