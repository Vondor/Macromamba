// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:ui' show PictureRecorder;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/app/theme.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/food_catalogue.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/data/tables.dart';
import 'package:macromamba/domain/nutrition/amount.dart';
import 'package:macromamba/domain/nutrition/energy_shares.dart';
import 'package:macromamba/l10n/generated/app_texts.dart';
import 'package:macromamba/widgets/app_icon.dart';
import 'package:material_ui/material_ui.dart';

const smallScreen = Size(320, 640);
const pictureScreen = Size(390, 844);

/// Without this the tests measure with squares instead of letters.
Future<void> loadFont() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final file = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
  final loader = FontLoader('Figtree')
    ..addFont(Future.value(ByteData.sublistView(file)));
  await loader.load();
}

/// Sets the size of the screen and of the text, as the phone would.
void setScreen(WidgetTester tester, {required Size size, double text = 1}) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void setPhoneLanguages(WidgetTester tester, List<Locale> locales) {
  tester.platformDispatcher.localesTestValue = locales;
  addTearDown(tester.platformDispatcher.clearLocalesTestValue);
}

/// [page] with the look, the language and the texts of the app.
Widget inApp(
  Widget page, {
  AppColors colors = AppColors.light,
  String language = 'en',
}) => MaterialApp(
  debugShowCheckedModeBanner: false,
  theme: appTheme(colors),
  locale: Locale(language),
  supportedLocales: AppTexts.supportedLocales,
  localizationsDelegates: const [
    AppTexts.delegate,
    ...GlobalMaterialLocalizations.delegates,
  ],
  home: page,
);

/// The shares of a meal whose calories are those of its carbohydrates, fat and
/// protein and [more] of something else.
EnergyShares sharesOf({
  required Amount carbs,
  required Amount fat,
  required Amount protein,
  double more = 0,
  Amount alcohol = const Amount.unknown(),
}) {
  double grams(Amount amount) => amount is KnownAmount ? amount.value : 0;
  return EnergyShares.of(
    calories: Amount.known(
      grams(carbs) * 4 + grams(fat) * 9 + grams(protein) * 4 + more,
    ),
    carbs: carbs,
    fat: fat,
    protein: protein,
    alcohol: alcohol,
  );
}

/// A store that only knows settings and [rows], for tests that are not about the file.
class FakeStore implements AppDatabase {
  final settings = <SettingKey, String>{};

  /// What reading how often foods were used finds. There is no unfinished meal
  /// and no own food, product, own weight, pot, folder or target.
  List<Map<String, Object?>> rows = const [];

  /// If set, nothing can be written.
  StoreProblem? problem;

  /// If set, nothing can be read.
  StoreProblem? readProblem;

  /// If set, writing takes until this is completed.
  Completer<void>? slowly;

  @override
  Future<String?> readSetting(SettingKey key) async {
    if (readProblem case final problem?) throw StoreException(problem);
    return settings[key];
  }

  @override
  Future<void> writeSetting(SettingKey key, String value) async {
    await slowly?.future;
    if (problem case final problem?) throw StoreException(problem);
    settings[key] = value;
  }

