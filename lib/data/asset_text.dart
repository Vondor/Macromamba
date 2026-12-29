// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart';

/// The text of a file that comes with the app.
Future<String> assetText(String path) async {
  // Not loadString(), which would keep the whole text in memory. And not the
  // future as it is: in tests it is a SynchronousFuture, and Dart 3.14 can
  // crash if much work follows the `await` of one.
  final data = await Future.value(rootBundle.load(path));
  return utf8.decode(Uint8List.sublistView(data));
}
