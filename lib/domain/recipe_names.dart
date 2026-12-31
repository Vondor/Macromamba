// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// [name] as it is compared: small letters without marks, so that "zurek"
/// finds "Żurek" and "Öl" stands beside "Obst". The names of recipes are the
/// user's own, in any language, so there are no other rules as for foods.
String plainName(String name) => name
    .toLowerCase()
    .replaceAllMapped(_marked, (match) => _plain[match[0]] ?? '')
    .replaceAll(_unseen, '')
    .trim();

/// Whether there is something to see in [name], if only a sign or an emoji.
bool hasVisible(String name) => _visible.hasMatch(name);

/// Up to where [name] has to go so that there is something to see in it.
int firstVisible(String name) => _visible.firstMatch(name)?.end ?? name.length;

/// What there is to see in [name], without anything between.
String visiblePart(String name) =>
    [for (final it in _visible.allMatches(name)) it[0]].join();

/// [name] without spaces around it, also those that have no width.
String trimmedName(String name) => name.replaceAll(_around, '');

/// [name] without signs that nobody sees and that make it look like another
/// one: they turn the direction of the text around or hide something in it. What
/// joins letters or an emoji stays.
String honestName(String name) => name
    .replaceAll(_breaks, ' ')
    .replaceAllMapped(_hidden, (match) => match[1] ?? '');

/// Tabs and all that starts a new line, apart from the line break itself, which
/// no name has.
final _breaks = RegExp('[\t\u000b-\u000d\u0085\u2028\u2029]');

final _hidden = RegExp(
  // The flags of England, Scotland and Wales are written with such letters.
  '(\u{1f3f4}[\u{e0061}-\u{e007a}]{2,6}\u{e007f})'
  '|[\u0001-\u0008\u000e-\u001f\u007f-\u009f\u061c\u180e\u200b\u200e\u200f'
  '\u202a-\u202e\u2060-\u206f\ufeff\ufff9-\ufffb\u{e0000}-\u{e007f}]',
  unicode: true,
);

final _visible = RegExp(
  // Two letters of Hangul and a sign of Braille are empty too.
  '[^\\p{Cc}\\p{Cf}\\p{Z}\\p{Mn}\\s\u115f\u1160\u2800\u3164\uffa0]',
  unicode: true,
);
final _around = RegExp(
  '^[\\s\u00ad\u200b-\u200f\u2060\ufeff]+|[\\s\u00ad\u200b\u200e\u200f\u2060\ufeff]+\$',
);

/// Some keyboards add them to an emoji, others don't.
final _unseen = RegExp('[\u00ad\u200b-\u200f\u2060\ufe0e\ufe0f\ufeff]');

/// Whether each word of [typed] is somewhere in a name that went through
/// [plainName] already.
bool nameFits(String plainName, String typed) =>
    typed.split(_space).every(plainName.contains);

final _space = RegExp(r'\s+');

/// Something with a name, the first time as [plainName] makes it.
typedef Named = (String plainName, String name, String id);

/// The order in which the user sees what they have named. Those with the same
/// name always stand in the same order.
int compareNamed(Named a, Named b) {
  for (final order in [a.$1.compareTo(b.$1), a.$2.compareTo(b.$2)]) {
    if (order != 0) return order;
  }
  return a.$3.compareTo(b.$3);
}

/// The letters below and marks that stand alone, as some keyboards write them.
final _marked = RegExp('[${_plain.keys.join()}\u0300-\u036f]');

final _plain = {
  for (final MapEntry(key: plain, value: letters) in const {
    'a': 'äàáâãåą',
    'c': 'çćč',
    'd': 'ďđ',
    'e': 'èéêëęě',
    'g': 'ğ',
    'i': 'ìíîï',
    'l': 'ł',
    'n': 'ñńň',
    'o': 'öòóôõøő',
    'r': 'ř',
    's': 'śšş',
    't': 'ť',
    'u': 'üùúûůű',
    'y': 'ýÿ',
    'z': 'źżž',
    'ss': 'ß',
    'ae': 'æ',
    'oe': 'œ',
  }.entries)
    for (final letter in letters.split('')) letter: plain,
};
