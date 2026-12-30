// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

/// A food with all the names it can be found by.
final class SearchableFood {
  const SearchableFood({
    required this.code,
    required this.originalName,
    this.name,
    this.everydayNames = const [],
    this.isStaple = false,
    this.hasMisleadingName = false,
    this.isOwn = false,
  });

  final String code;

  /// The name in the food file, which is German. It also says what was done to
  /// the food and whether it is a dish.
  final String originalName;

  /// The name in the language of the search, or null if there is none.
  final String? name;

  /// What people call the food in the language of the search. The first one is
  /// what it is called most.
  final List<String> everydayNames;

  /// Nearly everybody means this one if a few letters fit several foods.
  final bool isStaple;

  /// [name] promises another food, so it counts only if all of it is typed.
  final bool hasMisleadingName;

  /// The user typed it in. It comes before others that fit as well.
  final bool isOwn;
}

/// What was found, the best first. [isGuess]: no name has the words as they
/// were typed, so all of it may be something else. [ranks] says how well each
/// of [codes] fits, the less the better, also compared with another search in
/// the same language.
typedef FoundFoods = ({
  List<String> codes,
  List<int> ranks,
  int total,
  bool isGuess,
});

/// Finds foods by what a person types. Everything is made ready when it is
/// built, so that an answer takes a few milliseconds. The order of what it
/// finds is explained in docs/FOOD_DATA.md, "How a food is found".
final class FoodSearch {
  FoodSearch._(this._builder);

  /// Everything at once.
  factory FoodSearch(
    Iterable<SearchableFood> foods, {
    required String language,
  }) {
    final search = FoodSearch._(_Builder(language));
    foods.forEach(search._add);
    return search.._finish();
  }

  /// In small pieces with time to draw between them, because on a slow phone
  /// it takes a moment.
  static Future<FoodSearch> inPieces(
    Iterable<SearchableFood> foods, {
    required String language,
  }) async {
    final search = FoodSearch._(_Builder(language));
    final watch = Stopwatch()..start();
    for (final food in foods) {
      search._add(food);
      if (watch.elapsedMilliseconds < 4) continue;
      await Future<void>.delayed(Duration.zero);
      watch.reset();
    }
    return search.._finish();
  }

  void _add(SearchableFood food) {
    final builder = _builder!;
    final index = _codes.length;
    _codes.add(food.code);
    _foodCosts.add(_foodCost(food));
    _lengths.add((food.name ?? food.originalName).length);
    for (final (i, name) in food.everydayNames.indexed) {
      builder.add(index, name, null, _everyday, math.min(i, 9));
    }
    if (food.everydayNames.length > 1) {
      builder.add(index, food.everydayNames.join(' '), null, _together, 0);
    }
    final name = food.name;
    if (name != null) {
      final kind = food.hasMisleadingName ? _misleading : _ownLanguage;
      builder.add(index, name, null, kind, 0);
    }
    if (name != food.originalName) {
      builder.add(
        index,
        food.originalName,
        'de',
        name == null ? _ownLanguage : _original,
        0,
      );
    }
  }

  void _finish() {
    final builder = _builder!;
    _words = builder.words;
    _names = builder.names;
    _wordsOfNames = Int32List.fromList(builder.wordsOfNames);
    _builder = null;
  }

  /// Until everything is ready.
  _Builder? _builder;

  // The kinds of names.
  static const _everyday = 0;
  static const _ownLanguage = 1;
  static const _original = 2;

  /// All everyday names of a food at once: "gouda cheese" is the Gouda that
  /// people also call cheese.
  static const _together = 3;
  static const _misleading = 4;

  final _codes = <String>[];
  final _foodCosts = <int>[];
  final _lengths = <int>[];

  /// Every different word of all names, once.
  late final List<_Word> _words;
  late final List<_Name> _names;

  /// The numbers of the words of all names, one name after the other.
  late final Int32List _wordsOfNames;

  /// What the words of the last text cost. Whoever goes on typing changes only
  /// the last word.
  final _remembered = <(String, bool), Uint8List?>{};

