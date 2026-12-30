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
        'We have no server, and the app sends nothing to us or to anybody else.',
        'Your meals, recipes, own foods and settings\nStay on this phone',
        'No account, no advertising\nAnd no permission to use the internet',
        'Files you save\nStay where you put them, even without the app. They '
            'are not encrypted: anyone who gets one can read it.',
        'Deleting everything\nRemove the app, or clear its storage in the '
            'phone’s settings. This can’t be undone: we have no copy. Files '
            'you saved stay: delete those yourself.',
        'Questions? Write to us in private\ndev@serpentsoftware.de',
        'Full privacy text',
        'Opens in your browser, on GitHub.',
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

  test('the full text has the contact and the German part', () {
    final parts = File('docs/privacy.md').readAsStringSync().split('\n---\n');
    expect(parts, hasLength(2));
    for (final part in parts) {
      expect(part, contains(contactAddress));
    }
    // GitHub makes the anchor #datenschutz-macromamba of it.
    expect(parts[1].trimLeft(), startsWith('# Datenschutz: Macromamba\n'));
  });
}
