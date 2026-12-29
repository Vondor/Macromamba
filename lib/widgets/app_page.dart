// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_text.dart';

/// The frame of every page: title at the top, buttons at the bottom, and
/// between them what scrolls. With large text or on a low screen all of it
/// scrolls, so that nothing pinned takes the room.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.title,
    this.subtitle,
    this.onBack,
    this.action,
    required this.children,
    this.foot = const [],
    this.isCentered = false,
  });

  final String? title;
  final String? subtitle;

  /// The arrow beside the title. The page of a tab has none.
  final VoidCallback? onBack;

  /// Stands at the right end of the title.
  final IconAction? action;
  final List<Widget> children;

  /// The buttons at the bottom.
  final List<Widget> foot;

  /// For a page with one statement: it stands in the middle.
  final bool isCentered;

  @override
  Widget build(BuildContext context) {
    final head = title == null ? null : _head(context, title!);
    final bottom = foot.isEmpty
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.page,
              10,
              AppSizes.page,
              24,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: foot,
            ),
          );
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, place) {
            final scrollsWhole = context.hasLargeText || place.maxHeight < 480;
            final middle = LayoutBuilder(
              builder: (context, place) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: place.maxHeight),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisAlignment: scrollsWhole
                        ? MainAxisAlignment.spaceBetween
                        : isCentered
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      // Title and content stay together at the top.
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (scrollsWhole) ?head,
                          Padding(
                            key: const ValueKey('content'),
                            padding: const EdgeInsets.fromLTRB(
                              AppSizes.page,
                              6,
                              AppSizes.page,
                              16,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: AppSizes.gap,
                              children: children,
                            ),
                          ),
                        ],
                      ),
                      if (scrollsWhole) ?bottom,
                    ],
                  ),
                ),
              ),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!scrollsWhole) ?head,
                // The keys keep a field and its focus when the keyboard comes
                // and leaves less room.
                Expanded(key: const ValueKey('middle'), child: middle),
                if (!scrollsWhole) ?bottom,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _head(BuildContext context, String title) {
    final back = onBack;
    return Padding(
      padding: EdgeInsets.fromLTRB(back == null ? AppSizes.page : 6, 14, 10, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            if (back != null) ...[
              IconAction(
                AppIcons.back,
                label: AppTexts.of(context).back,
                onTap: back,
              ),
              const SizedBox(width: 2),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    container: true,
                    header: true,
                    // What the screen reader says when the page opens.
                    namesRoute: true,
                    child: AppText(
                      title,
                      back == null
                          ? AppTextStyle.title
                          : AppTextStyle.pageTitle,
                    ),
                  ),
                  if (subtitle != null)
                    AppText(
                      subtitle!,
                      AppTextStyle.rowText,
                      color: context.colors.muted,
                    ),
                ],
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}

/// A heading or a statement inside a page.
class AppHeading extends StatelessWidget {
  const AppHeading(this.text, {super.key, this.style = AppTextStyle.question});

  final String text;
  final AppTextStyle style;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, header: true, child: AppText(text, style));
}

/// A short message at the bottom of the screen that goes away by itself. It
/// stands on whatever page is open, so take [messenger] before waiting for
/// something: the page may be gone afterwards.
///
/// [text] is asked again when language or look change, so that the message
/// always fits the page.
void showNotice(
  ScaffoldMessengerState messenger,
  String Function(AppTexts texts) text,
) {
  hideNotice(messenger);
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 8),
      content: Builder(
        builder: (context) => AppText(
          text(AppTexts.of(context)),
          AppTextStyle.note,
          color: context.colors.background,
        ),
      ),
    ),
  );
}

/// Takes away what [showNotice] shows, because it no longer holds.
void hideNotice(ScaffoldMessengerState messenger) => messenger.clearSnackBars();
