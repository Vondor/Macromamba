// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:macromamba/app/meal_chart.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_box.dart';
import 'package:macromamba/widgets/app_buttons.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:macromamba/widgets/app_page.dart';
import 'package:macromamba/widgets/app_rows.dart';
import 'package:macromamba/widgets/app_stepper.dart';
import 'package:macromamba/widgets/app_tabs.dart';
import 'package:macromamba/widgets/app_text.dart';
import 'package:macromamba/widgets/meal_bar.dart';
import 'package:macromamba/widgets/meal_chart_view.dart';

import 'harness.dart';

/// One portion of the chili of docs/BUILD_PLAN.md section 6.
final chiliShares = sharesOf(
  carbs: Amount.known(63.8125),
  fat: Amount.known(23.6625),
  protein: Amount.known(36.4675),
);

/// The same portion with a glass of dry wine in it.
final wineShares = sharesOf(
  carbs: Amount.known(63.8125),
  fat: Amount.known(23.6625),
  protein: Amount.known(36.4675),
  more: 130,
  alcohol: Amount.known(18),
);

/// All shared parts in all their forms. Only for tests, so the texts that are
/// not the app's own stand here.
class PartsPage extends StatefulWidget {
  const PartsPage({super.key});

  @override
  State<PartsPage> createState() => _PartsPageState();
}

class _PartsPageState extends State<PartsPage> {
  final _name = TextEditingController(text: 'Chili con carne');
  final _search = TextEditingController();
  final _wrong = TextEditingController();
  var _isOn = false;
  var _tab = 3;

  @override
  void dispose() {
    _name.dispose();
    _search.dispose();
    _wrong.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final texts = AppTexts.of(context);
    void nothing() {}
    return AppPage(
      title: 'Alle Teile',
      subtitle: 'Nur für die Tests',
      onBack: nothing,
      action: IconAction(AppIcons.plus, label: 'Neu', onTap: nothing),
      foot: [
        ButtonPair(
          AppButton('Zutat', kind: ButtonKind.secondary, onTap: nothing),
          AppButton('Speichern', onTap: nothing),
        ),
        AppButton('Nicht speichern', kind: ButtonKind.quiet, onTap: nothing),
        AppButton('Mehr dazu', kind: ButtonKind.link, onTap: nothing),
      ],
      children: [
        const AppHeading('Wie viel kommt in den Topf?'),
        const AppText(
          'Such dir aus, was in den Topf kommt.',
          AppTextStyle.body,
        ),
        AppBox(
          isHero: true,
          children: [
            AppText(
              'Eine von 4 Portionen hat',
              AppTextStyle.note,
              color: context.colors.onHero,
            ),
            AppText(
              '628',
              AppTextStyle.heroNumber,
              color: context.colors.onHero,
            ),
            MealSnake(chiliShares, onHero: true),
            const MacroNumbers(
              carbs: '64 g',
              fat: '24 g',
              protein: '36 g',
              onHero: true,
            ),
          ],
        ),
        const Align(child: AppSign()),
        for (final chart in MealChart.values) ...[
          AppBox(
            isHero: true,
            children: [
              MealChartView(
                chart,
                shares: chiliShares,
                carbs: '64 g',
                fat: '24 g',
                protein: '36 g',
              ),
            ],
          ),
          AppBox(
            isHero: true,
            children: [
              MealChartView(
                chart,
                shares: wineShares,
                carbs: '64 g',
                fat: '24 g',
                protein: '36 g',
                alcohol: '18 g',
              ),
            ],
          ),
          AppBox(
            isHero: true,
            children: [
              MealChartView(
                chart,
                shares: const SharesUnknown(),
                carbs: texts.atLeast('64 g'),
                fat: texts.unknown,
                protein: '36 g',
              ),
            ],
          ),
        ],
        MealSnake(chiliShares),
        MacroNumbers(
          carbs: texts.atLeast('64 g'),
          fat: texts.unknown,
          protein: '36 g',
        ),
        const MealSnake(SharesUnknown()),
        AppBox(
          onTap: nothing,
          children: [
            const AppText('Weiter mit deinem Essen', AppTextStyle.boxTitle),
            AppText(
              '3 Zutaten, 1.412 kcal bis jetzt',
              AppTextStyle.note,
              color: context.colors.muted,
            ),
          ],
        ),
        SwitchBox(
          'Ich trainiere und zähle genau',
          text: 'Zeigt zuerst Eiweiß und Gramm',
          isOn: _isOn,
          onChanged: (isOn) => setState(() => _isOn = isOn),
        ),
        SwitchBox('Mein Tag', isOn: true, onChanged: (_) {}),
        AppStepper(
          'Im Topf',
          value: '500',
          unit: 'g',
          onLess: nothing,
          onMore: nothing,
        ),
        AppStepper.small(
          'Wie viele Portionen?',
          value: '14',
          onLess: nothing,
          onMore: nothing,
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AppChip('Etwas', isSelected: true, onTap: nothing),
            AppChip('1 Teelöffel', onTap: nothing),
            AppChip('Gramm', onTap: nothing),
          ],
        ),
        AppField('Wie heißt das Rezept?', controller: _name),
        AppField(
          'Lebensmittel suchen',
          icon: AppIcons.search,
          hint: 'Butter, Reis …',
          controller: _search,
        ),
        AppField(
          'Mit einem Fehler',
          controller: _wrong,
          error: texts.numberInvalid,
        ),
        NumberField('Gewicht in g', initialValue: 0.7, onChanged: (_) {}),
        Column(
          children: [
            AppRow(
              'Meine Lebensmittel',
              text: '4 Stück',
              icon: AppIcons.apple,
              onTap: nothing,
            ),
            const AppRow('Rapsöl', value: '2 Esslöffel'),
            AppRow(
              'Kräuterbutter',
              text: '690 kcal pro 100 g',
              trailing: const AppTag('von dir'),
              onTap: nothing,
            ),
            const AppRow(
              'Hähnchen mit Reis',
              trailing: AppTag('noch 9 übrig', isHighlighted: true),
              isLast: true,
            ),
            ChoiceRow('Deutsch', isSelected: true, onTap: nothing),
            ChoiceRow('Polski', isSelected: false, onTap: nothing),
            ChoiceRow(
              'Mit einem Bild',
              preview: MealSnake(chiliShares),
              isSelected: true,
              onTap: nothing,
            ),
          ],
        ),
        const AppNote('Wasser kommt dazu oder verdampft.'),
        const AppNote(
          'Das Handy ist voll.',
          icon: AppIcons.warning,
          isWarning: true,
        ),
        AppButton(
          'Verpackung scannen',
          icon: AppIcons.barcode,
          kind: ButtonKind.secondary,
          onTap: nothing,
        ),
        AppButton(
          'Herausnehmen',
          icon: AppIcons.bin,
          kind: ButtonKind.secondary,
          isWarning: true,
          onTap: nothing,
        ),
        const AppIcon(AppIcons.warning, size: 64, label: 'Achtung'),
        AppTabs(
          tabs: [
            (AppIcons.pot, texts.tabCook),
            const (AppIcons.book, 'Rezepte'),
            const (AppIcons.day, 'Mein Tag'),
            (AppIcons.menu, texts.tabMore),
          ],
          selected: _tab,
          onSelected: (index) => setState(() => _tab = index),
        ),
      ],
    );
  }
}