  /// The best [limit] foods for [text], and how many there are in all.
  FoundFoods find(String text, {int limit = 20}) {
    var typed = _wordsIn(_withoutAmount(text));
    // Nothing but an amount.
    if (typed.isEmpty) typed = _wordsIn(text);
    if (typed.isEmpty) {
      return (codes: const [], ranks: const [], total: 0, isGuess: true);
    }
    final ways = [
      (words: typed, more: 0),
      // "butter milk" may mean "buttermilk", also if only a part is typed.
      for (var i = 0; i + 1 < typed.length && typed.length <= 4; i++)
        (
          words: [
            ...typed.take(i),
            typed[i] + typed[i + 1],
            ...typed.skip(i + 2),
          ],
          more: 0,
        ),
    ];
    // One letter too many, as in "butterr".
    final last = typed.last;
    if (last.length > 4 && last.endsWith(last[last.length - 1] * 2)) {
      ways.add((
        words: [
          ...typed.take(typed.length - 1),
          last.substring(0, last.length - 1),
        ],
        more: 20,
      ));
    }
    // "Fresh basil" is basil, unless there is a food that is called so.
    final plain = [
      for (final word in typed)
        if (!_saysNothing.contains(word)) word,
    ];
    if (plain.isNotEmpty && plain.length < typed.length) {
      ways.add((words: plain, more: 700));
    }
    // "3 eggs" are eggs, but only if no food has the number in its name, as
    // "Flour, type 550" has.
    final wordsOnly = [
      for (final word in plain)
        if (!_isNumber.hasMatch(word)) word,
    ];
    final withoutNumbers = [
      if (wordsOnly.isNotEmpty && wordsOnly.length < plain.length)
        (words: wordsOnly, more: 0),
    ];
    final needed = {
      for (final way in ways.followedBy(withoutNumbers)) ...way.words,
    };
    _remembered.removeWhere((key, _) => !needed.contains(key.$1));
    final best = _Best(limit, _codes.length, _lengths);
    _search(ways, best, withMistakes: false);
    if (!best.hasGood) _search(withoutNumbers, best, withMistakes: false);
    // A corrected word never comes before what was typed, and would only be in
    // the way of it.
    final isGuess = !best.hasGood;
    if (isGuess) {
      _search([...ways, ...withoutNumbers], best, withMistakes: true);
    }
    return (
      codes: [for (final i in best.foods) _codes[i]],
      ranks: best.ranks,
      total: best.total,
      isGuess: isGuess,
    );
  }

  void _search(
    List<({List<String> words, int more})> ways,
    _Best best, {
    required bool withMistakes,
  }) {
    final scores = Int32List(_codes.length)..fillRange(0, _codes.length, _none);
    final isChance = Uint8List(_codes.length);
    for (final (:words, :more) in ways) {
      final costs = [
        for (final word in words)
          _remembered[(word, withMistakes)] ??= _costs(
            word,
            withMistakes: withMistakes,
          ),
      ];
      if (costs.any((cost) => cost == null)) continue;
      for (final name in _names) {
        final own = _nameCost(name, costs.cast<Uint8List>());
        if (own == _none || own + more >= scores[name.food]) continue;
        scores[name.food] = own + more;
        // The typed letters somewhere inside of a word. A little less, because
        // a good name takes something off.
        isChance[name.food] = own >= _inside - 40 ? 1 : 0;
      }
    }
    for (var food = 0; food < scores.length; food++) {
      if (scores[food] == _none) continue;
      best.add(
        food,
        scores[food] + _foodCosts[food],
        isDoubtful: withMistakes || isChance[food] == 1,
      );
    }
  }

  static const _none = 0x3fffff;

  static final _isNumber = RegExp(r'^\d+$');

