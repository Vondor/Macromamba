// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/data/store_exception.dart';
import 'package:macromamba/platform/barcode_camera.dart';
import 'package:macromamba/platform/phone_settings.dart';
import 'package:macromamba/screens/amount_page.dart';
import 'package:macromamba/screens/cook_page.dart';
import 'package:macromamba/screens/food_info_page.dart';
import 'package:macromamba/screens/lookup_page.dart';
import 'package:macromamba/screens/meal_page.dart';
import 'package:macromamba/screens/my_foods_page.dart';
import 'package:macromamba/screens/own_food_form.dart';
import 'package:macromamba/screens/scan_page.dart';
import 'package:macromamba/screens/search_page.dart';
import 'package:macromamba/widgets/app_field.dart';
import 'package:material_ui/material_ui.dart';

import '../data/product_answers.dart';
import '../widgets/harness.dart';
import 'scan_harness.dart';

void main() {
  setUpAll(loadFont);

  Finder field(String label) => find.descendant(
    of: find.byWidgetPredicate((it) => it is AppField && it.label == label),
    matching: find.byType(TextField),
  );
  String typed(WidgetTester tester, String label) =>
      tester.widget<TextField>(field(label)).controller!.text;
  bool shows(String text) => find.textContaining(text).evaluate().isNotEmpty;

  testWidgets('from the package into the pot; the second time without the '
      'internet, also after a restart', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    expect(app.camerasMade, 0);
    await app.tapText('Scan a package');
    expect(find.byType(ScanPage), findsOneWidget);
    expect(app.camerasOn, 1);
    // What is sent is said before anything is.
    expect(shows('Open Food Facts'), isTrue);
    expect(app.list.asked, isEmpty);

    // No barcode of a product: the camera goes on looking.
    await app.scan('29');
    await app.scan('2900000000017');
    expect(find.byType(ScanPage), findsOneWidget);
    expect(app.list.asked, isEmpty);

    // It reads the same one many times in a second.
    final camera = app.camera;
    camera.onCode(oatBarcode);
    camera.onCode(oatBarcode);
    await app.finish();
    expect(app.list.asked, [oatBarcode]);
    expect(find.byType(LookupPage), findsOneWidget);
    expect(app.camerasOn, 0);
    expect(find.text('Oat biscuits, 300 g'), findsOneWidget);
    expect(shows('452'), isTrue);
    expect(find.text('not in the list'), findsOneWidget);
    expect(shows(openFoodFactsAddress), isTrue);
    expect(shows(openFoodFactsLicence), isTrue);
    // Nothing counts before the user has said yes.
    expect(await app.rows('product'), isEmpty);

    await app.tapText('Yes, that’s right');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.byType(LookupPage, skipOffstage: false), findsNothing);
    expect(find.text('Open Food Facts'), findsOneWidget);
    expect((await app.rows('product')).single['barcode'], oatBarcode);
    await app.type('50');
    await app.tapText('Put it in the pot');
    expect(find.byType(MealPage), findsOneWidget);
    expect(await app.stored(), ['Oat biscuits 50']);

    await app.restart();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(find.byType(AmountPage), findsOneWidget);
    expect(app.list.asked, [oatBarcode]);
    // Back at the start, not at the camera.
    await app.systemBack();
    expect(find.byType(CookPage), findsOneWidget);
    expect(app.camerasOn, 0);
  });

  testWidgets('from the search of an open meal, and found there by its name', (
    tester,
  ) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.cook({'Onion': 100});
    await app.tapText('Add a food');
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.type('50');
    await app.tapText('Put it in the pot');
    expect(find.byType(MealPage), findsOneWidget);
    expect(await app.stored(), ['Onion 100', 'Oat biscuits 50']);

    await app.tapText('Add a food');
    await app.type('biscuits');
    expect(find.text('scanned'), findsOneWidget);
    await app.tapText('Oat biscuits');
    expect(find.byType(AmountPage), findsOneWidget);
    await app.systemBack();
    await app.type('made-up thing');
    await app.tapText('Scan a package');
    expect(find.byType(ScanPage), findsOneWidget);
    await app.systemBack();
    expect(find.byType(SearchPage), findsOneWidget);
  });

  testWidgets('typing the number', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.tapText('Type the number instead');
    expect(find.byType(TypeBarcodePage), findsOneWidget);
    expect(app.camerasOn, 0);
    // Here too, for whoever has no camera.
    expect(shows('Open Food Facts'), isTrue);

    await app.tapText('Look it up');
    expect(app.list.asked, isEmpty);
    final said = <String>{};
    for (final text in ['', '29 l', '29000000', '290000000001', '29000']) {
      await app.type(text);
      final error = tester.widget<AppField>(find.byType(AppField)).error;
      expect(error, isNotNull, reason: text);
      said.add(error!);
    }
    expect(said, hasLength(4));
    await app.type('2 900000 000025');
    await app.enter();
    expect(app.list.asked, ['2900000000025']);
    expect(find.byType(LookupPage), findsOneWidget);
    // Not known: maybe it was a typing mistake.
    await app.tapText('Check the number');
    expect(typed(tester, 'Number under the lines'), '2 900000 000025');
    await app.type(oatBarcode);
    await app.tapText('Look it up');
    await app.tapText('Yes, that’s right');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.byType(TypeBarcodePage, skipOffstage: false), findsNothing);
  });

  testWidgets('the camera stops under another page and with the page', (
    tester,
  ) async {
    final app = ScanTester(tester);
    await app.start();
    await app.tapText('Scan a package');
    expect(app.camerasOn, 1);
    await app.tapText('Type the number instead');
    expect(app.camerasOn, 0);
    await app.systemBack();
    expect(app.camerasOn, 1);
    await app.tapLabel('Back');
    expect(find.byType(CookPage), findsOneWidget);
    expect(app.camerasOn, 0);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  testWidgets('after a no: the settings, typing or the search', (tester) async {
    void sendTo(AppLifecycleState state) =>
        tester.binding.handleAppLifecycleStateChanged(state);
    Future<void> awayAndBack() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        sendTo(state);
      }
      await tester.pumpAndSettle();
    }

    final app = ScanTester(tester)
      ..problem = CameraProblem.denied
      ..hasSettings = false;
    await app.start();
    await app.tapText('Scan a package');
    expect(find.text('The app may not use the camera'), findsOneWidget);
    expect((app.camerasOn, app.camerasMade), (0, 1));
    // Android is not asked again and again.
    await awayAndBack();
    expect(app.camerasMade, 1);
    await app.tapText('Open phone settings');
    expect(app.settingsOpened, 1);
    expect(shows('The settings didn’t open'), isTrue);
    await awayAndBack();
    expect(app.camerasMade, 1);

    await app.tapText('Type the number instead');
    expect(find.byType(TypeBarcodePage), findsOneWidget);
    await app.systemBack();

    // Allowed there.
    app
      ..hasSettings = true
      ..problem = null;
    await app.tapText('Open phone settings');
    await awayAndBack();
    expect((app.camerasOn, app.camerasMade), (1, 2));

    app.problem = CameraProblem.denied;
    await app.systemBack();
    await app.tapText('Scan a package');
    await app.tapText('Search the food list');
    expect(find.byType(SearchPage), findsOneWidget);
    expect(find.byType(ScanPage, skipOffstage: false), findsNothing);
  });

  testWidgets('a camera that does not work can be tried again', (tester) async {
    final app = ScanTester(tester)..problem = CameraProblem.unusable;
    await app.start();
    await app.tapText('Scan a package');
    expect(find.text('The camera doesn’t work right now'), findsOneWidget);
    expect(find.text('Open phone settings'), findsNothing);
    app.problem = null;
    await app.tapText('Try again');
    expect(app.camerasOn, 1);
  });

  testWidgets('without internet: try again, the search, or by hand', (
    tester,
  ) async {
    final app = ScanTester(tester);
    app.list.answers[oatBarcode] = const LookupFailed(LookupProblem.offline);
    await app.start();
    await app.cook({'Onion': 100});
    await app.tapText('Add a food');
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(find.text('No internet right now'), findsOneWidget);
    await app.tapText('Try again');
    expect(app.list.asked, hasLength(2));
    await app.tapText('Search the food list');
    // The one from before.
    expect(find.byType(SearchPage), findsOneWidget);
    await app.systemBack();
    expect(find.byType(MealPage), findsOneWidget);
    await app.tapText('Add a food');
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    app.knows(found());
    await app.tapText('Try again');
    expect(find.text('Is this right?'), findsOneWidget);
  });

  testWidgets('every other trouble says something of its own and leads on', (
    tester,
  ) async {
    final app = ScanTester(tester);
    await app.start();
    final titles = <String>{};
    for (final answer in [
      const ProductMissing(),
      const ProductWithoutValues(),
      for (final it in LookupProblem.values) LookupFailed(it),
    ]) {
      app.list.answers[oatBarcode] = answer;
      await app.tapText('Scan a package');
      await app.scan(oatBarcode);
      titles.add(
        tester.widget<ScanStatement>(find.byType(ScanStatement)).title,
      );
      expect(
        shows('Type it in'),
        isTrue,
        reason: 'by hand it always works: $answer',
      );
      await app.systemBack();
      expect(find.byType(CookPage), findsOneWidget);
    }
    expect(titles, hasLength(7));
  });

  testWidgets('typed in once, the package is known the next time', (
    tester,
  ) async {
    final app = ScanTester(tester);
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(find.text('We don’t know this one yet'), findsOneWidget);
    await app.tapText('Scan again');
    expect(find.byType(ScanPage), findsOneWidget);
    expect(find.byType(LookupPage, skipOffstage: false), findsNothing);
    await app.scan(oatBarcode);
    await app.tapText('Type it in');
    await app.type('My biscuits', into: field('Name'));
    await app.type('450', into: field('Calories in kcal'));
    await app.tapText('Save');
    expect(find.byType(AmountPage), findsOneWidget);
    expect((await app.rows('food')).single['barcode'], oatBarcode);
    await app.systemBack();
    expect(find.byType(CookPage), findsOneWidget);

    app.list.asked.clear();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(find.byType(AmountPage), findsOneWidget);
    expect(find.text('My biscuits'), findsOneWidget);
    expect(app.list.asked, isEmpty);
  });

  testWidgets('corrected at once, it is the user’s own and says where the rest '
      'comes from', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Correct it');
    expect(find.byType(OwnFoodForm), findsOneWidget);
    expect(typed(tester, 'Name'), 'Oat biscuits');
    expect(typed(tester, 'Fat in g'), '18');
    await app.type('17', into: field('Fat in g'));
    await app.tapText('Save');
    expect(find.byType(AmountPage), findsOneWidget);
    expect(await app.rows('product'), isEmpty);
    final row = (await app.rows('food')).single;
    expect(
      (row['barcode'], row['copied_from_source']),
      (oatBarcode, 'product'),
    );
    await app.tapLabel('Where the values come from');
    expect(shows('corrected by you'), isTrue);
    expect(shows(openFoodFactsLicence), isTrue);
  });

  testWidgets('a product in My foods: looked at, corrected, and there once', (
    tester,
  ) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    await app.tapText('Yes, that’s right');
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('My foods');
    expect(shows('scanned'), isTrue);
    await app.tapText('Oat biscuits');
    expect(find.byType(ProductInfoPage), findsOneWidget);
    expect(shows(openFoodFactsAddress), isTrue);
    await app.tapText('Correct it');
    await app.type('Better biscuits', into: field('Name'));
    await app.tapText('Save');
    expect(find.byType(MyFoodsPage), findsOneWidget);
    expect(find.text('Better biscuits'), findsOneWidget);
    expect(find.text('Oat biscuits'), findsNothing);
  });

  /// A recipe with 50 g of biscuits in it, and biscuits in the open meal.
  Future<ScanTester> withBiscuitsInARecipe(WidgetTester tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    for (final isSaved in [true, false]) {
      await app.tapText('Scan a package');
      await app.scan(oatBarcode);
      if (isSaved) await app.tapText('Yes, that’s right');
      await app.type('50');
      await app.tapText('Put it in the pot');
      if (!isSaved) break;
      await app.tapText('Save');
      await app.type('Trifle');
      await app.tapText('Save');
      await app.systemBack();
      await app.tapText('Cook');
    }
    return app;
  }

  Future<List<String>> parts(ScanTester app) async => [
    for (final it in await app.rows('recipe_ingredient'))
      '${it['food_source']}: ${it['food_name']}',
  ];

  testWidgets('correcting a product asks about recipes and changes them, as '
      'with an own food', (tester) async {
    final app = await withBiscuitsInARecipe(tester);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('My foods');
    await app.tapText('Oat biscuits');
    await app.tapText('Correct it');
    await app.type('440', into: field('Calories in kcal'));
    await app.tapText('Save');
    expect(shows('is in your open meal and 1 recipe'), isTrue);
    expect(find.text('Trifle'), findsOneWidget);
    await app.tapText('Cancel');
    expect(await parts(app), everyElement('product: Oat biscuits'));
    expect(await app.rows('food'), isEmpty);

    await app.tapText('Save');
    await app.tapText('Change it everywhere');
    expect(find.byType(MyFoodsPage), findsOneWidget);
    expect(find.text('Oat biscuits'), findsOneWidget);
    expect(await parts(app), ['own: Oat biscuits', 'own: Oat biscuits']);
    await app.systemBack();
    await app.tapText('Recipes');
    await app.tapText('Trifle');
    // Half of 440.
    expect(shows('220'), isTrue);
    await app.systemBack();
    await app.tapText('Cook');
    await app.tapText('Go on with your meal');
    expect(shows('220'), isTrue);
  });

  testWidgets('a correction as a new food leaves the product and its recipes '
      'alone', (tester) async {
    final app = await withBiscuitsInARecipe(tester);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('My foods');
    await app.tapText('Oat biscuits');
    await app.tapText('Correct it');
    await app.type('440', into: field('Calories in kcal'));
    await app.tapText('Save');
    await app.tapText('Save as a new food');
    expect(find.text('Oat biscuits'), findsOneWidget);
    expect(find.text('Oat biscuits (copy)'), findsOneWidget);
    expect(await parts(app), everyElement('product: Oat biscuits'));
    expect((await app.rows('food')).single['barcode'], isNull);
  });

  testWidgets('corrected from the pot, it is in the pot once and no edit of '
      'its own', (tester) async {
    final app = await withBiscuitsInARecipe(tester);
    await app.tapText('Oat biscuits');
    await app.tapLabel('Where the values come from');
    await app.tapText('Correct it');
    await app.type('440', into: field('Calories in kcal'));
    await app.tapText('Save');
    final writes = app.store.writes;
    await app.tapText('Change it everywhere');
    expect(app.store.writes, writes + 1);
    expect(shows('220'), isTrue);
    expect(await parts(app), ['own: Oat biscuits', 'own: Oat biscuits']);
    await app.tapLabel('Where the values come from');
    expect(shows('corrected by you'), isTrue);
  });

  testWidgets('whoever deletes a correction is told that the package counts '
      'again', (tester) async {
    final app = await withBiscuitsInARecipe(tester);
    await app.systemBack();
    await app.tapText('More');
    await app.tapText('My foods');
    await app.tapText('Oat biscuits');
    await app.tapText('Correct it');
    await app.type('Better biscuits', into: field('Name'));
    await app.tapText('Save');
    await app.tapText('Change it everywhere');
    await app.tapText('Better biscuits');
    await app.tapText('Delete');
    expect(shows('You won’t find it in the search'), isFalse);
    expect(shows('The package you scanned stays in your foods'), isTrue);
    await app.tapText('Delete');
    expect(find.text('Oat biscuits'), findsOneWidget);
  });

  testWidgets('for what the values are stands above them, and later pages say '
      'nothing false about a drink', (tester) async {
    final app = ScanTester(tester)
      ..knows(
        found(
          name: 'Oat drink',
          sets: [inputSet(nutrients(oatValues), per: '100ml')],
        ),
      );
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    final per = tester.getRect(find.textContaining('per 100 ml'));
    expect(per.bottom, lessThan(tester.getRect(find.text('Calories')).top));
    expect(
      per.bottom,
      lessThan(tester.getRect(find.text('Yes, that’s right')).top),
    );
    await app.tapText('Correct it');
    expect(find.text('From the package, per 100 ml'), findsOneWidget);
    await app.systemBack();
    await app.tapText('Yes, that’s right');
    await app.tapLabel('Where the values come from');
    expect(find.text('100 g have'), findsNothing);
    expect(find.text('100 g or 100 ml have'), findsOneWidget);
    expect(shows('counts 100 ml as 100 g'), isTrue);
    await app.tapText('Correct it');
    expect(find.text('From the package, per 100 g or 100 ml'), findsOneWidget);
    await app.tapText('Save');
    await app.tapLabel('Where the values come from');
    expect(find.text('100 g or 100 ml have'), findsOneWidget);
    await app.tapText('Change');
    expect(find.text('From the package, per 100 g or 100 ml'), findsOneWidget);
  });

  testWidgets('a name without spaces stays readable', (tester) async {
    final app = ScanTester(tester)..knows(found(name: 'x' * 100));
    await app.start(size: smallScreen);
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    final name = tester.renderObject<RenderParagraph>(
      find.descendant(
        of: find.textContaining('xxxx'),
        matching: find.byType(RichText),
      ),
    );
    final style = name.text.style!;
    expect(
      name.textScaler.scale(style.fontSize!),
      greaterThanOrEqualTo(style.fontSize! / 2),
    );
    expect(name.textScaler.scale(style.fontSize!), greaterThanOrEqualTo(12));
    expect(name.size.width, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
  });

  testWidgets('a product without a name, with strange values', (tester) async {
    final app = ScanTester(tester)
      ..knows(
        found(
          name: null,
          quantity: null,
          sets: [
            inputSet(nutrients({'fat': 60, 'proteins': 60}), per: '100ml'),
          ],
        ),
      );
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(shows(oatBarcode), isTrue);
    expect(shows('don’t fit together'), isTrue);
    expect(shows('100 ml'), isTrue);
    await app.tapText('Yes, that’s right');
    expect(find.byType(AmountPage), findsOneWidget);
  });

  testWidgets('a full phone keeps nothing and says so', (tester) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    app.store.problem = StoreProblem.diskFull;
    await app.tapText('Yes, that’s right');
    expect(find.byType(LookupPage), findsOneWidget);
    expect(await app.rows('product'), isEmpty);
    app.store.problem = null;
    await app.tapText('Yes, that’s right');
    expect(find.byType(AmountPage), findsOneWidget);
  });

  testWidgets('leaving while the list is asked is no problem', (tester) async {
    final app = ScanTester(tester)..knows(found());
    final answer = Completer<void>();
    app.list.slowly = answer.future;
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(shows('Looking it up'), isTrue);
    await app.systemBack();
    expect(find.byType(CookPage), findsOneWidget);
    answer.complete();
    await app.finish();
    expect(find.byType(CookPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what a screen reader says when the answer is there', (
    tester,
  ) async {
    final app = ScanTester(tester)..knows(found());
    await app.start();
    await app.tapText('Scan a package');
    await app.scan(oatBarcode);
    expect(
      tester.getSemantics(find.text('Oat biscuits, 300 g')),
      isSemantics(isLiveRegion: true),
    );
    expect(
      find.bySemanticsLabel(RegExp('Salt\\s+not in the list')),
      findsOneWidget,
    );
  });

  test('the settings of the phone open through Android', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('io.github.vondor.macromamba/settings');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    Object? answer = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'openAppSettings');
      expect(call.arguments, isNull);
      if (answer case final Exception error) throw error;
      return answer;
    });
    expect(await openPhoneSettings(), isTrue);
    answer = false;
    expect(await openPhoneSettings(), isFalse);
    answer = PlatformException(code: 'made up');
    expect(await openPhoneSettings(), isFalse);
    final kotlin = File(
      'android/app/src/main/kotlin/io/github/vondor/macromamba/MainActivity.kt',
    ).readAsStringSync();
    expect(kotlin, contains('"${channel.name}"'));
    expect(kotlin, contains('"openAppSettings" ->'));
  });
}
