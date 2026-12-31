// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/open_food_facts.dart';
import 'package:macromamba/platform/barcode_camera.dart';
import 'package:macromamba/screens/scan_pages.dart';

import '../data/product_answers.dart';
import 'cook_harness.dart';

/// The way from a package to a food with a camera, a list and phone settings
/// made up here.
class ScanTester extends CookingTester {
  ScanTester(super.tester) {
    openScan = (ownFoods) => ScanPages(
      ownFoods,
      camera: ({required onCode, required onProblem}) =>
          FakeCamera(this, onCode: onCode, onProblem: onProblem),
      list: list,
      openSettings: () async {
        settingsOpened++;
        return hasSettings;
      },
    );
  }

  final list = FakeList();

  /// How many cameras are on, and how many ever were.
  var camerasOn = 0;
  var camerasMade = 0;

  /// What the camera says as soon as it is on.
  CameraProblem? problem;
  var settingsOpened = 0;
  var hasSettings = true;

  /// The one that is on.
  FakeCamera get camera => tester.widget(find.byType(FakeCamera));

  /// Holds a package in front of the camera.
  Future<void> scan(String digits) async {
    camera.onCode(digits);
    await finish();
  }

  /// A product of the list that all fits together.
  void knows(String answer, {String barcode = oatBarcode}) =>
      list.answers[barcode] = readAnswer(answer, barcode);

  Future<List<Map<String, Object?>>> rows(String table) async =>
      (await tester.runAsync(
        () =>
            store.real.select('SELECT * FROM $table WHERE deleted_at IS NULL'),
      ))!;
}

/// Only says what it was told, and what it was asked for.
class FakeList implements OpenFoodFacts {
  final answers = <String, Lookup>{};
  final asked = <String>[];

  /// If set, all answers wait for it.
  Future<void>? slowly;

  @override
  Future<Lookup> lookUp(String barcode) async {
    asked.add(barcode);
    await slowly;
    return answers[barcode] ?? const ProductMissing();
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('${invocation.memberName}');
}

class FakeCamera extends StatefulWidget {
  const FakeCamera(
    this.owner, {
    super.key,
    required this.onCode,
    required this.onProblem,
  });

  final ScanTester owner;
  final ValueChanged<String> onCode;
  final ValueChanged<CameraProblem> onProblem;

  @override
  State<FakeCamera> createState() => _FakeCameraState();
}

class _FakeCameraState extends State<FakeCamera> {
  @override
  void initState() {
    super.initState();
    widget.owner
      ..camerasOn += 1
      ..camerasMade += 1;
    if (widget.owner.problem case final problem?) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onProblem(problem);
      });
    }
  }

  @override
  void dispose() {
    widget.owner.camerasOn -= 1;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}