  /// Says nothing about what is in a food. As _wordsIn() writes them.
  static final _saysNothing = {
    'frisch', 'frische', 'frischer', 'frisches', 'bio', //
    for (final done in ['gehackt', 'gewurfelt', 'gerieben', 'geschnitten'])
      for (final ending in ['', 'e', 'er', 'es', 'en']) '$done$ending',
    'fresh', 'organic', 'chopped', 'diced', 'sliced', 'grated', 'large',
    'swiezy', 'swieza', 'swieze', 'swiezych', 'swiezego', 'swiezej', //
    'siekany', 'siekana', 'siekane', 'tarty', 'tarta', 'tarte', 'starty',
    'starta', 'starte',
  };

  // How well a typed word fits a word of a name. 255 is: not at all.
  static const _same = 0;
  static const _otherForm = 1;
  static const _start = 6;
  static const _end = 14;
  static const _inside = 200;
  static const _corrected = 4;
  static const _correctedStart = 12;
  static const _notAtAll = 255;

  /// What each of [_words] costs for [typed], or null if none fits.
  Uint8List? _costs(String typed, {required bool withMistakes}) {
    final costs = Uint8List(_words.length)
      ..fillRange(0, _words.length, _notAtAll);
    final stems = <String, String>{
      for (final language in ['de', 'en', 'pl'])
        language: _stem(typed, language),
    };
    final squeezed = _squeezed(typed);
    // "aaaa" is not a word with a mistake.
    final mistakes =
        withMistakes &&
            typed.length >= 4 &&
            squeezed.length >= 3 &&
            !_isNumber.hasMatch(typed[0])
        ? _Mistakes(squeezed)
        : null;
    final stemMistakes = {
      for (final MapEntry(key: language, value: stem) in stems.entries)
        if (stem.length >= 5 && stem != typed)
          language: _Mistakes(_squeezed(stem)),
    };
    var fits = false;
    for (final (i, word) in _words.indexed) {
      final stem = stems[word.language]!;
      var cost = _cost(typed, stem, word);
      if (cost == _notAtAll && mistakes != null) {
        cost = switch (mistakes.compare(word.squeezed)) {
          _Similar.whole => _corrected,
          _Similar.start => _correctedStart,
          _Similar.no =>
            stemMistakes[word.language]?.compare(word.squeezedStem) ==
                    _Similar.whole
                ? _corrected + 1
                : _notAtAll,
        };
      }
      if (cost == _notAtAll) continue;
      costs[i] = cost;
      fits = true;
    }
    return fits ? costs : null;
  }

  static int _cost(String typed, String stem, _Word word) {
    final text = word.text;
    if (text == typed) return _same;
    if (word.stem == stem) return _otherForm;
    if (text.startsWith(typed)) return _startCost(typed, text);
    if (typed.length < 3) return _notAtAll;
    final hasStem = stem.length >= 4;
    if (hasStem && text.startsWith(stem)) return _startCost(stem, text) + 2;
    // German puts what it is at the end: "Speisezwiebel".
    if (word.language == 'de' &&
        (text.endsWith(typed) || (hasStem && word.stem.endsWith(stem)))) {
      return _end;
    }
    if (text.contains(typed)) return _inside;
    return _notAtAll;
  }

  /// The less is missing, the better: "butt" means "Butter" rather than
  /// "Buttermilch".
  static int _startCost(String typed, String word) =>
      _start + math.min(10, word.length - typed.length);

