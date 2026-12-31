// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/targets/energy_need.dart';
import 'package:macromamba/domain/targets/target_suggestion.dart';

/// The two people of the pictures.
const _woman = AboutYou(
  age: 34,
  heightCm: 168,
  formula: EnergyFormula.women,
  activity: DailyActivity.sitting,
  isPregnantOrBreastfeeding: false,
);
const _man = AboutYou(
  age: 30,
  heightCm: 182,
  formula: EnergyFormula.men,
  activity: DailyActivity.sitting,
);

AboutYou _aged(int age, {double heightCm = 182, EnergyFormula? formula}) =>
    AboutYou(
      age: age,
      heightCm: heightCm,
      formula: formula ?? EnergyFormula.men,
      activity: DailyActivity.sitting,
      isPregnantOrBreastfeeding: false,
    );

TargetAnswer _forWeight(
  AboutYou you, {
  required double? wantedKg,
  double? todayKg,
  Training? training = Training.none,
}) => suggestForWeight(
  you,
  wantedKg: wantedKg,
  todayKg: todayKg,
  training: training,
);

SuggestedTarget _target(TargetAnswer answer) => answer as SuggestedTarget;

final _refused = isA<NoSuggestion>();
final _suggested = isA<SuggestedTarget>();

Matcher _tooLow(BodyField field) =>
    isA<WeightTooLow>().having((it) => it.field, 'field', field);

Matcher _unlikely(BodyField field) =>
    isA<UnlikelyAnswer>().having((it) => it.field, 'field', field);

