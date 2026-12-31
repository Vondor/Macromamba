// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'cook_harness.dart';

/// Android's windows and the files behind them. It answers as UserFiles.kt
/// and SentFiles.kt do.
class PhoneFiles {
  PhoneFiles(WidgetTester tester) {
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_channel, _answer);
    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
  }

  static const _channel = MethodChannel('io.github.vondor.macromamba/files');

  /// What lies on the phone.
  final files = <String, Uint8List>{};

  /// What was asked for, in order.
  final calls = <String>[];

  /// The place the user picks. Null: the window is closed without one.
  String? pick = 'content://files/1';

  /// What was handed to the window with the apps.
  final sent = <({String name, Uint8List bytes})>[];

  /// If set, the window stays open until this is completed.
  Completer<void>? open;

  /// The error of a method, by its name.
  final errors = <String, PlatformException>{};

  /// What was picked while Android had closed the app.
  Map<String, Object>? leftOver;

  /// The name proposed for the last new file.
  String? name;

  Future<Object?> _answer(MethodCall call) async {
    if (call.method != 'takePicked') calls.add(call.method);
    if (errors[call.method] case final error?) throw error;
    final arguments = call.arguments as Map<Object?, Object?>?;
    switch (call.method) {
      case 'pickNewFile':
        name = arguments!['name']! as String;
        await open?.future;
        if (pick case final place?) files[place] = Uint8List(0);
        return pick;
      case 'pickFile':
        await open?.future;
        return pick;
      case 'writeFile':
        files[arguments!['place']! as String] =
            arguments['bytes']! as Uint8List;
        return null;
      case 'readFile':
        final file = files[arguments!['place']];
        if (file == null) throw PlatformException(code: 'failed');
        if (file.length > (arguments['most']! as int)) {
          throw PlatformException(code: 'tooLarge');
        }
        return file;
      case 'sendFile':
        final name = arguments!['name']! as String;
        sent.add((name: name, bytes: arguments['bytes']! as Uint8List));
        await open?.future;
        return null;
      case 'takePicked':
        final picked = leftOver;
        leftOver = null;
        return picked;
    }
    throw MissingPluginException();
  }
}

extension FileTester on CookingTester {
  /// Files are made and read beside the app, which [finish] knows nothing of.
  Future<void> waitFor(Finder what) async {
    for (var i = 0; i < 2000 && what.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump();
    }
    expect(what, findsOneWidget);
    await finish();
  }

  Future<void> tapAndWait(String text, String next) async {
    await tapText(text);
    await waitFor(find.text(next));
  }
}