  /// All typed words have to be in the name; [_none] if one is not.
  int _nameCost(_Name name, List<Uint8List> costs) {
    final words = _wordsOfNames;
    var sum = 0;
    var sameWords = 0;
    var isLiteral = costs.length == name.count;
    for (var t = 0; t < costs.length; t++) {
      final cost = costs[t];
      var least = _none;
      var place = 0;
      for (var i = 0; i < name.count; i++) {
        final found = cost[words[name.first + i]];
        if (found == _notAtAll) continue;
        final here = found + (i >= name.head ? 8 : 0);
        if (here < least) {
          least = here;
          place = i;
        }
      }
      if (least == _none) return _none;
      sum += least;
      if (least < _start) sameWords++;
      if (t == 0 && place > 0) sum += 8;
      if (isLiteral && cost[words[name.first + t]] != _same) isLiteral = false;
    }
    final isWhole = sameWords == name.head && costs.length == name.head;
    final left = 3 * math.max<int>(0, name.head - costs.length);
    switch (name.kind) {
      case _together:
        // One word alone has its own name.
        return costs.length == 1 ? _none : sum + 16;
      case _everyday:
        // What a food is called most counts more than any name in the file.
        if (isWhole) {
          return sum * 30 + (name.rank == 0 ? -1100 : name.rank * 6 - 500);
        }
        return sum +
            left +
            (name.rank > 0
                ? 14 + name.rank
                : name.head == 1
                ? -20
                : -8);
      default:
        // Whoever types a whole name gets that very food.
        if (name.kind == _misleading && !isLiteral) return _none;
        if (isLiteral) return -1000 + (name.kind == _original ? 1 : 0);
        return sum +
            (isWhole ? -20 : 0) +
            left +
            (name.kind == _original ? 30 : 0);
    }
  }

  /// The less ordinary a food, the more.
  static int _foodCost(SearchableFood food) {
    // Less than any other food can have.
    if (food.isOwn) return -30;
    final words = _wordsIn(food.originalName);
    var cost = food.originalName.length ~/ 8;
    void add(Set<String> signs, int more) {
      if (words.any(signs.contains)) cost += more;
    }

    add(_cooked, 12);
    add(_frozen, 14);
    add(_preserved, 14);
    add(_changed, 8);
    add(_mixed, 6);
    add(_special, 8);
    // What was done to it matters less if people have a word for the result.
    if (food.everydayNames.isNotEmpty) cost = cost ~/ 2 - 16;
    if (food.isStaple) cost -= 8;
    return cost +
        switch (food.code[0]) {
          // Dishes.
          'X' || 'Y' => 16,
          // Cakes and biscuits.
          'D' => 6,
          _ => 0,
        };
  }

  // As _wordsIn() writes them.
  static const _cooked = {
    'gekocht',
    'gegart',
    'gargezogen',
    'gedampft',
    'gedunstet',
    'geschmort',
    'pochiert',
    'gebraten',
    'gebacken',
    'gegrillt',
    'frittiert',
  };
  static const _frozen = {'tiefgefroren'};
  static const _preserved = {'konserve', 'praserve', 'gesauert'};
  static const _changed = {
    'getrocknet',
    'gerauchert',
    'gesalzen',
    'gezuckert',
    'gesusst',
    'konzentrat',
    'pulver',
  };
  static const _mixed = {'mit', 'in', 'aus', 'fur'};
  static const _special = {
    'alkoholfrei',
    'angereichert',
    'fettarm',
    'fettreduziert',
    'glutenfrei',
    'vegan',
  };
}

final class _Word {
  _Word(this.text, this.language) : stem = _stem(text, language);

  final String text;
  final String language;
  final String stem;

  // Needed only for the few words that are compared with a mistake.
  late final String squeezed = _squeezed(text);
  late final String squeezedStem = _squeezed(stem);
}

/// Without double letters, which are what people get wrong most: "Zuchini".
String _squeezed(String word) {
  for (var i = 1; i < word.length; i++) {
    if (word.codeUnitAt(i) != word.codeUnitAt(i - 1)) continue;
    final rest = [
      for (var j = 0; j < word.length; j++)
        if (j == 0 || word.codeUnitAt(j) != word.codeUnitAt(j - 1))
          word.codeUnitAt(j),
    ];
    return String.fromCharCodes(rest);
  }
  return word;
}

final class _Name {
  const _Name(
    this.food, {
    required this.kind,
    required this.rank,
    required this.first,
    required this.count,
    required this.head,
  });

  final int food;
  final int kind;

  /// The place among the everyday names of the food.
  final int rank;

  /// Where its words start in the list of the words of all names.
  final int first;
  final int count;

  /// So many words say what it is; the ones after a comma, a bracket or "with"
  /// say more about it, and so does "raw".
  final int head;
}

final class _Builder {
  _Builder(this.language);

