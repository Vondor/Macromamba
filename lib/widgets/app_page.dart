// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

import '../app/theme.dart';
import '../l10n/generated/app_texts.dart';
import 'app_buttons.dart';
import 'app_icon.dart';
import 'app_text.dart';
import 'meal_bar.dart';

/// The frame of every page: title at the top, buttons at the bottom, and
/// between them what scrolls. With large text or on a low screen all of it
/// scrolls, so that nothing pinned takes the room.
class AppPage extends StatefulWidget {
  const AppPage({
    super.key,
    this.title,
    this.subtitle,
    this.hasSign = false,
    this.onBack,
    this.moreAction,
    this.action,
    this.tools,
    this.topic,
    this.margin = AppSizes.page,
    required this.children,
    this.list,
    this.foot = const [],
    this.isFootPinned = false,
    this.notice,
    this.isCentered = false,
    this.scroll,
  }) : assert(
         list == null || !isCentered,
         'a page with a list is not centered',
       );

  final String? title;
  final String? subtitle;

  /// The app's sign stands above the title: on the first page only.
  final bool hasSign;

  /// The arrow beside the title. The page of a tab has none.
  final VoidCallback? onBack;

  /// Stands before the [action]: the three dots of a page that has both.
  final IconAction? moreAction;

  /// Stands at the right end of the title.
  final IconAction? action;

  /// Buttons that are tapped again and again, at the right end of the title. They
  /// stay in their place however many lines the title has: with large text they
  /// stand above it.
  final Widget? tools;

  /// What the page is about at the moment. Something else begins at its top,
  /// while the pinned title stays as it is. With large text the title scrolls
  /// too, so what is tapped in its [tools] stays there.
  final Object? topic;

  /// Left and right of what stands between title and buttons.
  final double margin;
  final List<Widget> children;

  /// A long list below the [children], a sliver. Only the rows in sight are
  /// built. A page that has one at times has one always, if only an empty one:
  /// otherwise its fields would be built anew and lose their focus.
  final Widget? list;

  /// The buttons at the bottom.
  final List<Widget> foot;

  /// Whether they stay in sight with large text too. For a page with a [list]
  /// that can be so long that nobody would find them below it.
  final bool isFootPinned;

  /// Says that something went wrong with what was just tapped. It is pinned at
  /// the bottom also with large text: it comes into sight wherever the page is
  /// scrolled to, and moves nothing under the finger.
  final Widget? notice;

  /// For a page with one statement: it stands in the middle.
  final bool isCentered;

  /// For a page without a [list] that wants to know how far it is scrolled.
  final ScrollController? scroll;

  @override
  State<AppPage> createState() => _AppPageState();
}

class _AppPageState extends State<AppPage> {
  /// The notice that was there last. When it goes away, its room is added at
  /// the end of what scrolls: a page scrolled to its end would jump otherwise.
  Widget? _notice;

