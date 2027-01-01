// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/settings.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/platform/privacy_text.dart';
import 'package:macromamba/screens/more_page.dart';
import 'package:macromamba/screens/privacy_page.dart';
import 'package:material_ui/material_ui.dart';

import '../widgets/harness.dart';

const _english =
    'https://github.com/Vondor/Macromamba/blob/main/docs/privacy.md';
const _german = '$_english#datenschutz-macromamba';

void main() {
  setUpAll(loadFont);

  const channel = MethodChannel('io.github.vondor.macromamba/browser');
  final calls = <MethodCall>[];

  /// The phone's side answers with [answer].
  void onOpen(WidgetTester tester, Future<Object?> Function() answer) {
    calls.clear();
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) {
      calls.add(call);
      return answer();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  }

  /// From the tab More, as a user gets there.
  Future<AppTexts> open(
    WidgetTester tester, {
    String language = 'en',
    AppColors colors = AppColors.light,
    double text = 1,
    Size size = smallScreen,
  }) async {
    final settings = AppSettings();
    addTearDown(settings.dispose);
    setScreen(tester, size: size, text: text);
    await tester.pumpWidget(
      inApp(
        MorePage(settings: settings),
        language: language,
        colors: colors,
      ),
    );
    await tester.pumpAndSettle();
    final texts = lookupAppTexts(Locale(language));
    final row = find.text(texts.privacyTitle);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(PrivacyPage), findsOneWidget);
    return texts;
  }

  Future<void> tapFullText(WidgetTester tester, AppTexts texts) async {
    final button = find.text(texts.fullPrivacyText);
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        final name =
            '$language-${colors.brightness.name}-${(text * 100).round()}';
        testWidgets('the page fits 320 x 640, $name', (tester) async {
          onOpen(tester, () async => false);
          final texts = await open(
            tester,
            language: language,
            colors: colors,
            text: text,
          );
          await expectPageFits(tester, 'privacy', text: text);
          await tapFullText(tester, texts);
          expect(find.textContaining(texts.noBrowser), findsOneWidget);
          await expectPageFits(tester, 'privacy, no browser', text: text);
        });
      }
    }
  }

  testWidgets('what the screen reader says, in this order', (tester) async {
    await open(tester, size: const Size(320, 4000));
    expect(
      [
        for (final node in tester.semantics.simulatedAccessibilityTraversal())
          if (node.label.isNotEmpty) node.label,
      ],
      [
        'Back',
        'Privacy',
        'We have no server and get nothing from you.',
        'Your meals, recipes, folders, own foods, scanned packages, what you '
            'cooked, ate and counted, and settings\nStay on this phone, unless you save or send some '
            'of them yourself. If you set up a new phone directly from this one, Android may copy them '
            'there.',
        'Your target and what you say about yourself\nAge, height, weights, '
            'formula, your day and training are saved on this phone only when '
            'you take a target. If you’re pregnant or breastfeeding, that is '
            'never saved. None of it goes into a file. You can delete it under '
            'My target.',
        'Scanning a package\nOpen Food Facts gets the number on the package, '
            'the app’s name and version and our e-mail address, and sees your '
            'internet address. Only when you look up a new package: the app '
            'uses the internet for nothing else. The camera picture is read on '
            'this phone and never stored or sent.',
        'No account, no advertising\nAnd we don’t track what you do',
        'Files you save\nStay where you put them, even without the app. Anyone '
            'who gets one can read it, unless you set a password when you save '
            'it. If you put one into a cloud, its provider has it too.',
        'Recipes you send\nGo to the app you pick, with their amounts, '
            'portions, meals a day, finished weight and note, the own foods and '
            'scanned packages in them, and nothing else. That app and whoever '
            'gets the file can read it. After a day, our copy on this phone '
            'goes the next time you open the app.',
        'Recipes someone sends you\nIf you open such a file with the app, it’s '
            'read on this phone and shown to you. Only what you keep is saved. '
            'Nobody hears of it, not even the sender.',
        'What you delete\nStays in the bin for 4 weeks, in case you want it '
            'back, or longer if you rarely open the app. Then the app erases '
            'it when you open it. You can also empty the bin yourself. '
            'If you delete a folder, the recipes in it stay. Recipes with an own food keep its name and values. What you ate '
            'from a cooked pot stays saved, even if you delete the pot. '
            'What you undo or remove from your day isn’t shown in the bin. The '
            'app erases it after the same time, or when you empty the bin.',
        'Deleting everything\nRemove the app, or clear its storage in the '
            'phone’s settings. This can’t be undone: we have no copy. Files '
            'you saved stay: delete those yourself. What you sent stays with '
            'whoever got it.',
        'Questions? Write to us privately\ndev@serpentsoftware.de\n'
            'Copy the address',
        'Full privacy text',
        'Opens on GitHub, outside this app.',
      ],
    );
    expect(
      tester.getSemantics(find.text('Full privacy text')),
      isSemantics(isButton: true, hasTapAction: true),
    );
    // What only says something can't be tapped.
    expect(
      tester.getSemantics(find.text('Deleting everything')),
      isSemantics(isButton: false, hasTapAction: false),
    );
  });

  for (final (language, isGerman) in [
    ('en', false),
    ('de', true),
    ('pl', false),
  ]) {
    testWidgets('the button opens the full text, $language', (tester) async {
      onOpen(tester, () async => true);
      final texts = await open(tester, language: language);
      expect(calls, isEmpty);
      await tapFullText(tester, texts);
      expect(calls.single.method, 'openPrivacyText');
      // Only which of the two, never an address.
      expect(calls.single.arguments, {'isGerman': isGerman});
      expect(find.textContaining(texts.noBrowser), findsNothing);
      expect(find.text(texts.fullPrivacyTextOpens), findsOneWidget);
    });

    testWidgets('without a browser the address is shown, $language', (
      tester,
    ) async {
      onOpen(tester, () async => false);
      final texts = await open(tester, language: language, text: 2);
      await tapFullText(tester, texts);
      final note = find.text(
        '${texts.noBrowser}\n${isGerman ? _german : _english}',
      );
      expect(note, findsOneWidget);
      expect(tester.getSemantics(note), isSemantics(isLiveRegion: true));
      // Scrolled to, also with large text.
      expect(
        tester.getRect(note).bottom,
        lessThanOrEqualTo(smallScreen.height),
      );
      onOpen(tester, () async => true);
      await tapFullText(tester, texts);
      expect(note, findsNothing);
    });
  }

  testWidgets('an error of the phone counts as no browser', (tester) async {
    onOpen(tester, () async => throw PlatformException(code: 'made up'));
    var texts = await open(tester);
    await tapFullText(tester, texts);
    expect(find.textContaining(_english), findsOneWidget);

    // Android's side does not know the call.
    onOpen(tester, () async => throw MissingPluginException());
    await tester.pumpWidget(const SizedBox());
    texts = await open(tester);
    await tapFullText(tester, texts);
    expect(find.textContaining(_english), findsOneWidget);
  });

  testWidgets('two quick taps open it once, and leaving is no problem', (
    tester,
  ) async {
    final answer = Completer<Object?>();
    onOpen(tester, () => answer.future);
    final texts = await open(tester, size: pictureScreen);
    await tester.ensureVisible(find.text(texts.fullPrivacyText));
    await tester.pumpAndSettle();
    await tester.tap(find.text(texts.fullPrivacyText));
    await tester.tap(find.text(texts.fullPrivacyText));
    await tester.pump();
    expect(calls, hasLength(1));
    await tester.tap(find.bySemanticsLabel(texts.back));
    await tester.pumpAndSettle();
    expect(find.byType(MorePage), findsOneWidget);
    answer.complete(false);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('two quick taps open it once, also if Android answers at once', (
    tester,
  ) async {
    onOpen(tester, () async => true);
    final texts = await open(tester, size: pictureScreen);
    await tester.ensureVisible(find.text(texts.fullPrivacyText));
    await tester.pumpAndSettle();
    Future<void> tapAfter(int milliseconds) async {
      await tester.pump(Duration(milliseconds: milliseconds));
      await tester.tap(find.text(texts.fullPrivacyText));
      await tester.pump();
    }

    await tapAfter(0);
    await tapAfter(150);
    await tapAfter(700);
    expect(calls, hasLength(1));
    // Nothing came in front: it can be tried again.
    await tapAfter(200);
    expect(calls, hasLength(2));
    // Back from the browser, at once.
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tapAfter(10);
    expect(calls, hasLength(3));
    // The second from before does not end the new one early.
    await tapAfter(900);
    expect(calls, hasLength(3));
    // Leaving meanwhile is no problem.
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  for (final language in ['de', 'en', 'pl']) {
    testWidgets('both addresses can be copied, $language', (tester) async {
      final copied = <Object?>[];
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text']);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      onOpen(tester, () async => false);
      final texts = await open(tester, language: language, size: pictureScreen);
      final mail = find.text(contactAddress);
      expect(
        tester.getSemantics(mail),
        isSemantics(
          label: '${texts.privacyAsk}\n$contactAddress\n${texts.copyAddress}',
          isButton: true,
          hasTapAction: true,
        ),
      );
      await tester.ensureVisible(mail);
      await tester.tap(mail);
      await tester.pumpAndSettle();
      expect(copied, [contactAddress]);
      expect(find.text(texts.addressCopied), findsOneWidget);
      // The message goes again.
      await tester.pump(const Duration(seconds: 9));
      await tester.pumpAndSettle();
      expect(find.text(texts.addressCopied), findsNothing);

      await tapFullText(tester, texts);
      final button = find.text(texts.copyAddress);
      expect(
        tester.getSemantics(button),
        isSemantics(isButton: true, hasTapAction: true),
      );
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(copied, [contactAddress, language == 'de' ? _german : _english]);
      expect(find.text(texts.addressCopied), findsOneWidget);
    });
  }

  test('Android opens the addresses that the app shows, and no other', () {
    expect(privacyTextAddress(isGerman: false), _english);
    expect(privacyTextAddress(isGerman: true), _german);
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/vondor/macromamba/PrivacyText.kt',
    ).readAsStringSync();
    expect(RegExp('const val .*').allMatches(kotlin).map((it) => it[0]), [
      'const val ENGLISH = "$_english"',
      r'const val GERMAN = "$ENGLISH#datenschutz-macromamba"',
    ]);
    expect(RegExp(r'Uri\.parse\(.*').allMatches(kotlin).map((it) => it[0]), [
      'Uri.parse(if (isGerman) GERMAN else ENGLISH))',
    ]);
  });

  test("Android's side knows the call, and which language it means", () {
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/vondor/macromamba/MainActivity.kt',
    ).readAsLinesSync().map((it) => it.trim());
    final code = kotlin.where((it) => !it.startsWith('//')).join(' ');
    // All of it: a test in Dart can't run Kotlin, and a wrong name or a
    // reversed answer would show only on a phone.
    expect(
      code,
      contains(
        'MethodChannel(flutterEngine.dartExecutor.binaryMessenger, '
        '"${channel.name}") '
        '.setMethodCallHandler { call, result -> '
        'when (call.method) { '
        '"openPrivacyText" -> '
        'result.success(PrivacyText(this)'
        '.open(call.argument<Boolean>("isGerman") == true)) '
        'else -> result.notImplemented() } }',
      ),
    );
  });

  test('the full text has the contact and the German part', () {
    final parts = File('docs/privacy.md').readAsStringSync().split('\n---\n');
    expect(parts, hasLength(2));
    for (final part in parts) {
      expect(part, contains(contactAddress));
      expect(part, contains('Vondor (SerpentSoftware)'));
    }
    // GitHub makes the anchor #datenschutz-macromamba of it.
    expect(parts[1].trimLeft(), startsWith('# Datenschutz: Macromamba\n'));
  });
}