  /// Of the search. A name in another one is added with its own.
  final String language;
  final words = <_Word>[];
  final names = <_Name>[];
  final wordsOfNames = <int>[];
  final _numbers = {'de': <String, int>{}, 'en': {}, 'pl': {}};

  void add(int food, String name, String? other, int kind, int rank) {
    final language = other ?? this.language;
    final all = _wordsIn(name);
    final cut = kind == FoodSearch._everyday || kind == FoodSearch._together
        ? -1
        : name.indexOf(_moreAboutIt);
    var head = cut <= 0 ? all.length : _wordsIn(name.substring(0, cut)).length;
    while (head > 1 && _raw.contains(all[head - 1])) {
      head--;
    }
    _add(food, all, head, language, kind, rank);
    // The food file writes "Hafer Flocken" and "Rind Hackfleisch", people
    // write "Haferflocken" and "Rinderhackfleisch".
    if (language == 'de' && head > 1 && kind != FoodSearch._together) {
      for (final first in {all[0], ?_inCompounds[all[0]]}) {
        _add(
          food,
          [first + all[1], ...all.skip(2)],
          head - 1,
          language,
          kind,
          rank,
        );
      }
    }
  }

  void _add(
    int food,
    List<String> all,
    int head,
    String language,
    int kind,
    int rank,
  ) {
    names.add(
      _Name(
        food,
        kind: kind,
        rank: rank,
        first: wordsOfNames.length,
        count: all.length,
        head: head,
      ),
    );
    final numbers = _numbers[language]!;
    for (final word in all) {
      wordsOfNames.add(
        numbers.putIfAbsent(word, () {
          words.add(_Word(word, language));
          return words.length - 1;
        }),
      );
    }
  }

  static final _moreAboutIt = RegExp(
    r'[,(]| (mit|in|aus|with|from|z|ze|w|we|na|bez) ',
  );
  static const _raw = {'roh', 'raw', 'surowy', 'surowa', 'surowe'};
  static const _inCompounds = {
    'rind': 'rinder',
    'schwein': 'schweine',
    'kalb': 'kalbs',
    'pute': 'puten',
    'ente': 'enten',
    'gans': 'ganse',
    'huhn': 'huhner',
    'hahnchen': 'huhner',
  };
}

/// Collects the best foods in their order.
final class _Best {
  _Best(this.limit, int count, this._lengths) : _isIn = Uint8List(count);

  final int limit;
  final List<int> _lengths;
  final Uint8List _isIn;
  final foods = <int>[];
  final _keys = <int>[];
  var total = 0;

  /// Without the length of the name.
  List<int> get ranks => [for (final key in _keys) key >> 12];

  /// Something was found that is not doubtful.
  var hasGood = false;

  void add(int food, int score, {required bool isDoubtful}) {
    if (_isIn[food] == 1) return;
    _isIn[food] = 1;
    total++;
    if (!isDoubtful) hasGood = true;
    // Doubtful ones last, then the score, then the shorter name.
    final key =
        ((isDoubtful ? 1 : 0) << 30) + ((score + 2000) << 12) + _lengths[food];
    if (foods.length == limit && key >= _keys.last) return;
    var i = foods.length;
    while (i > 0 && _keys[i - 1] > key) {
      i--;
    }
    foods.insert(i, food);
    _keys.insert(i, key);
    if (foods.length > limit) {
      foods.removeLast();
      _keys.removeLast();
    }
  }
}

enum _Similar { whole, start, no }

/// Compares with a word that may have one mistake: a letter too many, missing,
/// wrong or swapped with its neighbour.
final class _Mistakes {
  _Mistakes(this.typed);

  final String typed;

