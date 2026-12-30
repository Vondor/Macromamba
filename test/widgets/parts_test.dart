// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/domain/typed_number.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_box.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:macromamba/widgets/app_tabs.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';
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
          setScreen(tester, size: const Size(320, 20000), text: text);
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
    // Pinned below what scrolls, except with large text.
    setScreen(tester, size: smallScreen);
    await tester.pumpWidget(inApp(const PartsPage()));
    expect(find.text('Nicht speichern').hitTestable(), findsOneWidget);
    setScreen(tester, size: smallScreen, text: 2);
    await tester.pumpAndSettle();
    expect(find.text('Nicht speichern').hitTestable(), findsNothing);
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

    for (final chart in MealChart.values) {
      Widget of(EnergyShares shares) => MealChartView(
        chart,
        shares: shares,
        carbs: '1 g',
        fat: '2 g',
        protein: '3 g',
      );

      testWidgets('${chart.name}: the chart says the numbers', (tester) async {
        await pump(tester, of(chiliShares));
        expect(
          find.bySemanticsLabel(
            '42 % der Kalorien aus Kohlenhydraten, 35 % aus Fett, 24 % aus '
            'Eiweiß',
          ),
          findsOneWidget,
        );
      });

      testWidgets('${chart.name}: the chart says the rest', (tester) async {
        for (final (alcohol, end) in [
          (Amount.known(18), 'Alkohol'),
          (Amount.known(10), 'anderem'),
          (const Amount.unknown(), 'anderem'),
        ]) {
          await pump(
            tester,
            of(
              sharesOf(
                carbs: Amount.known(50),
                fat: Amount.known(20),
                protein: Amount.known(30),
                more: 125,
                alcohol: alcohol,
              ),
            ),
          );
          // 200, 180, 120 and 125 of 625 kcal.
          expect(
            find.bySemanticsLabel(
              '32 % der Kalorien aus Kohlenhydraten, 29 % aus Fett, 19 % aus '
              'Eiweiß, 20 % aus $end',
            ),
            findsOneWidget,
          );
        }
      });

      testWidgets('${chart.name}: the chart never says 0 for a missing value', (
        tester,
      ) async {
        await pump(
          tester,
          of(
            sharesOf(
              carbs: Amount.known(5),
              fat: const Amount.unknown(),
              protein: Amount.known(5),
            ),
          ),
        );
        expect(find.bySemanticsLabel(RegExp('unbekannt')), findsOneWidget);
        expect(find.bySemanticsLabel(RegExp('0 %')), findsNothing);
      });

      for (final (language, trace, zero) in [
        ('de', 'weniger als 1 % der Kalorien aus K', '0 % aus Eiweiß'),
        ('en', 'less than 1% of the calories from c', '0% from protein'),
        ('pl', 'mniej niż 1% kalorii z węglowodanów', '0% z białka'),
      ]) {
        testWidgets(
          '${chart.name}: a little is not 0 % in the chart, $language',
          (tester) async {
            for (final little in [Amount.known(0.3), const Amount.traces()]) {
              await tester.pumpWidget(
                inApp(
                  of(
                    sharesOf(
                      carbs: little,
                      fat: Amount.known(100),
                      protein: Amount.known(0),
                    ),
                  ),
                  language: language,
                ),
              );
              expect(find.bySemanticsLabel(RegExp('^$trace')), findsOneWidget);
              // What is not in there at all stays 0.
              expect(find.bySemanticsLabel(RegExp(' $zero\$')), findsOneWidget);
            }
          },
        );
      }

      testWidgets('${chart.name}: traces of each are spoken in the chart', (
        tester,
      ) async {
        final (all, none) = (Amount.known(100), Amount.known(0));
        const traces = Amount.traces();
        for (final (carbs, fat, protein, spoken) in [
          (traces, none, all, ('weniger als 1 %', '0 %', '100 %')),
          (all, traces, none, ('100 %', 'weniger als 1 %', '0 %')),
          (none, all, traces, ('0 %', '100 %', 'weniger als 1 %')),
        ]) {
          await pump(
            tester,
            of(sharesOf(carbs: carbs, fat: fat, protein: protein)),
          );
          expect(
            find.bySemanticsLabel(
              '${spoken.$1} der Kalorien aus Kohlenhydraten, ${spoken.$2} aus '
              'Fett, ${spoken.$3} aus Eiweiß',
            ),
            findsOneWidget,
          );
        }
      });

      for (final (language, nothing, onlyTraces) in [
        (
          'de',
          'Keine Kohlenhydrate, kein Fett, kein Eiweiß',
          'Nur Spuren von Kohlenhydraten, Fett oder Eiweiß',
        ),
        (
          'en',
          'No carbs, fat or protein',
          'Only traces of carbs, fat or protein',
        ),
        (
          'pl',
          'Bez węglowodanów, tłuszczu i białka',
          'Tylko śladowe ilości węglowodanów, tłuszczu lub białka',
        ),
      ]) {
        testWidgets('${chart.name}: only traces are not nothing, $language', (
          tester,
        ) async {
          final none = Amount.known(0);
          for (final (fat, spoken) in [
            (none, nothing),
            (const Amount.traces(), onlyTraces),
          ]) {
            await tester.pumpWidget(
              inApp(
                of(sharesOf(carbs: none, fat: fat, protein: none)),
                language: language,
              ),
            );
            expect(find.bySemanticsLabel(spoken), findsOneWidget);
          }
        });
      }

      testWidgets('${chart.name}: first the shares, then each amount', (
        tester,
      ) async {
        await pump(tester, of(chiliShares));
        final spoken = [
          for (final node in tester.semantics.simulatedAccessibilityTraversal())
            node.label,
        ];
        expect(spoken.skip(spoken.length - 4), [
          startsWith('42 % der Kalorien'),
          'Kohlenhydrate\n1 g',
          'Fett\n2 g',
          'Eiweiß\n3 g',
        ]);
      });
    }

    testWidgets('a name and its amount are one', (tester) async {
      await pump(
        tester,
        const MacroNumbers(carbs: '64 g', fat: '24 g', protein: '36 g'),
      );
      expect(find.bySemanticsLabel('Eiweiß\n36 g'), findsOneWidget);
    });

    testWidgets('title, heading, row, choice and switch', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            const AppHeading('Was ist drin?'),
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
        tester.getSemantics(find.text('Was ist drin?')),
        isSemantics(label: 'Was ist drin?', isHeader: true),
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
      // The same to see.
      for (final text in ['Im Topf', '500', 'g']) {
        expect(find.text(text), findsOneWidget);
      }
      await tester.tap(find.bySemanticsLabel('Im Topf: weniger'));
      await tester.tap(find.bySemanticsLabel('Im Topf: mehr'));
      expect(taps, ['less', 'more']);
    });

    testWidgets('a change of a stepper and an error are read out', (
      tester,
    ) async {
      await pump(
        tester,
        Column(
          children: [
            AppStepper('Topf', value: '5', onLess: () {}, onMore: () {}),
            AppStepper.small(
              'Teller',
              value: '2',
              onLess: () {},
              onMore: () {},
            ),
            AppField(
              'Name',
              controller: TextEditingController(),
              error: 'Da fehlt etwas.',
            ),
          ],
        ),
      );
      for (final label in ['Topf: 5', 'Teller: 2', 'Da fehlt etwas.']) {
        expect(
          tester.getSemantics(find.bySemanticsLabel(label)),
          isSemantics(label: label, isLiveRegion: true),
        );
      }
    });

    testWidgets('a chip says whether it is selected', (tester) async {
      await pump(
        tester,
        Column(
          children: [
            AppChip('Etwas', isSelected: true, onTap: () {}),
            AppChip('Gramm', onTap: () {}),
          ],
        ),
      );
      for (final (name, isSelected) in [('Etwas', true), ('Gramm', false)]) {
        expect(
          tester.getSemantics(find.text(name)),
          isSemantics(
            label: name,
            isButton: true,
            hasSelectedState: true,
            isSelected: isSelected,
          ),
        );
      }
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
      // A search field has only its icon to see.
      await pump(
        tester,
        AppField(
          'Lebensmittel suchen',
          icon: AppIcons.search,
          controller: TextEditingController(text: 'Reis'),
        ),
      );
      expect(
        tester.getSemantics(find.byType(EditableText)),
        isSemantics(
          label: 'Lebensmittel suchen',
          value: 'Reis',
          isTextField: true,
        ),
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

    for (final (language, message) in [
      ('de', 'Die Zahl ist zu lang.'),
      ('en', 'That number is too long.'),
      ('pl', 'Ta liczba jest za długa.'),
    ]) {
      testWidgets('a number that is too long, $language', (tester) async {
        setScreen(tester, size: smallScreen, text: 2);
        await type(tester, language, '9' * 16);
        expect(typed, isA<NumberTooLong>());
        expect(find.textContaining(message), findsOneWidget);
        expect(find.byType(AppNote), findsOneWidget);
        expectNothingCutOff(tester);
      });
    }

    testWidgets('letters are explained', (tester) async {
      await type(tester, 'pl', '1/2');
      expect(typed, isA<NotANumber>());
      expect(find.textContaining('Tylko cyfry'), findsOneWidget);
    });
  });

  group('the snake draws', () {
    // 1 g of fat has 9 kcal, the others 4.
    EnergyShares shares(double carbs, double fat, double protein) => sharesOf(
      carbs: Amount.known(carbs / 4),
      fat: Amount.known(fat / 9),
      protein: Amount.known(protein / 4),
    );

    // The head stands at the right end, and most of it has its colour.
    const headSize = 300;
    int inHead(List<Offset>? pixels) =>
        (pixels ?? []).where((it) => it.dx > 260 && it.dx < 286).length;

    for (final colors in [AppColors.light, AppColors.dark]) {
      for (final onHero in [false, true]) {
        final where = '${colors.brightness.name}${onHero ? ', hero' : ''}';
        final surface = onHero ? colors.hero : colors.background;
        final (carbs, fat, protein) = onHero
            ? (colors.heroCarbs, colors.heroFat, colors.heroProtein)
            : (colors.carbs, colors.fat, colors.protein);

        /// The pixels of each colour in every picture inside [part].
        Future<List<Map<Color, List<Offset>>>> draw(
          WidgetTester tester,
          Widget part,
        ) {
          setScreen(tester, size: pictureScreen);
          return tester
              .pumpWidget(inApp(Center(child: part), colors: colors))
              .then((_) => pixels(tester, find.byWidget(part)));
        }

        testWidgets('each its own share, from tail to head, $where', (
          tester,
        ) async {
          for (final (a, b, c) in [(80.0, 15.0, 5.0), (5.0, 15.0, 80.0)]) {
            final bar = MealSnake(shares(a, b, c), onHero: onHero);
            final [seen] = await draw(tester, bar);
            final (most, least) = a > c ? (carbs, protein) : (protein, carbs);
            int count(Color color) => seen[color]!.length;
            expect(count(most), greaterThan(count(least) * 2));
            expect(count(most), greaterThan(count(fat) * 2));
            // Where the middle of each part is.
            double middle(Color color) =>
                seen[color]!.map((pixel) => pixel.dx).reduce((a, b) => a + b) /
                count(color);
            expect(middle(carbs), lessThan(middle(fat)));
            expect(middle(fat), lessThan(middle(protein)));
            // The head has no part's colour, so it adds to no share.
            final head = onHero ? colors.onHero : colors.muted;
            expect(inHead(seen[head]), greaterThan(headSize));
            expect(inHead(seen[protein]), lessThan(20));
          }
        });

        testWidgets('a whole snake in one colour without shares, $where', (
          tester,
        ) async {
          final none = Amount.known(0);
          for (final without in [
            const SharesUnknown(),
            sharesOf(carbs: none, fat: none, protein: none),
            sharesOf(carbs: const Amount.traces(), fat: none, protein: none),
          ]) {
            final bar = MealSnake(without, onHero: onHero);
            final [seen] = await draw(tester, bar);
            final snake = seen[onHero ? colors.onHero : colors.muted]!;
            expect(inHead(snake), greaterThan(headSize));
            expect(snake.length, greaterThan(headSize * 5));
            expect(seen.keys, isNot(contains(carbs)));
          }
        });

        testWidgets('dots for fat, stripes for protein, $where', (
          tester,
        ) async {
          int marks(Map<Color, List<Offset>> seen) =>
              seen[surface]?.length ?? 0;
          final snakes = <int>[];
          for (final only in [
            shares(1, 0, 0),
            shares(0, 1, 0),
            shares(0, 0, 1),
          ]) {
            final bar = MealSnake(only, onHero: onHero);
            snakes.add(marks((await draw(tester, bar)).single));
          }
          // The plain one has only its eye.
          expect(snakes[0], inInclusiveRange(1, 40));
          expect(snakes[1], greaterThan(snakes[0] + 100));
          expect(snakes[2], greaterThan(snakes[1] + 100));

          final dots = await draw(
            tester,
            MacroNumbers(
              carbs: '64 g',
              fat: '24 g',
              protein: '36 g',
              onHero: onHero,
            ),
          );
          expect(dots, hasLength(3));
          expect(dots[0].keys, contains(carbs));
          expect(dots[1].keys, contains(fat));
          expect(dots[2].keys, contains(protein));
          expect(marks(dots[0]), 0);
          expect(marks(dots[1]), greaterThan(5));
          expect(marks(dots[2]), greaterThan(marks(dots[1])));
        });
      }
    }
  });

  testWidgets('a switch shows what it is and reports what it becomes', (
    tester,
  ) async {
    for (final isOn in [false, true]) {
      final reported = <bool>[];
      await tester.pumpWidget(
        inApp(
          AppPage(
            children: [
              SwitchBox(
                'Mein Tag',
                text: 'Zählt mit',
                isOn: isOn,
                onChanged: reported.add,
              ),
            ],
          ),
        ),
      );
      Finder drawn(bool Function(Decoration) matches) => find.descendant(
        of: find.byType(SwitchBox),
        matching: find.byWidgetPredicate(
          (widget) => widget is DecoratedBox && matches(widget.decoration),
        ),
      );
      final track = drawn(
        (it) => it is ShapeDecoration && it.shape is StadiumBorder,
      );
      final knob = drawn(
        (it) => it is BoxDecoration && it.shape == BoxShape.circle,
      );
      expect(
        tester.getCenter(knob).dx - tester.getCenter(track).dx,
        isOn ? greaterThan(5) : lessThan(-5),
      );
      final trackColor =
          (tester.widget<DecoratedBox>(track).decoration as ShapeDecoration)
              .color!;
      final knobColor =
          (tester.widget<DecoratedBox>(knob).decoration as BoxDecoration)
              .color!;
      expect(
        trackColor,
        isOn ? AppColors.light.button : AppColors.light.switchOff,
      );
      expect(contrast(knobColor, trackColor), greaterThanOrEqualTo(3));
      expect(find.text('Zählt mit'), findsOneWidget);
      await tester.tap(find.byType(SwitchBox));
      expect(reported, [!isOn]);
    }
  });

  for (final text in [1.0, 2.0]) {
    for (final isSmall in [false, true]) {
      testWidgets('${isSmall ? 'small' : 'large'} stepper, text '
          '${(text * 100).round()} %: minus is less and stands first', (
        tester,
      ) async {
        setScreen(tester, size: smallScreen, text: text);
        final taps = <String>[];
        void less() => taps.add('less');
        void more() => taps.add('more');
        await tester.pumpWidget(
          inApp(
            AppPage(
              children: [
                if (isSmall)
                  AppStepper.small(
                    'Pot',
                    value: '5',
                    onLess: less,
                    onMore: more,
                  )
                else
                  AppStepper('Pot', value: '5', onLess: less, onMore: more),
              ],
            ),
          ),
        );
        Finder icon(AppIcons icon) => find.byWidgetPredicate(
          (widget) => widget is AppIcon && widget.icon == icon,
        );
        final (minus, plus) = (icon(AppIcons.minus), icon(AppIcons.plus));
        expect(tester.getCenter(minus).dx, lessThan(tester.getCenter(plus).dx));
        await tester.tap(minus);
        await tester.tap(plus);
        await tester.tap(find.bySemanticsLabel('Pot: less'));
        await tester.tap(find.bySemanticsLabel('Pot: more'));
        expect(taps, ['less', 'more', 'less', 'more']);
      });
    }
  }

  testWidgets(
    'with large text what stood side by side is one below the other',
    (tester) async {
      for (final (text, isLarge) in [(1.0, false), (1.3, false), (1.4, true)]) {
        setScreen(tester, size: pictureScreen, text: text);
        await tester.pumpWidget(
          inApp(
            AppPage(
              foot: [
                ButtonPair(
                  AppButton('One', onTap: () {}),
                  AppButton('Two', onTap: () {}),
                ),
              ],
              children: const [AppRow('Oil', value: '2 spoons')],
            ),
          ),
        );
        void expectBelow(String first, String second) {
          final one = tester.getRect(find.text(first));
          final other = tester.getRect(find.text(second));
          expect(
            isLarge ? other.top >= one.bottom : other.left >= one.right,
            isTrue,
            reason: '$first, $second at $text',
          );
        }

        expectBelow('One', 'Two');
        expectBelow('Oil', '2 spoons');
      }
    },
  );

  testWidgets('what warns has the warning colour', (tester) async {
    final (warning, ink) = (AppColors.light.warning, AppColors.light.ink);
    AppButton button(ButtonKind kind, {required bool isWarning}) => AppButton(
      '${kind.name} $isWarning',
      icon: AppIcons.bin,
      kind: kind,
      isWarning: isWarning,
      onTap: () {},
    );
    AppField field(String label, {String? error}) =>
        AppField(label, controller: TextEditingController(), error: error);
    await tester.pumpWidget(
      inApp(
        AppPage(
          children: [
            button(ButtonKind.secondary, isWarning: true),
            button(ButtonKind.quiet, isWarning: true),
            button(ButtonKind.secondary, isWarning: false),
            field('Right'),
            field('Wrong', error: 'Something is missing.'),
          ],
        ),
      ),
    );
    final buttons = find.byType(AppButton);
    expect(colorsIn(tester, buttons.at(0)), {warning});
    expect(colorsIn(tester, buttons.at(1)), {warning});
    expect(colorsIn(tester, buttons.at(2)), {ink});

    final fields = find.byType(TextField);
    expect(fields.first, isNot(paints..rrect(color: warning)));
    expect(fields.last, paints..rrect(color: warning));
    // While typing too.
    await tester.tap(fields.last);
    await tester.pumpAndSettle();
    expect(fields.last, paints..rrect(color: warning));
  });

  for (final width in [220.0, 280.0, 320.0, 390.0]) {
    for (final language in ['de', 'en', 'pl']) {
      testWidgets('names of the tabs never smaller than normal, $language, '
          '${width.round()} wide', (tester) async {
        final texts = lookupAppTexts(Locale(language));
        // As many as there can be: Recipes and My day come with M3.3 and M5.2.
        final (recipes, day) = switch (language) {
          'de' => ('Rezepte', 'Mein Tag'),
          'pl' => ('Przepisy', 'Mój dzień'),
          _ => ('Recipes', 'My day'),
        };
        for (final text in [1.0, 1.3, 2.0]) {
          setScreen(tester, size: Size(width, 640), text: text);
          for (var selected = 0; selected < 4; selected++) {
            await tester.pumpWidget(
              inApp(
                Scaffold(
                  bottomNavigationBar: AppTabs(
                    tabs: [
                      (AppIcons.pot, texts.tabCook),
                      (AppIcons.book, recipes),
                      (AppIcons.day, day),
                      (AppIcons.menu, texts.tabMore),
                    ],
                    selected: selected,
                    onSelected: (_) {},
                  ),
                ),
                language: language,
              ),
            );
            expectNothingCutOff(tester);
            expectTouchAreasAndNames(tester);
            final sizes = {
              for (final name in tester.widgetList<RichText>(
                find.byType(RichText),
              ))
                name.textScaler.scale(name.text.style!.fontSize!),
            };
            expect(sizes, hasLength(1), reason: 'text $text');
            expect(
              sizes.single,
              greaterThanOrEqualTo(14),
              reason: 'text $text',
            );
          }
        }
      });
    }
  }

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
