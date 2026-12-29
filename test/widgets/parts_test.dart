// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/domain/typed_number.dart';
import 'package:macromamba/widgets/app_box.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:material_ui/material_ui.dart';

import 'harness.dart';
import 'parts_page.dart';

void main() {
  setUpAll(loadFont);

  for (final colors in [AppColors.light, AppColors.dark]) {
    for (final text in [1.0, 2.0]) {
      for (final language in ['de', 'en', 'pl']) {
        testWidgets('all parts, ${colors.brightness.name}, text '
            '${(text * 100).round()} %, $language, 320 x 640', (tester) async {
          setScreen(tester, size: smallScreen, text: text);
          await tester.pumpWidget(
            inApp(const PartsPage(), colors: colors, language: language),
          );
          await tester.pumpAndSettle();
          expectNothingCutOff(tester);

          // As a very high screen, so that all of it counts, not only what is
          // scrolled into view.
          setScreen(tester, size: const Size(320, 9000), text: text);
          await tester.pumpAndSettle();
          expectNothingCutOff(tester);
          expectTouchAreasAndNames(tester);
        });
      }
    }
  }

  testWidgets('with large text the last button is reached by scrolling', (
    tester,
  ) async {
    setScreen(tester, size: smallScreen, text: 2);
    await tester.pumpWidget(inApp(const PartsPage()));
    await tester.scrollUntilVisible(
      find.text('Nicht speichern'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Nicht speichern').hitTestable(), findsOneWidget);
  });

  group('spoken', () {
    Future<void> pump(WidgetTester tester, Widget part) => tester.pumpWidget(
      inApp(
        AppPage(title: 'Page', children: [part]),
        language: 'de',
      ),
    );

    testWidgets('the meal bar says the numbers', (tester) async {
      await pump(tester, MealBar(chiliShares));
      expect(
        find.bySemanticsLabel(
          '42 % der Kalorien aus Kohlenhydraten, 35 % aus Fett, 24 % aus '
          'Eiweiß',
        ),
        findsOneWidget,
      );
    });

    testWidgets('the meal bar never says 0 for a missing value', (
      tester,
    ) async {
      await pump(
        tester,
        MealBar(
          EnergyShares.of(
            carbs: Amount.known(5),
            fat: const Amount.unknown(),
            protein: Amount.known(5),
          ),
        ),
      );
      expect(find.bySemanticsLabel(RegExp('unbekannt')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('0 %')), findsNothing);
    });

    testWidgets('a name and its amount are one', (tester) async {
      await pump(
        tester,
        const MacroNumbers(carbs: '64 g', fat: '24 g', protein: '36 g'),
      );
      expect(find.bySemanticsLabel('Eiweiß\n36 g'), findsOneWidget);
    });

    testWidgets('title, row, choice and switch', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            AppRow('Sprache', text: 'Deutsch', onTap: () {}),
            ChoiceRow('Polski', isSelected: true, onTap: () {}),
            SwitchBox('Mein Tag', isOn: true, onChanged: (_) {}),
          ],
        ),
      );
      expect(
        tester.getSemantics(find.text('Page')),
        isSemantics(label: 'Page', isHeader: true, namesRoute: true),
      );
      expect(
        tester.getSemantics(find.text('Sprache')),
        isSemantics(
          label: 'Sprache\nDeutsch',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Polski')),
        isSemantics(
          label: 'Polski',
          isInMutuallyExclusiveGroup: true,
          hasCheckedState: true,
          isChecked: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.text('Mein Tag')),
        isSemantics(
          label: 'Mein Tag',
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
        ),
      );
    });

    testWidgets('stepper: number with unit, and what the buttons change', (
      tester,
    ) async {
      final taps = <String>[];
      await pump(
        tester,
        AppStepper(
          'Im Topf',
          value: '500',
          unit: 'g',
          onLess: () => taps.add('less'),
          onMore: () => taps.add('more'),
        ),
      );
      expect(find.bySemanticsLabel('Im Topf: 500 g'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Im Topf: weniger'));
      await tester.tap(find.bySemanticsLabel('Im Topf: mehr'));
      expect(taps, ['less', 'more']);
    });

    testWidgets('a field has its label as name', (tester) async {
      await pump(
        tester,
        NumberField('Gewicht in g', initialValue: 0.7, onChanged: (_) {}),
      );
      expect(
        tester.getSemantics(find.byType(EditableText)),
        isSemantics(label: 'Gewicht in g', value: '0,7', isTextField: true),
      );
    });

    testWidgets('an icon button has a name', (tester) async {
      await pump(tester, IconAction(AppIcons.plus, label: 'Neu', onTap: () {}));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Neu')),
        isSemantics(label: 'Neu', isButton: true, hasTapAction: true),
      );
    });
  });

  group('number field', () {
    late TypedNumber typed;
    Future<void> type(WidgetTester tester, String language, String text) async {
      await tester.pumpWidget(
        inApp(
          AppPage(
            children: [NumberField('g', onChanged: (value) => typed = value)],
          ),
          language: language,
        ),
      );
      await tester.enterText(find.byType(TextField), text);
      await tester.pump();
    }

    for (final language in ['de', 'en', 'pl']) {
      for (final text in ['0,7', '0.7']) {
        testWidgets('$language takes $text', (tester) async {
          await type(tester, language, text);
          expect((typed as NumberTyped).value, 0.7);
          expect(find.byType(AppNote), findsNothing);
        });
      }
    }

    testWidgets('1.000 is asked about', (tester) async {
      await type(tester, 'de', '1.000');
      expect(typed, isA<AmbiguousNumber>());
      expect(
        find.text('Meinst du 1000 oder 1? Bitte tipp es so ein.'),
        findsOneWidget,
      );
    });

    testWidgets('letters are explained', (tester) async {
      await type(tester, 'pl', '1/2');
      expect(typed, isA<NotANumber>());
      expect(find.textContaining('Tylko cyfry'), findsOneWidget);
    });
  });

  testWidgets('the menu for copy and paste needs no icon', (tester) async {
    setScreen(tester, size: smallScreen, text: 2);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => switch (call.method) {
        'Clipboard.hasStrings' => {'value': true},
        'Clipboard.getData' => {'text': 'Butter'},
        _ => null,
      },
    );
    final controller = TextEditingController(text: 'Chili');
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      inApp(
        AppPage(children: [AppField('Name', controller: controller)]),
        language: 'de',
      ),
    );
    await tester.longPressAt(
      tester.getTopLeft(find.byType(EditableText)) + const Offset(20, 20),
    );
    await tester.pumpAndSettle();
    expect(find.text('Kopieren'), findsOneWidget);
    expect(find.text('Einsetzen'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
    expectNothingCutOff(tester);

    await tester.tap(find.text('Einsetzen'));
    await tester.pumpAndSettle();
    expect(controller.text, 'Butter');
  });

  test('every icon can be drawn and stays in its square', () {
    for (final icon in AppIcons.values) {
      final bounds = icon.path.getBounds();
      expect(bounds.isEmpty && bounds.width == 0, isFalse, reason: icon.name);
      const square = Rect.fromLTWH(0, 0, 24, 24);
      expect(square.contains(bounds.topLeft), isTrue, reason: icon.name);
      expect(square.contains(bounds.bottomRight), isTrue, reason: icon.name);
    }
  });
}
