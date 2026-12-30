// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

/// [name] as it is compared: small letters without marks, so that "zurek"
/// finds "Żurek" and "Öl" stands beside "Obst". The names of recipes are the
/// user's own, in any language, so there are no other rules as for foods.
String plainName(String name) => name
    .toLowerCase()
    .replaceAllMapped(_marked, (match) => _plain[match[0]] ?? '')
    .trim();

/// Whether each word of [typed] is somewhere in a name that went through
/// [plainName] already.
bool nameFits(String plainName, String typed) =>
    typed.split(_space).every(plainName.contains);

final _space = RegExp(r'\s+');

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
