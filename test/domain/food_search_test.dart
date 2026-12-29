// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:macromamba/domain/food_search.dart';

/// The rules of the order, each with a few foods made up for it.
void main() {
  List<String> find(
    String text,
    List<SearchableFood> foods, {
    String language = 'de',
  }) => FoodSearch(foods, language: language).find(text).codes;

  SearchableFood food(
    String code,
    String original, {
    String? name,
    List<String> everyday = const [],
    bool isStaple = false,
    bool hasMisleadingName = false,
  }) => SearchableFood(
    code: code,
    originalName: original,
    name: name,
    everydayNames: everyday,
    isStaple: isStaple,
    hasMisleadingName: hasMisleadingName,
  );

  test('what was done to a food puts it behind the plain one', () {
    // The plain one has the longer name, so length alone does not do it.
    for (final done in [
      'gekocht',
      'gebraten',
      'tiefgefroren',
      'Konserve',
      'getrocknet',
      'Pulver',
    ]) {
      expect(find('Rübe', [food('B1', 'Rübe $done'), food('B2', _plain)]), [
        'B2',
        'B1',
      ], reason: done);
    }
  });

  test('dishes and cakes come behind the ingredient', () {
    for (final kind in ['X', 'Y', 'D']) {
      expect(find('Rübe', [food('${kind}1', _plain), food('G2', _plain)]), [
        'G2',
        '${kind}1',
      ], reason: kind);
    }
  });

  test('a staple comes first if the letters fit several foods', () {
    final foods = [
      food('G1', 'A', everyday: ['chicory']),
      food('V1', 'B', everyday: ['chicken'], isStaple: true),
    ];
    expect(find('chic', foods, language: 'en'), ['V1', 'G1']);
  });

  test('two swapped letters are forgiven, two mistakes are not', () {
    final foods = [food('G1', 'Zwiebel roh')];
    for (final text in ['Zweibel', 'Zwieble', 'Zwibel', 'Zwiepel']) {
      expect(find(text, foods), ['G1'], reason: text);
    }
    expect(find('Zewible', foods), isEmpty);
    // Short words have to be there as a whole.
    expect(find('Slaz', [food('R1', 'Salz')]), ['R1']);
  });

  test('a few letters are not the start of another word', () {
    final foods = [food('R1', 'X', name: 'Curing salt')];
    expect(find('cumin', foods, language: 'en'), isEmpty);
    expect(find('curing', foods, language: 'en'), ['R1']);
  });

  test('letters inside of a word are only a guess', () {
    final search = FoodSearch([
      food('F1', 'A', everyday: ['gruszka']),
    ], language: 'pl');
    expect(search.find('uszka').isGuess, isTrue);
    expect(search.find('grusz').isGuess, isFalse);
  });

  test('a letter over and over is not a word', () {
    final foods = [
      food('A1', 'Ananas roh'),
      food('A2', 'Vitamin A'),
      food('A3', 'Aal roh'),
    ];
    expect(find('a' * 200, foods), isEmpty);
    expect(find('aaaa', foods), isEmpty);
  });

  test('Polish cases find the word itself', () {
    final foods = [
      food('K1', 'A', everyday: ['ziemniaki']),
      food('S1', 'B', everyday: ['cukier']),
      food('G1', 'C', everyday: ['ogórek']),
      food('R1', 'D', everyday: ['ocet']),
      food('G2', 'E', everyday: ['marchew']),
    ];
    for (final (text, code) in [
      ('ziemniaków', 'K1'),
      ('ziemniakami', 'K1'),
      ('cukru', 'S1'),
      ('ogórka', 'G1'),
      ('octu', 'R1'),
      ('marchwi', 'G2'),
    ]) {
      expect(find(text, foods, language: 'pl'), [code], reason: text);
    }
  });

  test('words that say nothing about the food are not required', () {
    final foods = [
      food('G1', 'A', name: 'Basil raw', everyday: ['basil']),
      food('X1', 'B', name: 'Egg pasta with fresh basil'),
    ];
    for (final text in ['fresh basil', 'chopped basil', 'organic basil']) {
      expect(find(text, foods, language: 'en').first, 'G1', reason: text);
    }
    expect(find('smoked basil', foods, language: 'en'), isEmpty);
  });

  test('all everyday names of a food count together', () {
    final foods = [
      food('M1', 'A', everyday: ['Gouda', 'Käse']),
      food('M2', 'B', everyday: ['Brie', 'Käse']),
    ];
    expect(find('gouda käse', foods), ['M1']);
    expect(find('käse brie', foods), ['M2']);
  });

  group('amounts', () {
    final foods = [
      food('C1', 'Mehl, Type 405', everyday: ['Mehl']),
      food('C2', 'Mehl, Type 550', everyday: ['Mehl Type 550']),
      food('M1', 'Milch 3,5 % Fett', everyday: ['Milch']),
      food('M2', 'Milch 1,5 % Fett', everyday: ['fettarme Milch']),
      food('G1', 'Zwiebel roh', everyday: ['Zwiebel']),
    ];

    test('beside the food do not matter', () {
      for (final (text, code) in [
        ('500g mehl', 'C1'),
        ('500 g Mehl', 'C1'),
        ('Mehl 500g', 'C1'),
        ('0,5 l Milch', 'M1'),
        ('2 EL Mehl', 'C1'),
        ('3 Zwiebeln', 'G1'),
        ('½ Zwiebel', 'G1'),
        ('1/2 Zwiebel', 'G1'),
        ('500 Zwiebeln', 'G1'),
        ('200 grams of Mehl', 'C1'),
      ]) {
        expect(find(text, foods).first, code, reason: text);
      }
    });

    test('are not mixed up with the type of a flour or with fat', () {
      for (final (text, code) in [
        ('mehl 405', 'C1'),
        ('mehl 550', 'C2'),
        ('500 g mehl type 550', 'C2'),
        ('550er Mehl', 'C2'),
        ('milch 3,5', 'M1'),
        ('milch 1,5', 'M2'),
        ('1 l milch 1,5 %', 'M2'),
      ]) {
        expect(find(text, foods).first, code, reason: text);
      }
    });

    test('alone find nothing', () => expect(find('500g', foods), isEmpty));
  });

  test('a misleading name counts only as a whole', () {
    final foods = [
      food(
        'W1',
        'Rückenspeck',
        name: 'Pork bacon (loin)',
        everyday: ['back fat'],
        hasMisleadingName: true,
      ),
    ];
    expect(find('bacon', foods, language: 'en'), isEmpty);
    expect(find('back fat', foods, language: 'en'), ['W1']);
    expect(find('Pork bacon (loin)', foods, language: 'en'), ['W1']);
  });
}

/// Longer than the names it is compared with.
const _plain = 'Rübe weißfleischig';