  _Similar compare(String word) {
    final length = typed.length;
    if (word.length < length - 1) return _Similar.no;
    // Up to the first difference both are the same.
    var i = 0;
    final common = math.min(length, word.length);
    while (i < common && typed.codeUnitAt(i) == word.codeUnitAt(i)) {
      i++;
    }
    if (i == length) {
      return word.length <= length + 1 ? _Similar.whole : _Similar.start;
    }
    if (word.length <= length + 1 &&
        (_rest(word, i + 1, i) == word.length ||
            _rest(word, i, i + 1) == word.length ||
            _rest(word, i + 1, i + 1) == word.length ||
            (_isSwapped(word, i) &&
                _rest(word, i + 2, i + 2) == word.length))) {
      return _Similar.whole;
    }
    // The start of a longer word, unless so little is typed that it would be
    // the start of anything: "cumin" is not "curing salt".
    if (length >= 6 &&
        (_rest(word, i + 1, i) > 0 ||
            _rest(word, i, i + 1) > 0 ||
            _rest(word, i + 1, i + 1) > 0 ||
            (_isSwapped(word, i) && _rest(word, i + 2, i + 2) > 0))) {
      return _Similar.start;
    }
    return _Similar.no;
  }

  bool _isSwapped(String word, int i) =>
      i + 1 < typed.length &&
      i + 1 < word.length &&
      typed.codeUnitAt(i) == word.codeUnitAt(i + 1) &&
      typed.codeUnitAt(i + 1) == word.codeUnitAt(i);

  /// Where in [word] it ends if [typed] from [t] on is the same as [word] from
  /// [w] on, otherwise -1.
  int _rest(String word, int t, int w) {
    if (t > typed.length || w > word.length) return -1;
    if (word.length - w < typed.length - t) return -1;
    while (t < typed.length) {
      if (typed.codeUnitAt(t++) != word.codeUnitAt(w++)) return -1;
    }
    return w;
  }
}

/// [text] without amounts such as "200 g", "0,5 l", "2 tbsp", "1/2 cup of" or
/// "some".
/// A number without a unit stays, because it may say which food it is: flour
/// type 405, milk with 3.5 % fat.
String _withoutAmount(String text) => text
    .replaceAll(_amount, ' ')
    .replaceFirst(_some, '')
    .replaceFirst(_count, '')
    // The type of flour in "405er Mehl".
    .replaceAllMapped(_type, (match) => match[1]!);

final _amount = RegExp(
  r'(?<![\p{L}\d.,/])[\d½¼¾][\d.,/½¼¾]*\s*(?:'
  'g|gr|kg|dag|mg|gramm?|grams|gramy|gramów|kilo|ml|cl|dl|l|liter|litre|litr|'
  'oz|lbs?|pounds?|ounces?|'
  'el|tl|esslöffel|teelöffel|tassen?|prisen?|stück|stk|'
  'tbsp|tsp|tablespoons?|teaspoons?|cups?|pinch(?:es)?|pieces?|'
  'łyżk[aię]|łyżek|łyżecz(?:k[aię]|ek)|szklank[aię]|szklanek|szczypt[aęy]|'
  r'sztuk[aię]?|szt)(?![\p{L}\d])\.?(?:\s+of(?!\p{L}))?',
  caseSensitive: false,
  unicode: true,
);

/// An amount in words before the food, in any of the languages: a recipe need not
/// be in that of the app. Alone it stays, so that something is searched. "Some"
/// would otherwise be taken for "sole" with a typing mistake.
final _some = RegExp(
  r'^\s*(?:some|a (?:little )?bit(?: of)?|a little(?: of)?|a few|'
  '(?:a )?(?:pinch|handful|splash|dash|knob) of|'
  'etwas|(?:ein )?(?:bisschen|bißchen|wenig|paar)|'
  '(?:eine )?(?:prise|handvoll)|'
  'trochę|troche|odrobin[aęe]|kilka|szczypt[aęe]|garść|garsc)'
  r'\s+(?=.*\p{L})',
  caseSensitive: false,
  unicode: true,
);