  @override
  Widget build(BuildContext context) {
    _notice = widget.notice ?? _notice;
    final title = widget.title;
    final foot = widget.foot;
    final titleRow = title == null ? null : _head(context, title);
    final head = titleRow == null || !widget.hasSign
        ? titleRow
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSizes.page,
                  AppSizes.gap,
                  AppSizes.page,
                  0,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: AppSign(),
                ),
              ),
              titleRow,
            ],
          );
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
            // As high as it was, but neither seen nor read aloud.
            final room = switch (_notice) {
              final notice? when widget.notice == null => IndexedStack(
                index: null,
                children: [_pinned(notice, place)],
              ),
              _ => null,
            };
            final isPinned = scrollsWhole && widget.isFootPinned;
            final end = isPinned ? null : bottom;
            final middle = widget.list == null
                ? _scrolling(head, end, room, scrollsWhole)
                : _scrollingList(head, end, room, scrollsWhole);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!scrollsWhole) ?head,
                // The keys keep a field and its focus when the keyboard comes
                // and leaves less room.
                Expanded(
                  key: ValueKey(
                    scrollsWhole && widget.tools != null ? null : widget.topic,
                  ),
                  child: middle,
                ),
                if (!scrollsWhole) ?bottom,
                if (isPinned && foot.isNotEmpty)
                  _pinned(
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: foot,
                    ),
                    place,
                  ),
                if (widget.notice case final notice?) _pinned(notice, place),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _pinned(Widget notice, BoxConstraints place) => ConstrainedBox(
    constraints: BoxConstraints(maxHeight: place.maxHeight / 2),
    child: DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: context.colors.line, width: AppSizes.line),
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          vertical: AppSizes.gap,
          horizontal: AppSizes.page,
        ),
        child: notice,
      ),
    ),
  );

  Widget _scrolling(
    Widget? head,
    Widget? bottom,
    Widget? room,
    bool scrollsWhole,
  ) => LayoutBuilder(
    builder: (context, place) => SingleChildScrollView(
      controller: widget.scroll,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: place.maxHeight),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: scrollsWhole
              ? MainAxisAlignment.spaceBetween
              : widget.isCentered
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
                  padding: EdgeInsets.fromLTRB(
                    widget.margin,
                    6,
                    widget.margin,
                    16,
                  ),
                  child: _content,
                ),
              ],
            ),
            if (scrollsWhole) ?bottom,
            ?room,
          ],
        ),
      ),
    ),
  );

  Widget _scrollingList(
    Widget? head,
    Widget? bottom,
    Widget? room,
    bool scrollsWhole,
  ) => CustomScrollView(
    slivers: [
      if (scrollsWhole) SliverToBoxAdapter(child: head),
      SliverPadding(
        key: const ValueKey('content'),
        padding: const EdgeInsets.fromLTRB(
          AppSizes.page,
          6,
          AppSizes.page,
          AppSizes.gap,
        ),
        sliver: SliverToBoxAdapter(child: _content),
      ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(AppSizes.page, 0, AppSizes.page, 16),
        sliver: widget.list,
      ),
      if (scrollsWhole) SliverToBoxAdapter(child: bottom),
      if (room != null) SliverToBoxAdapter(child: room),
    ],
  );

  Widget get _content => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSizes.gap,
    children: widget.children,
  );

  Widget _head(BuildContext context, String title) {
    final tools = widget.tools;
    if (tools != null && context.hasLargeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSizes.page,
              AppSizes.gap,
              10,
              0,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: tools,
            ),
          ),
          _titleRow(context, title, null),
        ],
      );
    }
    return _titleRow(context, title, tools);
  }

  Widget _titleRow(BuildContext context, String title, Widget? tools) {
    final back = widget.onBack;
    return Padding(
      padding: EdgeInsets.fromLTRB(back == null ? AppSizes.page : 6, 14, 10, 8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          crossAxisAlignment: tools == null
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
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
              // Together, or the subtitle would be read before the title.
              child: Semantics(
                container: true,
                explicitChildNodes: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      container: true,
                      header: true,
                      // What the screen reader says when the page opens.
                      namesRoute: true,
                      // And when a button beside it leads to another one.
                      liveRegion: widget.tools != null,
                      child: AppText(
                        shortened(title),
                        back == null
                            ? AppTextStyle.title
                            : AppTextStyle.pageTitle,
                      ),
                    ),
                    if (widget.subtitle != null)
                      AppText(
                        shortened(widget.subtitle!),
                        AppTextStyle.rowText,
                        color: context.colors.muted,
                      ),
                  ],
                ),
              ),
            ),
            ?widget.moreAction,
            ?widget.action,
            ?tools,
          ],
        ),
      ),
    );
  }
}

/// A heading or a statement inside a page.
class AppHeading extends StatelessWidget {
  const AppHeading(
    this.text, {
    super.key,
    this.style = AppTextStyle.question,
    this.isLive = false,
  });

  final String text;
  final AppTextStyle style;

  /// Whether a screen reader says it at once, as it came without a tap. A
  /// `Semantics` around this widget can't do that: it is a part of its own.
  final bool isLive;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    liveRegion: isLive,
    child: AppText(shortened(text, most: 300), style),
  );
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
          shortened(text(AppTexts.of(context)), most: 300),
          AppTextStyle.note,
          color: context.colors.background,
        ),
      ),
    ),
  );
}

/// Takes away what [showNotice] shows, because it no longer holds.
void hideNotice(ScaffoldMessengerState messenger) => messenger.clearSnackBars();