  @override
  Future<List<Map<String, Object?>>> select(
    String sql, [
    List<Object?>? arguments,
  ]) async {
    if (readProblem case final problem?) throw StoreException(problem);
    return sql.contains("kind = 'draft'") ||
            sql.contains('FROM food') ||
            sql.contains('FROM product') ||
            sql.contains('FROM unit_weight') ||
            sql.contains('FROM pot') ||
            sql.contains('FROM target') ||
            sql.contains('FROM body_data') ||
            sql.contains('FROM folder')
        ? const []
        : rows;
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

/// Foods that never open, for tests of the app that are about something else.
Future<FoodCatalogue> noFoods(String language) =>
    Completer<FoodCatalogue>().future;

/// Every text on the screen stands completely in its place and inside the
/// screen, and no word is broken. What is too big for a fixed height fails as
/// an overflow already.
void expectNothingCutOff(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  final texts = find.byType(RichText).evaluate();
  expect(texts, isNotEmpty);
  for (final element in texts) {
    final box = element.renderObject! as RenderParagraph;
    final text = box.text.toPlainText();
    final place = MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
    expect(box.didExceedMaxLines, isFalse, reason: text);
    expect(
      box.getMinIntrinsicWidth(double.infinity),
      lessThanOrEqualTo(box.size.width + 0.5),
      reason: 'a word is broken: $text',
    );
    expect(
      box.getMaxIntrinsicHeight(box.size.width),
      lessThanOrEqualTo(box.size.height + 0.5),
      reason: 'a line is missing: $text',
    );
    expect(place.left, greaterThanOrEqualTo(0), reason: text);
    expect(place.right, lessThanOrEqualTo(screen.width + 0.5), reason: text);
  }
}

/// Everything that can be tapped is at least 48 x 48, has a spoken name and,
/// if it scrolls, can be reached.
void expectTouchAreasAndNames(WidgetTester tester) {
  var count = 0;
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.hasAction(SemanticsAction.tap) ||
        data.hasAction(SemanticsAction.focus)) {
      count++;
      final name = '${data.label}${data.tooltip}';
      expect(name.trim(), isNotEmpty, reason: '$node');
      expect(node.rect.width, greaterThanOrEqualTo(48), reason: name);
      expect(node.rect.height, greaterThanOrEqualTo(48), reason: name);
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(
    tester.binding.renderViews.single.owner!.semanticsOwner!.rootSemanticsNode!,
  );
  expect(count, greaterThan(0));
}

/// All of the [page] in front fits [smallScreen] in this [text] size, can be
/// tapped, has names and enough contrast.
Future<void> expectPageFits(
  WidgetTester tester,
  String page, {
  required double text,
}) async {
  expectNothingCutOff(tester);
  // As a very high screen, so that all of it counts, not only what is scrolled
  // into view.
  setScreen(tester, size: const Size(320, 12000), text: text);
  await tester.pumpAndSettle();
  expectNothingCutOff(tester);
  expectTouchAreasAndNames(tester);
  for (final MapEntry(key: pair, value: where) in colorPairs(tester).entries) {
    expect(
      contrast(pair.front, pair.back),
      greaterThanOrEqualTo(pair.isLargeText || pair.isIcon ? 3 : 4.5),
      reason: '$page, $where: $pair',
    );
  }
  setScreen(tester, size: smallScreen, text: text);
  await tester.pumpAndSettle();
}

/// A text or an icon on what is behind it, as they are drawn.
typedef ColorPair = ({Color front, Color back, bool isLargeText, bool isIcon});

/// All pairs on the screen, with one example of where each stands.
Map<ColorPair, String> colorPairs(WidgetTester tester) {
  final pairs = <ColorPair, String>{};
  for (final element in find.byType(RichText).evaluate()) {
    final text = (element.widget as RichText).text;
    // A Text puts its style on the outermost span.
    final style = text.style!;
    final size = style.fontSize!;
    pairs[(
      front: style.color!,
      back: _behind(element),
      // WCAG: 18 pt, or 14 pt if bold; a point is 4/3 dp.
      isLargeText:
          size >= 24 || (size >= 14 * 4 / 3 && style.fontWeight!.value >= 700),
      isIcon: false,
    )] = text
        .toPlainText();
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final style = (element.widget as EditableText).style;
    pairs[(
          front: style.color!,
          back: _behind(element),
          isLargeText: false,
          isIcon: false,
        )] =
        'text in a field';
  }
  for (final element in find.byType(AppIcon).evaluate()) {
    final icon = element.widget as AppIcon;
    pairs[(
          front: icon.color ?? element.colors.ink,
          back: _behind(element),
          isLargeText: false,
          isIcon: true,
        )] =
        icon.icon.name;
  }
  return pairs;
}

/// The colours of all texts and icons inside [part].
Set<Color> colorsIn(WidgetTester tester, Finder part) => {
  for (final text in tester.widgetList<RichText>(
    find.descendant(of: part, matching: find.byType(RichText)),
  ))
    text.text.style!.color!,
  for (final icon in tester.elementList(
    find.descendant(of: part, matching: find.byType(AppIcon)),
  ))
    (icon.widget as AppIcon).color ?? icon.colors.ink,
};

Color _behind(Element element) {
  Color? color;
  element.visitAncestorElements((ancestor) {
    color = switch (ancestor.widget) {
      Material(type: MaterialType.transparency) => null,
      Material(:final color) => color,
      ColoredBox(:final color) => color,
      DecoratedBox(decoration: BoxDecoration(:final color)) => color,
      DecoratedBox(decoration: ShapeDecoration(:final color)) => color,
      _ => null,
    };
    return color == null;
  });
  // Something half transparent would need another measurement.
  expect(color?.a, 1, reason: 'what is behind $element');
  return color!;
}

/// The contrast of WCAG 2, from 1 to 21.
double contrast(Color a, Color b) {
  final one = a.computeLuminance() + 0.05;
  final other = b.computeLuminance() + 0.05;
  return one > other ? one / other : other / one;
}

/// Where every `CustomPaint` with a painter inside [part] draws each colour,
/// pixel by pixel, apart from the half transparent ones at the edges.
Future<List<Map<Color, List<Offset>>>> pixels(
  WidgetTester tester,
  Finder part,
) async {
  final pictures = <Map<Color, List<Offset>>>[];
  final paints = find.descendant(of: part, matching: find.byType(CustomPaint));
  for (final paint in tester.widgetList<CustomPaint>(paints)) {
    final recorder = PictureRecorder();
    paint.painter!.paint(Canvas(recorder), paint.size);
    final image = recorder.endRecording().toImageSync(
      paint.size.width.ceil(),
      paint.size.height.ceil(),
    );
    final bytes = (await tester.runAsync(image.toByteData))!;
    image.dispose();
    final places = <Color, List<Offset>>{};
    final width = paint.size.width.ceil();
    for (var i = 0; i < bytes.lengthInBytes; i += 4) {
      if (bytes.getUint8(i + 3) != 255) continue;
      final color = Color.fromARGB(
        255,
        bytes.getUint8(i),
        bytes.getUint8(i + 1),
        bytes.getUint8(i + 2),
      );
      final pixel = i ~/ 4;
      (places[color] ??= []).add(
        Offset((pixel % width).toDouble(), (pixel ~/ width).toDouble()),
      );
    }
    pictures.add(places);
  }
  return pictures;
}