/// [text] without the amounts that a search leaves out, as the name of a food.
/// A number alone stays: "7 herbs mix" may be called so. Empty if there was
/// nothing else.
String nameWithoutAmount(String text) => text
    .replaceAll(_amount, ' ')
    .replaceFirst(_some, '')
    // What stood around it.
    .replaceAll(RegExp(r'\(\s*\)|\[\s*\]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(RegExp(r'^[\s,;:/–-]+|[\s,;:/–-]+$'), '');

/// The "3" of "3 eggs". Flour types and fat levels don't look like that.
final _count = RegExp(
  r'^\s*(?:\d{1,2}|\d?[½¼¾]|\d+/\d+)\s+(?=\p{L})',
  unicode: true,
);
final _type = RegExp(r'(?<!\d)(\d{3,4})er(?!\p{L})', unicode: true);

/// The words of [text] in small letters without accents. An umlaut is the same
/// as its vowel, with or without an "e": "Käse", "kaese" and "kase".
List<String> _wordsIn(String text) {
  final words = <String>[];
  final word = StringBuffer();
  var last = 0;
  void end() {
    if (word.isNotEmpty) words.add(word.toString());
    word.clear();
    last = 0;
  }

  for (var unit in text.toLowerCase().codeUnits) {
    if (unit > 0x7f) {
      // An accent on its own, after its letter.
      if (unit >= 0x300 && unit < 0x370) continue;
      // An apostrophe.
      if (unit == 0x2019) continue;
      final plain = _plain[unit];
      if (plain == null) {
        end();
        continue;
      }
      word.write(plain);
      last = plain.codeUnitAt(plain.length - 1);
      continue;
    }
    if (unit == 0x27) continue;
    final isLetter = unit >= 0x61 && unit <= 0x7a;
    if (!isLetter && !(unit >= 0x30 && unit <= 0x39)) {
      end();
      continue;
    }
    // The "e" of "ae", "oe" and "ue".
    if (unit == 0x65 && (last == 0x61 || last == 0x6f || last == 0x75)) {
      last = 0;
      continue;
    }
    word.writeCharCode(unit);
    last = unit;
  }
  end();
  return words;
}

final _plain = {
  for (final MapEntry(key: plain, value: letters) in const {
    'a': 'äàáâãåą',
    'c': 'çćč',
    'e': 'èéêëę',
    'i': 'ìíîï',
    'l': 'ł',
    'n': 'ñńň',
    'o': 'öòóôõø',
    'r': 'ř',
    's': 'śšş',
    'u': 'üùúûů',
    'y': 'ýÿ',
    'z': 'źżž',
    'ss': 'ß',
    'ae': 'æ',
    'oe': 'œ',
  }.entries)
    for (final letter in letters.codeUnits) letter: plain,
};

/// [word] without what one and several have different, so that "Zwiebeln" and
/// "Zwiebel" are the same. At least three letters stay.
String _stem(String word, String language) {
  String without(int letters) => word.substring(0, word.length - letters);
  final length = word.length;
  if (length < 4) return word;
  switch (language) {
    case 'de':
      if (word.endsWith('en') && length > 4) return without(2);
      if (word.endsWith('e') || word.endsWith('n') || word.endsWith('s')) {
        return without(1);
      }
    case 'en':
      if (word.endsWith('ss')) return word;
      if (word.endsWith('ies') && length > 4) return '${without(3)}y';
      if (length > 5 && _takesEs.any(word.endsWith)) return without(2);
      if (word.endsWith('s')) return without(1);
    // "oe" has lost its "e" in _wordsIn(): "potatos".
    case 'pl':
      if (length > 5 && (word.endsWith('ami') || word.endsWith('ach'))) {
        return without(3);
      }
      if (length > 4 && word.endsWith('ow')) return without(2);
      // The "e" that goes: "ogórek, ogórka", "cukier, cukru", "ocet, octu".
      if (length > 4 && word.endsWith('ek')) return '${without(2)}k';
      if (length > 5 && word.endsWith('ier')) return '${without(3)}r';
      if (length > 5 && word.endsWith('ew')) return '${without(2)}w';
      if (word == 'ocet') return 'oct';
      if ('aeiouy'.contains(word[length - 1])) return without(1);
  }
  return word;
}

const _takesEs = ['ches', 'shes', 'sses', 'xes'];
