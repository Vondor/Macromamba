// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:macromamba/domain/sync/content.dart';
import 'package:macromamba/domain/sync/shared_data.dart';
import 'package:macromamba/domain/sync/shared_device.dart';
import 'package:macromamba/domain/sync/thing.dart';

/// Made-up devices and data for the tests of `lib/domain/sync/`.
const minute = 60 * 1000;
const day = 24 * 60 * minute;
const year = 365 * day;

/// 2027-03-01, in the middle of the day.
final start = DateTime.utc(2027, 3, 1, 12).millisecondsSinceEpoch;

bool Function(int) overAt(int now) =>
    (date) => date < now - 28 * day;

(String, String) dayTimeOf(int at) {
  final text = DateTime.fromMillisecondsSinceEpoch(
    at,
    isUtc: true,
  ).toIso8601String();
  return (text.substring(0, 10), text.substring(11, 16));
}

Map<String, Object?> ofFood(
  String key, {
  String source = 'own',
  String name = 'as copied',
  double grams = 100,
}) => {
  'food_source': source,
  'food_key': key,
  'food_name': name,
  'nutrients': '{"of":"$name"}',
  'grams': grams,
};

Content recipe(String name, [List<Map<String, Object?>> parts = const []]) =>
    Content({'name': name, 'portions': 4.0}, parts: parts);

Content food(String name, {String? product}) => Content({
  'name': name,
  'nutrients': '{"of":"$name"}',
  'copied_from_source': product == null ? null : 'product',
  'copied_from_key': product,
});

Content named(String name) => Content({'name': name});

Content weightOf(String foodId, double grams) => Content({
  'unit': 'piece',
  'food_source': 'own',
  'food_key': foodId,
  'grams': grams,
});

Content pot(num portions) => Content({'name': 'Pot', 'portions': portions});

extension Reading on SharedDevice {
  void readAt(int now, Iterable<SharedData> others) =>
      read(others, now: now, isOver: overAt(now));

  String? nameOf(SyncKind kind, String id) => view.isInUse(kind, id)
      ? view.content(kind, id)!['name'] as String?
      : null;

  List<Object?> olderNames(SyncKind kind, String id) => [
    for (final it in view.older(kind, id)) it.content['name'],
  ];
}

/// The two rows of something eaten from a pot, as `PotStore` writes them.
(Content, Content) eaten(
  String potId,
  num portions, {
  required String entry,
  required String change,
  required (String, String) at,
}) => (
  Content({
    'pot_id': potId,
    'kind': 'eaten',
    'portions': portions,
    'day': at.$1,
    'time': at.$2,
    'entry_id': entry,
  }),
  Content({
    'name': 'Pot',
    'kind': 'pot',
    'source_key': potId,
    'pot_change_id': change,
    'amount': portions,
    'day': at.$1,
    'time': at.$2,
  }),
);

Content given(String potId, num portions, {required (String, String) at}) =>
    Content({
      'pot_id': potId,
      'kind': 'given',
      'portions': portions,
      'day': at.$1,
      'time': at.$2,
    });

/// Somebody counted, and [number] were there.
Content counted(String potId, num number, {required int at}) => Content({
  'pot_id': potId,
  'kind': 'corrected',
  'portions': 0,
  'counted': number,
  'counted_at': at,
  'day': dayTimeOf(at).$1,
  'time': dayTimeOf(at).$2,
});

extension Pots on SharedChange {
  void eat(
    String potId,
    num portions, {
    required String entry,
    required String change,
    required (String, String) at,
  }) {
    final (potChange, dayEntry) = eaten(
      potId,
      portions,
      entry: entry,
      change: change,
      at: at,
    );
    put(SyncKind.potChange, change, potChange);
    put(SyncKind.dayEntry, entry, dayEntry);
  }

  void give(
    String potId,
    num portions, {
    required String change,
    required (String, String) at,
  }) => put(SyncKind.potChange, change, given(potId, portions, at: at));

  void count(
    String potId,
    num number, {
    required String change,
    required int at,
  }) => put(SyncKind.potChange, change, counted(potId, number, at: at));
}

num leftIn(SharedDevice device, String potId) =>
    device.view.leftInPot(potId).number;

/// Where two devices differ, for a failed test.
String difference(SharedData one, SharedData other) {
  String tell(Thing? it) => [
    for (final (what, versions) in [
      ('content', it?.contents),
      ('return', it?.returns),
      ('move', it?.moves),
    ])
      for (final it in versions?.values ?? const <Version>[])
        '$what ${it.id.by}${it.id.no} at ${it.at}: ${it.content?.values} '
            'deleted ${it.deletedAt} beaten ${it.beatenBy} passed '
            '${it.passedAt} erased ${it.isErased} pot ${it.isGoneWithPot}',
  ].join('\n  ');
  return [
    for (final area in SyncArea.values) ...[
      if (!sameMap(one[area].knowledge, other[area].knowledge))
        '${one[area].knowledge} is not ${other[area].knowledge}',
      for (final key in {...one[area].things.keys, ...other[area].things.keys})
        if (one[area].things[key] != other[area].things[key])
          '$key\n  ${tell(one[area].things[key])}\nis not\n  '
              '${tell(other[area].things[key])}',
    ],
  ].join('\n');
}
