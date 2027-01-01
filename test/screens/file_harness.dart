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

  /// If set, the app that keeps the files takes until this is completed.
  Completer<void>? slowly;

  /// If set, the window stays open until this is completed.
  Completer<void>? open;

  /// If set, writing a file takes until this is completed.
  Completer<void>? writeSlowly;

  /// The error of a method, by its name.
  final errors = <String, PlatformException>{};

  /// What was picked while Android had closed the app.
  Map<String, Object>? leftOver;

  /// What other apps have handed over and nobody has asked for yet. Null as the
  /// place: something that can't be read.
  final opened = <int, String?>{};

  /// The ids that the app is not done with. OpenedFiles.kt would have these again
  /// if Android ended the app now and brought it back.
  final held = <int>[];
  var _lastId = 0;

  /// Another app hands over what lies at [place], with [bytes] in it.
  void handOver(String? place, [Uint8List? bytes]) {
    if (bytes != null) files[place!] = bytes;
    opened[++_lastId] = place;
    held.add(_lastId);
  }

  /// The same while the app is open.
  Future<void> openWith(
    WidgetTester tester,
    String? place, [
    Uint8List? bytes,
  ]) async {
    handOver(place, bytes);
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      _channel.name,
      _channel.codec.encodeMethodCall(const MethodCall('fileOpened')),
      (_) {},
    );
  }

  /// The name proposed for the last new file.
  String? name;

  /// Whether that one was to have a password.
  bool? isLocked;

  /// A letter and its mark as two signs, and as one.
  static const _marks = {'z\u0307': 'ż', 'o\u0301': 'ó', 'u\u0308': 'ü'};

  Future<Object?> _answer(MethodCall call) async {
    if (!const {
      'takePicked',
      'takeOpened',
      'forgetOpened',
      'composed',
    }.contains(call.method)) {
      calls.add(call.method);
    }
    if (errors[call.method] case final error?) throw error;
    final arguments = call.arguments as Map<Object?, Object?>?;
    switch (call.method) {
      case 'pickNewFile':
        name = arguments!['name']! as String;
        isLocked = arguments['isLocked']! as bool;
        await open?.future;
        if (pick case final place?) files[place] = Uint8List(0);
        return pick;
      case 'composed':
        // As Java's Normalizer does it for these; tools/ci/store_check.dart asks
        // the real one.
        return _marks.entries.fold<String>(
          arguments!['text']! as String,
          (text, it) => text.replaceAll(it.key, it.value),
        );
      case 'pickFile':
        await open?.future;
        return pick;
      case 'writeFile':
        await writeSlowly?.future;
        files[arguments!['place']! as String] =
            arguments['bytes']! as Uint8List;
        return null;
      case 'readFile':
        await slowly?.future;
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
        return picked == null ? null : {'isLocked': false, ...picked};
      case 'takeOpened':
        final id = opened.keys.firstOrNull;
        return id == null ? null : {'id': id, 'place': opened.remove(id)};
      case 'forgetOpened':
        held.remove(arguments!['id']);
        return null;
    }
    throw MissingPluginException();
  }
}

extension FileTester on CookingTester {
  /// Files are made and read beside the app, which [finish] knows nothing of.
  /// On a busy computer the foods are prepared in pieces with a timer between them
  /// (FoodSearch.inPieces), and timers only run if a pump is given a time.
  Future<void> waitFor(Finder what) async {
    for (var i = 0; i < 2000 && what.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await tester.pump(Duration.zero);
    }
    expect(what, findsOneWidget);
    await finish();
  }

  Future<void> tapAndWait(String text, String next) async {
    await tapText(text);
    await waitFor(find.text(next));
  }
}
