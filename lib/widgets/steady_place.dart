// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Shows [child] in a place that never gets lower: it is as high as the highest
/// of what it has shown and of the [others], which it may show next. So what
/// stands below stays under the finger.
///
/// Each of them needs a key that says what it shows. Only [child] is seen and
/// read aloud.
class SteadyPlace extends StatefulWidget {
  const SteadyPlace({
    super.key,
    required this.child,
    this.others = const [],
    this.alignment = AlignmentDirectional.topStart,
  });

  final Widget child;
  final List<Widget> others;
  final AlignmentGeometry alignment;

  @override
  State<SteadyPlace> createState() => _SteadyPlaceState();
}

class _SteadyPlaceState extends State<SteadyPlace> {
  final _shown = <Key, Widget>{};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // In another language they have other texts.
    Localizations.localeOf(context);
    _shown.clear();
  }

  @override
  Widget build(BuildContext context) {
    final key = widget.child.key!;
    _shown[key] = widget.child;
    final places = {for (final it in widget.others) it.key!: it, ..._shown};
    return IndexedStack(
      index: places.keys.toList().indexOf(key),
      alignment: widget.alignment,
      children: [...places.values],
    );
  }
}

/// Never gets lower than its [child] was once, as long as it is there and as
/// wide. Below something that is tapped, at the end of a page: a page that gets
/// shorter while it is scrolled down would move all of it.
class KeptHeight extends SingleChildRenderObjectWidget {
  const KeptHeight({super.key, required Widget super.child});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeptHeight();
}

class _RenderKeptHeight extends RenderProxyBox {
  var _highest = 0.0;
  BoxConstraints? _before;

  @override
  void performLayout() {
    if (constraints != _before) _highest = 0;
    _before = constraints;
    final child = this.child!..layout(constraints, parentUsesSize: true);
    _highest = max(_highest, child.size.height);
    size = constraints.constrain(Size(child.size.width, _highest));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final size = child!.getDryLayout(constraints);
    return constraints.constrain(
      Size(
        size.width,
        constraints == _before ? max(_highest, size.height) : size.height,
      ),
    );
  }
}
