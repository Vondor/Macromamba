// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/data/app_database.dart';
import 'package:macromamba/data/target_store.dart';
import 'package:macromamba/domain/targets/daily_target.dart';
import 'package:macromamba/domain/targets/energy_need.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

import 'store_helper.dart';

void main() {
  late Directory folder;
  late AppDatabase db;
  late TargetStore store;

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('macromamba-target');
    db = await openStore(folder);
    store = TargetStore(db);
  });
  tearDown(() async {
    await db.close();
    folder.deleteSync(recursive: true);
  });

  DailyTarget of(double calories) => DailyTarget(
    goal: TargetGoal.weight,
    calories: (from: calories, to: calories),
  );

  test('each day keeps its own, and the last one of a day counts', () async {
    await store.set(of(1900), from: '2026-12-29');
    await store.set(of(2000), from: '2026-12-31');
    await store.set(of(2100), from: '2026-12-31');
    expect(
      [
        for (final (day, it) in await store.readAll())
          (day, it?.calories?.from),
      ],
      [('2026-12-29', 1900.0), ('2026-12-31', 2100.0)],
    );
    await store.set(null, from: '2027-01-02');
    expect((await store.readAll()).last, ('2027-01-02', null));
  });

  test('one from a clock that was ahead does not come back', () async {
    await store.set(of(3000), from: '2027-06-01');
    await store.set(of(1900), from: '2026-12-31');
    expect(
      [
        for (final (day, it) in await store.readAll())
          (day, it?.calories?.from),
      ],
      [('2026-12-31', 1900.0), ('2027-06-01', 1900.0)],
    );
  });

  test('all of a target comes back as it was', () async {
    await store.set(
      const DailyTarget(
        goal: TargetGoal.muscle,
        isOwn: true,
        calories: (from: 3230, to: 3350),
        protein: (from: 128, to: 176),
        mealCalories: 600,
        mealProtein: 50.5,
      ),
      from: '2026-12-31',
    );
    final it = (await store.readAll()).single.$2!;
    expect((it.goal, it.isOwn), (TargetGoal.muscle, true));
    expect(it.calories, (from: 3230.0, to: 3350.0));
    expect(it.protein, (from: 128.0, to: 176.0));
    expect((it.mealCalories, it.mealProtein), (600.0, 50.5));
  });

  test('what was said about the body is one row, and can go', () async {
    const body = BodyData(
      age: 34,
      formula: EnergyFormula.women,
      heightCm: 168,
      wantedKg: 65,
      activity: DailyActivity.sitting,
      training: Training.none,
    );
    await store.set(of(1900), from: '2026-12-30', body: body);
    await store.set(
      of(2000),
      from: '2026-12-31',
      body: const BodyData(age: 35, heightCm: 168),
    );
    expect((await store.readBody()).age, 35);
    expect((await store.readBody()).wantedKg, isNull);
    expect(await db.select('SELECT id FROM body_data'), hasLength(1));
    await store.forgetBody();
    expect((await store.readBody()).isEmpty, isTrue);
    expect(await store.readAll(), hasLength(2));
  });
}
