// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:material_ui/material_ui.dart';

/// The app shell. It has no features yet: the look, the tabs and the languages
/// come with step M2.4 of docs/BUILD_PLAN.md.
class MacromambaApp extends StatelessWidget {
  const MacromambaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Macromamba',
      theme: ThemeData(fontFamily: 'Figtree', brightness: Brightness.light),
      darkTheme: ThemeData(fontFamily: 'Figtree', brightness: Brightness.dark),
      // The app's name is the only text, and a name is not translated.
      home: const Scaffold(body: Center(child: Text('Macromamba'))),
    );
  }
}
