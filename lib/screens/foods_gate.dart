// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../app/theme.dart';
import '../data/food_catalogue.dart';
import '../l10n/generated/app_texts.dart';
import '../widgets/app_buttons.dart';
import '../widgets/app_icon.dart';
import '../widgets/app_page.dart';
import '../widgets/app_text.dart';
import '../widgets/waiting_page.dart';

/// Opens the foods in the app's language, then shows the page that needs them,
/// or says that they can't be loaded and what to do. If the language changes
/// while the page is open, it stays with the old names until the new ones are
/// there, so that nothing typed is lost.
class FoodsGate extends StatefulWidget {
  const FoodsGate({
    super.key,
    required this.openFoods,
    required this.title,
    this.hasSign = false,
    this.onBack,
    required this.builder,
  });

  final OpenFoods openFoods;

  /// The title of the page behind the gate, for the time until it is open.
  final String title;
  final bool hasSign;
  final VoidCallback? onBack;
  final Widget Function(BuildContext context, FoodCatalogue foods) builder;

  @override
  State<FoodsGate> createState() => _FoodsGateState();
}

class _FoodsGateState extends State<FoodsGate> {
  String? _language;
  FoodCatalogue? _foods;
  var _hasFailed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final language = Localizations.localeOf(context).languageCode;
    if (language == _language) return;
    _language = language;
    _open();
  }

  void _open() {
    final language = _language!;
    _hasFailed = false;
    final opening = widget.openFoods(language);
    if (opening is FoodCatalogue) {
      _foods = opening;
      return;
    }
    // The answer for a language that is no longer the app's comes too late.
    bool isWanted() => mounted && language == _language;
    opening.then<void>(
      (foods) {
        if (isWanted()) setState(() => _foods = foods);
      },
      // Whatever it is, the user gets a page and not an endless wait.
      onError: (_) {
        if (!isWanted()) return;
        setState(() {
          _foods = null;
          _hasFailed = true;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_foods case final foods?) return widget.builder(context, foods);
    if (!_hasFailed) {
      return WaitingPage(
        title: widget.title,
        hasSign: widget.hasSign,
        onBack: widget.onBack,
      );
    }
    final texts = AppTexts.of(context);
    return AppPage(
      // A tab needs no title here: the statement is one.
      title: widget.onBack == null ? null : widget.title,
      onBack: widget.onBack,
      isCentered: true,
      foot: [AppButton(texts.tryAgain, onTap: () => setState(_open))],
      children: [
        AppIcon(
          AppIcons.warning,
          size: AppSizes.bigIcon,
          color: context.colors.warning,
        ),
        AppHeading(texts.foodsProblemTitle, style: AppTextStyle.title),
        AppText(texts.foodsProblemText, AppTextStyle.lead),
        AppText(
          texts.foodsProblemKeep,
          AppTextStyle.body,
          color: context.colors.muted,
        ),
      ],
    );
  }
}