void main() {
  group('the examples of the pictures', () {
    test('reach a weight', () {
      final it = _target(_forWeight(_woman, wantedKg: 65));
      // 10 x 65 + 6.25 x 168 - 5 x 34 - 161 = 650 + 1050 - 170 - 161.
      expect(it.need.atRest, 1369);
      expect(it.need.perDay, closeTo(1916.6, 1e-9));
      expect(it.need.fromTheDay, closeTo(547.6, 1e-9));
      expect(it.calories, (from: 1900, to: 1900));
      expect(it.protein, isNull);
      expect(it.slimKg, isNull);
      expect(it.split, isNull);
      expect(it.outlook, isNull);
      expect(it.cautions, isEmpty);
      // A tenth of 1,916.6 to each side.
      expect(it.need.probablyFrom, closeTo(1724.94, 1e-9));
      expect(it.need.probablyTo, closeTo(2108.26, 1e-9));
    });

    test('build muscle', () {
      final it = _target(
        suggestForMuscle(_man, todayKg: 80, training: Training.medium),
      );
      // 800 + 1137.5 - 150 + 5, times 1.6.
      expect(it.need.atRest, 1792.5);
      expect(it.need.perDay, 2868);
      expect(it.calories, (from: 3230, to: 3350));
      expect(it.slimKg, 80);
      expect(it.protein, (from: 128, to: 176));
      expect(it.cautions, {TargetCaution.trainedPeople});
    });

    test('build muscle with more body fat', () {
      final it = _target(
        suggestForMuscle(_man, todayKg: 110, training: Training.medium),
      );
      expect(it.need.perDay, 3348);
      // 110 / 1.82 / 1.82 = 33.2, so nothing is added.
      expect(it.calories, (from: 3350, to: 3350));
      expect(it.noSurplus, NoSurplus.bodyFat);
      expect(it.slimKg, 83);
      expect(it.protein, (from: 133, to: 183));
      expect(it.cautions, {TargetCaution.trainedPeople});
    });

    test('lose fat, keep muscle', () {
      final it = _target(
        suggestForLean(
          _man,
          todayKg: 95,
          wantedKg: 80,
          training: Training.medium,
        ),
      );
      expect(it.need.perDay, 2868);
      expect(it.calories, (from: 2870, to: 2870));
      expect(it.slimKg, 83);
      expect(it.protein, (from: 183, to: 183));
      expect(it.outlook, isNull);
    });

    test('a slim weight of 90 kg gives 198 g', () {
      final it = _target(
        suggestForLean(
          _man,
          todayKg: 95,
          wantedKg: 80,
          training: Training.medium,
          slimKg: 90,
        ),
      );
      expect(it.slimKg, 90);
      expect(it.protein, (from: 198, to: 198));
    });
  });

  group('who gets no suggestion', () {
    /// All three goals for the same person.
    List<TargetAnswer> all(AboutYou you) => [
      _forWeight(you, wantedKg: 80),
      suggestForMuscle(you, todayKg: 80, training: Training.low),
      suggestForLean(you, todayKg: 85, wantedKg: 80, training: Training.low),
    ];

    test('17 years no, 18 yes', () {
      expect(all(_aged(17)), everyElement(isA<TooYoung>()));
      expect(all(_aged(0)), everyElement(isA<TooYoung>()));
      expect(all(_aged(18)), everyElement(_suggested));
    });

    test('an age that is none', () {
      expect(all(_aged(100)), everyElement(_suggested));
      expect(all(_aged(101)), everyElement(_unlikely(BodyField.age)));
      expect(all(_aged(-1)), everyElement(_unlikely(BodyField.age)));
    });

    test('pregnant or breastfeeding, whatever formula', () {
      for (final formula in EnergyFormula.values) {
        final you = AboutYou(
          age: 30,
          heightCm: 175,
          formula: formula,
          activity: DailyActivity.sitting,
          isPregnantOrBreastfeeding: true,
        );
        expect(all(you), everyElement(isA<PregnantOrBreastfeeding>()));
      }
    });

    test('both are known before the other questions are answered', () {
      expect(const AboutYou(age: 17).refusal, isA<TooYoung>());
      expect(
        const AboutYou(isPregnantOrBreastfeeding: true).refusal,
        isA<PregnantOrBreastfeeding>(),
      );
      expect(_man.refusal, isNull);
    });
  });

  test('what was not answered is asked for and never assumed', () {
    expect((const AboutYou().refusal! as MissingAnswers).fields, {
      BodyField.age,
      BodyField.height,
      BodyField.formula,
      BodyField.activity,
    });
    const unanswered = AboutYou(
      age: 34,
      heightCm: 168,
      formula: EnergyFormula.women,
      activity: DailyActivity.sitting,
    );
    expect((unanswered.refusal! as MissingAnswers).fields, {
      BodyField.pregnancy,
    });
    Set<BodyField> missing(TargetAnswer answer) =>
        (answer as MissingAnswers).fields;
    expect(missing(_forWeight(_woman, wantedKg: null, training: null)), {
      BodyField.weightWanted,
      BodyField.training,
    });
    expect(missing(suggestForMuscle(_man, todayKg: null, training: null)), {
      BodyField.weightToday,
      BodyField.training,
    });
    expect(
      missing(
        suggestForLean(_man, todayKg: null, wantedKg: null, training: null),
      ),
      {BodyField.weightToday, BodyField.weightWanted, BodyField.training},
    );
  });

  group('the normal range', () {
    test('at 168 cm it begins at 52.2144 kg', () {
      final refused = _forWeight(_woman, wantedKg: 52.2) as WeightTooLow;
      expect(refused.field, BodyField.weightWanted);
      expect(refused.rangeFromKg, closeTo(52.2144, 1e-9));
      // 52, as the range is shown, is still below it.
      expect(refused.lowestTaken, 53);
      expect(_forWeight(_woman, wantedKg: 52), _refused);
      expect(_forWeight(_woman, wantedKg: 52.3), _suggested);
      expect(_forWeight(_woman, wantedKg: 53), _suggested);
    });

    test('exactly on the border is within it', () {
      // 18.5 x 1.8 x 1.8 = 59.94 and 18.5 x 2 x 2 = 74.
      expect(_forWeight(_aged(30, heightCm: 180), wantedKg: 59.94), _suggested);
      final tall = _aged(30, heightCm: 200);
      expect(_forWeight(tall, wantedKg: 74), _suggested);
      final below = _forWeight(tall, wantedKg: 73.9) as WeightTooLow;
      expect(below.lowestTaken, 74);
    });

    test("today's weight counts for people who train", () {
      final tall = _aged(30, heightCm: 200);
      TargetAnswer muscle(double kg) =>
          suggestForMuscle(tall, todayKg: kg, training: Training.low);
      TargetAnswer lean(double today, double wanted) => suggestForLean(
        tall,
        todayKg: today,
        wantedKg: wanted,
        training: Training.low,
      );
      expect(muscle(73.9), _tooLow(BodyField.weightToday));
      expect(muscle(74), _suggested);
      expect(lean(73.9, 73), _tooLow(BodyField.weightToday));
      expect(lean(80, 73.9), _tooLow(BodyField.weightWanted));
      expect(lean(80, 74), _suggested);
    });

    test('losing fat never leads upwards', () {
      TargetAnswer lean(double wanted) => suggestForLean(
        _man,
        todayKg: 80,
        wantedKg: wanted,
        training: Training.low,
      );
      expect(lean(80), _suggested);
      expect(lean(80.1), isA<WantedAboveToday>());
    });
  });

  test('training counts for every goal, and as often as the source says', () {
    // 25 years, 170 cm, 54 kg: 540 + 1062.5 - 125 - 161 = 1,316.5 at rest.
    final you = _aged(25, heightCm: 170, formula: EnergyFormula.women);
    double need(Training it) =>
        _target(_forWeight(you, wantedKg: 54, training: it)).need.perDay;
    expect(need(Training.none), closeTo(1843.1, 1e-9));
    expect(need(Training.low), closeTo(1974.75, 1e-9));
    expect(need(Training.medium), closeTo(2106.4, 1e-9));
    expect(need(Training.high), closeTo(2238.05, 1e-9));
    final often = _target(
      _forWeight(you, wantedKg: 54, todayKg: 54, training: Training.high),
    );
    expect(often.calories, (from: 2200, to: 2200));
    expect(often.cautions, {TargetCaution.trainedPeople});
  });

  test('calories are added for muscle only where they help', () {
    // 200 cm: BMI 30 is 120 kg and BMI 25 is 100 kg.
    final tall = _aged(30, heightCm: 200);
    SuggestedTarget at(double kg, [Training training = Training.low]) =>
        _target(suggestForMuscle(tall, todayKg: kg, training: training));
    expect(at(100).cautions, {TargetCaution.trainedPeople});
    // 1199 + 1250 - 150 + 5 = 2,304 at rest, times 1.5 is 3,456.
    final below = at(119.9);
    expect(below.noSurplus, isNull);
    expect(below.calories, (from: 3820, to: 3940));
    expect(below.cautions, contains(TargetCaution.surplusMaybeNotNeeded));
    final from = at(120);
    expect(from.noSurplus, NoSurplus.bodyFat);
    expect(from.calories, (from: 3460, to: 3460));
    expect(from.cautions, {TargetCaution.trainedPeople});
    // 800 + 1250 - 150 + 5 = 1,905, times 1.4 is 2,667.
    final without = at(80, Training.none);
    expect(without.noSurplus, NoSurplus.noTraining);
    expect(without.calories, (from: 2670, to: 2670));
  });

  group('too few calories', () {
    // 78 years, 150 cm, sitting. Women: (10 x kg + 937.5 - 390 - 161) x 1.4
    // is 1,199.1 at 47 kg and 1,200.5 at 47.1 kg.
    final woman = _aged(78, heightCm: 150, formula: EnergyFormula.women);
    final man = _aged(78, heightCm: 150);

    test('to lose weight', () {
      final refused =
          _forWeight(woman, wantedKg: 47, todayKg: 47.1) as TooFewCalories;
      expect(refused.leastCalories, 1200);
      expect(_target(_forWeight(woman, wantedKg: 47.1, todayKg: 60)).calories, (
        from: 1200,
        to: 1200,
      ));
      // Men: + 5 instead of - 161 gives 1,498.7 at 51.8, 1,500.1 at 51.9 kg.
      final least = _forWeight(man, wantedKg: 51.8, todayKg: 60);
      expect((least as TooFewCalories).leastCalories, 1500);
      expect(_forWeight(man, wantedKg: 51.9, todayKg: 60), _suggested);
    });

    test('not for staying or gaining, and it asks which it is', () {
      expect(_forWeight(woman, wantedKg: 47, todayKg: 47), _suggested);
      expect(_forWeight(woman, wantedKg: 47, todayKg: 45), _suggested);
      final open = _forWeight(woman, wantedKg: 47) as MissingAnswers;
      expect(open.fields, {BodyField.weightToday});
      expect(_forWeight(woman, wantedKg: 47.1), _suggested);
      // (420 + 386.5) x 1.4 = 1,129 without training, x 1.5 = 1,210 with it.
      TargetAnswer lean(double today) => suggestForLean(
        woman,
        todayKg: today,
        wantedKg: 42,
        training: Training.none,
      );
      expect(lean(42), _suggested);
      expect(lean(43), isA<TooFewCalories>());
    });

    test('so few that they belong into medical care, for everybody', () {
      // 100 years, 130 cm: (10 x kg + 812.5 - 500 - 161) x 1.4 is 799.4 at
      // 41.95 kg and 800.1 at 42 kg.
      final small = _aged(100, heightCm: 130, formula: EnergyFormula.women);
      for (final today in [null, 41.95]) {
        final refused = _forWeight(small, wantedKg: 41.95, todayKg: today);
        expect((refused as TooFewCalories).leastCalories, 800);
      }
      expect(_forWeight(small, wantedKg: 42, todayKg: 42), _suggested);
    });

    test('for muscle with what is added', () {
      // (420 + 386.5) x 1.4 = 1,129.1, and x 1.5 = 1,209.75 + 360.
      TargetAnswer muscle(Training training, [double kg = 42]) =>
          suggestForMuscle(woman, todayKg: kg, training: training);
      expect(muscle(Training.none), isA<TooFewCalories>());
      expect(_target(muscle(Training.low)).calories.from, 1570);
      // Men: (420 + 552.5) x 1.5 = 1,458.75 alone would be too few.
      final it = suggestForMuscle(man, todayKg: 42, training: Training.low);
      expect(_target(it).calories, (from: 1820, to: 1940));
    });
  });

  test('numbers that must be a slip', () {
    final height = _unlikely(BodyField.height);
    // Metres instead of centimetres.
    for (final cm in [1.82, 0.0, -182.0, 129.9, 230.1, double.nan]) {
      expect(_aged(30, heightCm: cm).refusal, height, reason: '$cm');
    }
    expect(_aged(30, heightCm: 130).refusal, isNull);
    expect(_aged(30, heightCm: 230).refusal, isNull);

    for (final kg in [0.0, -80.0, 29.9, 300.1, double.infinity, double.nan]) {
      expect(
        _forWeight(_man, wantedKg: kg),
        _unlikely(BodyField.weightWanted),
        reason: '$kg',
      );
      final today = _unlikely(BodyField.weightToday);
      expect(_forWeight(_man, wantedKg: 80, todayKg: kg), today);
      expect(
        suggestForMuscle(_man, todayKg: kg, training: Training.low),
        today,
      );
    }
    final small = _aged(30, heightCm: 130);
    expect(_forWeight(small, wantedKg: 30), _tooLow(BodyField.weightWanted));
    expect(_forWeight(_man, wantedKg: 300), _suggested);
  });

  group('slim weight', () {
    int suggested(double kg) => suggestedSlimWeight(todayKg: kg, heightCm: 182);

    test("is today's up to the top of the normal range", () {
      // 25 x 1.82 x 1.82 = 82.81.
      expect(suggested(80), 80);
      expect(suggested(82.4), 82);
      expect(suggested(82.9), 83);
      expect(suggested(95), 83);
      expect(suggested(300), 83);
    });

    test('can be changed within reason', () {
      TargetAnswer muscle(double slim) => suggestForMuscle(
        _man,
        todayKg: 95,
        training: Training.low,
        slimKg: slim,
      );
      // 18.5 x 1.82 x 1.82 = 61.28.
      expect(muscle(61.9), _unlikely(BodyField.slimWeight));
      expect(muscle(62), _suggested);
      expect(muscle(95), _suggested);
      // 30 x 1.82 x 1.82 = 99.4, so here today's weight is the limit.
      final above = muscle(95.1) as SlimWeightTooHigh;
      expect((above.highest, above.limit), (95, SlimLimit.today));
    });

    test("may be exactly today's, which 177 lb are not in whole kg", () {
      TargetAnswer muscle(double slim, {double today = 80.29}) =>
          suggestForMuscle(
            _man,
            todayKg: today,
            training: Training.low,
            slimKg: slim,
          );
      expect(_target(muscle(80.29)).slimKg, 80);
      expect((muscle(80.3) as SlimWeightTooHigh).limit, SlimLimit.today);
      // The height goes first: 30 x 1.82 x 1.82 = 99.4.
      expect(
        (muscle(99.8, today: 99.8) as SlimWeightTooHigh).limit,
        SlimLimit.height,
      );
    });

    test('goes no further than the height allows', () {
      // 30 x 1.6 x 1.6 = 76.8.
      TargetAnswer lean(double slim) => suggestForLean(
        _aged(55, heightCm: 160, formula: EnergyFormula.women),
        todayKg: 110,
        wantedKg: 60,
        training: Training.low,
        slimKg: slim,
      );
      for (final kg in [76.1, 110.0]) {
        final above = lean(kg) as SlimWeightTooHigh;
        expect((above.highest, above.limit), (76, SlimLimit.height));
      }
      final it = _target(lean(76));
      expect(it.protein, (from: 167, to: 167));
      expect(it.split, isNotNull);
    });

    test('what the app suggests can always be kept', () {
      // Just above the lower border, where the whole number is below it.
      for (final kg in [52.3, 52.5, 60.4, 60.5, 70.6]) {
        final slim = suggestedSlimWeight(todayKg: kg, heightCm: 168);
        final kept = suggestForMuscle(
          _woman,
          todayKg: kg,
          training: Training.low,
          slimKg: slim.toDouble(),
        );
        expect(_target(kept).slimKg, slim);
      }
    });
  });

  test('cautions begin and end where they should', () {
    Set<TargetCaution> at(int age) =>
        _target(_forWeight(_aged(age), wantedKg: 80)).cautions;
    const outside = {TargetCaution.ageOutsideFormula};
    expect(at(18), outside);
    expect(at(19), isEmpty);
    expect(at(78), isEmpty);
    expect(at(79), outside);

    // Sitting and training once or twice is 1.5, so 50 kg are 750 kcal.
    Set<TargetCaution> from(double kg) => _target(
      suggestForLean(_man, todayKg: kg, wantedKg: 80, training: Training.low),
    ).cautions;
    expect(from(130), {TargetCaution.trainedPeople});
    expect(from(130.1), contains(TargetCaution.largeStep));
  });

  test('how the weight may follow', () {
    SuggestedTarget from(double? today) =>
        _target(_forWeight(_woman, wantedKg: 65, todayKg: today));
    final outlook = from(80).outlook!;
    expect(outlook.wantedKg, 15);
    // 15 kg x 10 kcal x 1.4 = 210 kcal = 878.64 kJ, and 100 kJ are 1 kg.
    expect(outlook.likelyKg, closeTo(8.7864, 1e-9));
    expect(outlook.yearsToHalf, 1);
    expect(outlook.yearsToMost, 3);
    // Today's weight changes no number.
    expect(from(80).calories, from(null).calories);

    // The rule is for people who are overweight: from 70.56 kg at 168 cm.
    expect(from(70.5).outlook, isNull);
    expect(from(70.56).outlook, isNotNull);
    // Not for gaining or staying.
    expect(from(65).outlook, isNull);
    // Nor for people who train.
    final trained = _forWeight(
      _woman,
      wantedKg: 65,
      todayKg: 80,
      training: Training.low,
    );
    expect(_target(trained).outlook, isNull);
    expect(from(55).outlook, isNull);
    final staying = _forWeight(_woman, wantedKg: 80, todayKg: 80);
    expect(_target(staying).outlook, isNull);
  });

  test('an example for the split', () {
    final muscle = _target(
      suggestForMuscle(_man, todayKg: 80, training: Training.medium),
    ).split!;
    // The middle: 3,290 kcal and 152 g. 30 % of it are 987 kcal = 109.7 g of
    // fat; 3,290 - 608 - 990 = 1,692 kcal are left = 423 g.
    expect((muscle.protein, muscle.fat, muscle.carbs), (152, 110, 423));
  });

  test('for anybody the answers hang together', () {
    final random = Random(505);
    double kg(double from, double to) =>
        ((from + random.nextDouble() * (to - from)) * 10).round() / 10;
    var suggestions = 0;
    for (var i = 0; i < 20000; i++) {
      final formula = EnergyFormula.values[random.nextInt(2)];
      final activity = DailyActivity.values[random.nextInt(3)];
      final training = Training.values[random.nextInt(4)];
      AboutYou person(int age, double heightCm) => AboutYou(
        age: age,
        heightCm: heightCm,
        formula: formula,
        activity: activity,
        isPregnantOrBreastfeeding: false,
      );
      final age = 18 + random.nextInt(82);
      final height = 130.0 + random.nextInt(100);
      final you = person(age, height);
      final today = kg(30, 300), wanted = kg(30, 300);
      final chosen = kg(30, 300);
      final losing = formula == EnergyFormula.women ? 1200 : 1500;

      final weight = _forWeight(
        you,
        wantedKg: wanted,
        todayKg: today,
        training: training,
      );
      final answers = [
        weight,
        suggestForMuscle(you, todayKg: today, training: training),
        suggestForLean(
          you,
          todayKg: today,
          wantedKg: wanted,
          training: training,
        ),
        suggestForLean(
          you,
          todayKg: today,
          wantedKg: wanted,
          training: training,
          slimKg: chosen,
        ),
      ];
      expect(answers, everyElement(isNot(isA<ProteinDoesNotFit>())));
      for (final it in answers.whereType<SuggestedTarget>()) {
        suggestions++;
        // Rounding crosses no limit.
        final isLosing = it.goal == TargetGoal.muscle || wanted < today;
        expect(it.calories.from, greaterThanOrEqualTo(isLosing ? losing : 800));
        expect(it.calories.to, greaterThanOrEqualTo(it.calories.from));
        expect(it.need.probablyFrom, lessThan(it.need.perDay));
        expect(it.need.probablyTo, greaterThan(it.need.perDay));
        final protein = it.protein;
        if (protein == null) {
          expect(it.goal, TargetGoal.weight);
          continue;
        }
        expect(it.slimKg, lessThanOrEqualTo(today + 0.5));
        expect(protein.from / it.slimKg!, greaterThan(1.58));
        expect(protein.to / it.slimKg!, lessThan(2.22));
        final split = it.split!;
        final middle = (it.calories.from + it.calories.to) / 2;
        expect(split.calories, closeTo(middle, 2));
        expect(split.fat * 9 / middle, inInclusiveRange(0.29, 0.31));
        expect(split.carbs, isNonNegative);
      }

      // Who weighs, measures, moves or trains more never needs less, and who
      // is older never more.
      double use(
        AboutYou it,
        double kg, {
        DailyActivity? day,
        Training? sport,
      }) => EnergyNeed.of(
        formula: formula,
        age: it.age!,
        heightCm: it.heightCm!,
        weightKg: kg,
        activity: day ?? activity,
        training: sport ?? Training.none,
      ).perDay;
      final now = use(you, today);
      expect(use(you, today + 0.1), greaterThan(now));
      expect(use(person(age, height + 1), today), greaterThan(now));
      expect(use(person(age + 1, height), today), lessThan(now));
      expect(use(you, today, sport: Training.low), greaterThan(now));
      expect(
        use(you, today, day: DailyActivity.physical),
        greaterThanOrEqualTo(now),
      );
      if (weight case SuggestedTarget(:final calories)) {
        final heavier = _forWeight(
          you,
          wantedKg: min(wanted + 5, 300),
          todayKg: min(today + 5, 300),
          training: training,
        );
        expect(
          _target(heavier).calories.from,
          greaterThanOrEqualTo(calories.from),
        );
        if (weight.outlook case final it?) {
          expect(it.likelyKg, isPositive);
          expect(it.likelyKg, lessThan(it.wantedKg));
        }
      }
      // The number that a refusal offers is taken.
      if (weight case WeightTooLow(:final lowestTaken)) {
        final next = _forWeight(you, wantedKg: lowestTaken.toDouble());
        expect(next, isNot(isA<WeightTooLow>()));
      }
    }
    expect(suggestions, greaterThan(20000));
  });
}
