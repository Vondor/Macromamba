// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// Opens [page] above the page of [context], unless that one already has
/// another above it: the second of two quick taps does nothing. Is over when
/// [page] is closed.
Future<void> openPage(BuildContext context, Widget page, {String? name}) {
  if (!ModalRoute.of(context)!.isCurrent) return Future.value();
  // Otherwise the keyboard would come back together with the page below.
  FocusManager.instance.primaryFocus?.unfocus();
  return Navigator.of(context).push(_route(page, name));
}

/// Opens [page] above whatever is there, for something that comes from outside
/// the app. The pages below stay as they are.
void openOnTop(BuildContext context, Widget page, {String? name}) {
  FocusManager.instance.primaryFocus?.unfocus();
  Navigator.of(context).push(_route(page, name));
}

/// Opens [page] above the first one and closes all between them, but none below
/// the one that was opened with the name [keep]. Is over when [page] is closed.
Future<void> openPageAfterFirst(
  BuildContext context,
  Widget page, {
  String? name,
  String? keep,
}) => Navigator.of(context).pushAndRemoveUntil(
  _route(page, name),
  (route) => route.isFirst || keep != null && route.settings.name == keep,
);

/// The same with the page [between], which the way back leads to. Nobody sees
/// that one come.
void openTwoAfterFirst(
  BuildContext context,
  (Widget, String) between,
  (Widget, String) page,
) => Navigator.of(context)
  ..pushAndRemoveUntil(
    _HiddenRoute(
      settings: RouteSettings(name: between.$2),
      builder: (_) => between.$1,
    ),
    (route) => route.isFirst,
  )
  ..push(_route(page.$1, page.$2));

/// It is there at once, and leaves like any other.
class _HiddenRoute extends MaterialPageRoute<void> {
  _HiddenRoute({required super.builder, super.settings});

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => super.transitionDuration;
}

/// Opens [page] in the place of the page of [context], unless that one has
/// another above it or is closing already.
void replacePage(BuildContext context, Widget page) {
  if (!ModalRoute.of(context)!.isCurrent) return;
  FocusManager.instance.primaryFocus?.unfocus();
  Navigator.of(context).pushReplacement(_route(page, null));
}

/// Closes the page of [context], unless it is closing already: the second of
/// two quick taps would close the one below it.
void closePage(BuildContext context) {
  if (ModalRoute.of(context)!.isCurrent) Navigator.of(context).pop();
}

/// Closes all pages above the one that was opened with this [name].
void closeUntil(BuildContext context, String name) =>
    Navigator.of(context)
        .popUntil((route) => route.settings.name == name || route.isFirst);

/// Closes all pages above the first one.
void closeToFirst(BuildContext context) =>
    Navigator.of(context).popUntil((route) => route.isFirst);

Route<void> _route(Widget page, String? name) => MaterialPageRoute<void>(
  settings: RouteSettings(name: name),
  builder: (_) => page,
);
