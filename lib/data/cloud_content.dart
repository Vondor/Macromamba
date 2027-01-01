// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:typed_data';

import '../domain/recipe_note.dart';
import '../domain/sync/content.dart';
import '../domain/sync/shared_data.dart';
import '../domain/sync/thing.dart';
import 'data_file.dart' show checkShape, longestName;
import 'device_id.dart';
import 'nutrients.dart';
import 'pot_store.dart' show mostPotBytesInFile;
import 'tables.dart';

/// What is inside of a file in the user's cloud: one [SyncArea] as one device has
/// it (docs/DATA_FORMAT.md, "Files in the user's cloud"). The same data always
/// give the same bytes.
///
/// Only the kinds of this area and only the columns named below are written.
/// Anything else is an error and not left out, so that a test finds it.
Uint8List encodeArea(SyncArea area, AreaData data) {
  final things = data.things.entries.toList()
    ..sort((a, b) {
      final byKind = a.key.$1.index.compareTo(b.key.$1.index);
      return byKind != 0 ? byKind : a.key.$2.compareTo(b.key.$2);
    });
  final json = {
    'knowledge': {
      for (final by in data.knowledge.keys.toList()..sort())
        by: data.knowledge[by],
    },
    'things': [
      for (final MapEntry(key: (kind, id), value: it) in things)
        {
          'table': kind.area == area
              ? SyncedTable.of(kind).sqlName
              : throw StateError('not of this area'),
          'id': id,
          for (final (part, versions) in [
            ('content', it.contents),
            ('return', it.returns),
            ('move', it.moves),
          ])
            if (versions.isNotEmpty || part == 'content')
              part: [
                for (final version in versions.values.toList()..sort(_byId))
                  _written(kind, version),
              ],
        },
    ],
  };
  final bytes = JsonUtf8Encoder().convert(json);
  return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
}

int _byId(Version a, Version b) {
  final byDevice = a.id.by.compareTo(b.id.by);
  return byDevice != 0 ? byDevice : a.id.no.compareTo(b.id.no);
}

Map<String, Object?> _written(SyncKind kind, Version it) => {
  'written_by': it.id.by,
  'written_no': it.id.no,
  'written_at': it.at,
  if (it.content case final content?)
    'content': {
      'values': _ofColumns(_columns[kind]!, content.values),
      if (content.parts.isNotEmpty)
        'parts': [for (final it in content.parts) _ofColumns(_part, it)],
    },
  'folder_id': ?it.folderId,
  'deleted_at': ?it.deletedAt,
  if (it.beatenBy.isNotEmpty)
    'beaten_by': [
      for (final by in it.beatenBy.keys.toList()..sort(_byWrite))
        [by.by, by.no, it.beatenBy[by]],
    ],
  'passed_at': ?it.passedAt,
  if (it.isErased) 'is_erased': true,
  if (it.isGoneWithPot) 'is_gone_with_pot': true,
  if (it.isReplaced) 'is_replaced': true,
  if (it.isCopy) 'is_copy': true,
  if (it.knew case final knew?) 'knew': knew.toList()..sort(),
};

int _byWrite(WriteId a, WriteId b) {
  final byDevice = a.by.compareTo(b.by);
  return byDevice != 0 ? byDevice : a.no.compareTo(b.no);
}

Map<String, Object?> _ofColumns(
  Map<String, _Check> columns,
  Map<String, Object?> values,
) {
  if (values.length != columns.length) throw StateError('not these columns');
  return {
    for (final it in columns.keys)
      it: values.containsKey(it)
          ? values[it]
          : throw StateError('not these columns'),
  };
}

/// What [encodeArea] has written, from anywhere. Every field is checked as
/// strictly as the tables do, because one row that they refuse would stop the
/// reading of all devices, and one that the pages can't read would stop the app.
/// Throws a [FormatException].
AreaData decodeArea(SyncArea area, Uint8List bytes) {
  checkShape(bytes);
  final json = _object(jsonDecode(utf8.decode(bytes)), const {
    'knowledge',
    'things',
  });
  final known = json['knowledge'];
  if (known is! Map<String, Object?> || known.length > _mostDevices) _refuse();
  final knowledge = {
    for (final MapEntry(key: by, value: no) in known.entries)
      _id(by): _count(no),
  };
  var versions = 0;
  final things = <ThingKey, Thing>{};
  for (final it in _list(json['things'], _mostThings)) {
    final fields = _object(it, const {
      'table',
      'id',
      'content',
      'return',
      'move',
    });
    final kind = _kinds[fields['table']];
    final id = fields['id'];
    if (kind == null || kind.area != area || id is! String) _refuse();
    if (!_hasRightId(kind, id)) _refuse();
    Versions read(String part) {
      final all = <WriteId, Version>{};
      for (final it in _list(fields[part] ?? const [], _mostVersions)) {
        final version = _version(kind, id, part, it);
        // Whoever has a version knows it.
        if (version.id.no > (knowledge[version.id.by] ?? 0)) _refuse();
        if (all.containsKey(version.id)) _refuse();
        if (++versions > _mostThings) _refuse();
        all[version.id] = version;
      }
      return all;
    }

    final thing = Thing(
      contents: read('content'),
      returns: read('return'),
      moves: read('move'),
    );
    if (thing.contents.isEmpty || things.containsKey((kind, id))) _refuse();
    if (thing.moves.isNotEmpty && kind != SyncKind.recipe) _refuse();
    things[(kind, id)] = thing;
  }
  return AreaData(knowledge: knowledge, things: things);
}

final _kinds = {
  for (final it in SyncKind.values) SyncedTable.of(it).sqlName: it,
};

const _mostDevices = 1000;
const _mostThings = 400000;
const _mostVersions = 1000;
const _mostParts = 10000;

bool _hasRightId(SyncKind kind, String id) => switch (kind) {
  SyncKind.bodyData => id == bodyId,
  SyncKind.product => _productId.hasMatch(id),
  SyncKind.unitWeight => id.length <= 200 && _unitWeightId.hasMatch(id),
  SyncKind.target => id.startsWith('target:') && _isDay(id.substring(7)),
  _ => isId(id),
};

final _productId = RegExp(r'^product:[0-9]{1,40}$');
final _unitWeightId = RegExp(r'^unit_weight:[^:]+:(basic|own|product):.+$');

Version _version(SyncKind kind, String id, String part, Object? json) {
  final it = _object(json, const {
    'written_by', 'written_no', 'written_at', 'content', 'folder_id', //
    'deleted_at', 'beaten_by', 'passed_at', 'is_erased', 'is_gone_with_pot',
    'is_replaced', 'is_copy', 'knew',
  });
  final folder = it['folder_id'];
  if (folder != null && part != 'move') _refuse();
  return Version(
    (by: _id(it['written_by']), no: _count(it['written_no'])),
    at: _moment(it['written_at']),
    content: it['content'] == null ? null : _content(kind, id, it['content']),
    folderId: folder == null ? null : _id(folder),
    deletedAt: _momentOrNull(it['deleted_at']),
    beatenBy: {
      for (final it in _list(it['beaten_by'] ?? const [], _mostVersions))
        if (_list(it, 3) case final write when write.length == 3 || _refuse())
          (by: _id(write[0]), no: _count(write[1])): _moment(write[2]),
    },
    passedAt: _momentOrNull(it['passed_at']),
    isErased: _flag(it, 'is_erased'),
    isGoneWithPot: _flag(it, 'is_gone_with_pot'),
    isReplaced: _flag(it, 'is_replaced'),
    isCopy: _flag(it, 'is_copy'),
    knew: it['knew'] == null
        ? null
        : {for (final id in _list(it['knew'], _mostThings)) _id(id)},
  );
}

Content _content(SyncKind kind, String id, Object? json) {
  final it = _object(json, const {'values', 'parts'});
  final values = _checked(_columns[kind]!, it['values']);
  final parts = it['parts'] == null
      ? const <Map<String, Object?>>[]
      : [
          for (final part in _list(it['parts'], _mostParts))
            _checked(_part, part),
        ];
  if (parts.isNotEmpty && kind != SyncKind.recipe) _refuse();
  final table = SyncedTable.of(kind);
  if (table.keyColumns.isNotEmpty && table.naturalId(values) != id) _refuse();
  if (kind == SyncKind.potChange) {
    final isCount = values['kind'] == 'corrected';
    if (isCount != (values['counted'] != null) ||
        isCount != (values['counted_at'] != null) ||
        !isCount && values['portions']! as num <= 0) {
      _refuse();
    }
  }
  return Content(values, parts: parts);
}

Map<String, Object?> _checked(Map<String, _Check> columns, Object? json) {
  if (json is! Map<String, Object?> || json.length != columns.length) {
    _refuse();
  }
  for (final MapEntry(key: column, value: isRight) in columns.entries) {
    final value = json[column];
    if (value == null && !json.containsKey(column) || !isRight(value)) {
      _refuse();
    }
  }
  return json;
}

typedef _Check = bool Function(Object? value);

_Check _orNull(_Check check) =>
    (it) => it == null || check(it);

_Check _text(int most, {int least = 0}) =>
    (it) => it is String && it.length >= least && it.length <= most;
final _name = _text(longestName);
final _key = _text(200);

/// Android reads a row only if it has less than 2 MB.
final _nutrients = _nutrientsOf(100000);

_Check _nutrientsOf(int most) => (it) {
  if (it is! String || it.length > most) return false;
  try {
    return decodeNutrients(it).values
        .every((it) => (it.amount ?? 0) <= _mostNumber);
  } on FormatException {
    return false;
  }
};

const _mostNumber = 1e16;
bool _isNumber(Object? it) =>
    it is num && it.isFinite && it >= 0 && it <= _mostNumber;
bool _isAboveNothing(Object? it) => _isNumber(it) && it! as num > 0;
bool _isPortions(Object? it) => it is num && it.isFinite && it.abs() <= 1e9;
bool _isPot(Object? it) => _isPortions(it) && it! as num > 0;
bool _isWhole(Object? it) => it is int && it > 0 && it <= 1000000000;
bool _isFlag(Object? it) => it == 0 || it == 1;
bool _isMoment(Object? it) =>
    it is int && it.abs() <= 8640000000000000; // What a DateTime can have.
bool _isId(Object? it) => it is String && isId(it);
_Check _oneOf(Set<String> words) => words.contains;

final _dayForm = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');
bool _isDay(Object? it) =>
    it is String &&
    _dayForm.hasMatch(it) &&
    DateTime.tryParse('${it}T00:00Z')?.toIso8601String().substring(0, 10) == it;
final _timeForm = RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$');
bool _isTime(Object? it) => it is String && _timeForm.hasMatch(it);
final _barcodeForm = RegExp(r'^[0-9]{1,40}$');
bool _isBarcode(Object? it) =>
    it is String && _barcodeForm.hasMatch(it) && it.length != 12;
bool _isUnit(Object? it) => _key(it) && !'$it'.contains(':');
final _source = _oneOf(const {'basic', 'own', 'product'});
final _per = _orNull(_oneOf(const {'g', 'ml'}));

bool _isIngredients(Object? it) {
  if (it is! String || it.length > mostPotBytesInFile) return false;
  try {
    if (utf8.encode(it).length > mostPotBytesInFile) return false;
    final list = jsonDecode(it);
    return list is List &&
        list.length <= _mostParts &&
        list.every(
          (it) =>
              it is Map<String, Object?> &&
              _part.entries.every((check) => check.value(it[check.key])),
        );
  } on FormatException {
    return false;
  }
}

/// The columns of an ingredient.
final Map<String, _Check> _part = {
  'position': (it) => it is int && it >= 0 && it <= 1000000000,
  'food_source': _source,
  'food_key': _key,
  'food_name': _name,
  'nutrients': _nutrients,
  'amount': _orNull(_isNumber),
  'unit': _key,
  'grams': _isNumber,
};

/// The columns of each kind without those that say who wrote it, as in
/// docs/DATA_FORMAT.md. A new column makes a new version of the cloud files.
final Map<SyncKind, Map<String, _Check>> _columns = {
  SyncKind.device: {'name': _orNull(_name)},
  SyncKind.folder: {'name': _name},
  SyncKind.recipe: {
    'origin_id': _orNull(_key),
    'name': _orNull(_name),
    'portions': _isPot,
    'meals_per_day': _orNull(_isWhole),
    'finished_weight_g': _orNull(_isAboveNothing),
    'is_shared': _isFlag,
    'note': _orNull(_text(mostNoteLength, least: 1)),
  },
  SyncKind.food: {
    'name': _name,
    'barcode': _orNull(_isBarcode),
    'copied_from_source': _orNull(_key),
    'copied_from_key': _orNull(_key),
    'nutrients': _nutrients,
    'values_per': _per,
  },
  SyncKind.product: {
    'barcode': _isBarcode,
    'name': _name,
    'source': _key,
    'fetched_at': _isMoment,
    'nutrients': _nutrients,
    'values_per': _per,
  },
  SyncKind.unitWeight: {
    'food_source': _source,
    'food_key': _key,
    'unit': _isUnit,
    'grams': _isAboveNothing,
  },
  SyncKind.pot: {
    'recipe_id': _orNull(_key),
    'name': _name,
    'cooked_on': _isDay,
    'portions': _isPot,
    'meals_per_day': _orNull(_isWhole),
    'finished_weight_g': _orNull(_isAboveNothing),
    'ingredients': _isIngredients,
  },
  SyncKind.potChange: {
    'pot_id': _key,
    'kind': _oneOf(const {'eaten', 'given', 'thrown', 'corrected'}),
    'portions': _isPortions,
    'day': _isDay,
    'time': _isTime,
    'counted': _orNull((it) => _isPortions(it) && it! as num >= 0),
    'counted_at': _orNull(_isMoment),
    'entry_id': _orNull(_isId),
  },
  SyncKind.dayEntry: {
    'day': _isDay,
    'time': _isTime,
    'kind': _oneOf(
      const {'basic', 'own', 'product', 'recipe', 'pot', 'number'}, //
    ),
    'source_key': _orNull(_key),
    'pot_change_id': _orNull(_key),
    'name': _name,
    'amount': _orNull(_isNumber),
    'unit': _key,
    'grams': _orNull(_isNumber),
    'nutrients': _nutrients,
    'whole_portions': _orNull(_isAboveNothing),
    'whole_grams': _orNull(_isAboveNothing),
  },
  SyncKind.target: {
    'valid_from': _isDay,
    'goal': _oneOf(const {'weight', 'muscle', 'lean', 'none'}),
    'is_own': _isFlag,
    'kcal_min': _orNull(_isNumber),
    'kcal_max': _orNull(_isNumber),
    'protein_min_g': _orNull(_isNumber),
    'protein_max_g': _orNull(_isNumber),
    'meal_kcal': _orNull(_isNumber),
    'meal_protein_g': _orNull(_isNumber),
  },
  SyncKind.bodyData: {
    'age': _orNull((it) => it is int && it >= 0 && it <= 150),
    'sex': _orNull(_key),
    'height_cm': _orNull(_isAboveNothing),
    'weight_kg': _orNull(_isAboveNothing),
    'wanted_weight_kg': _orNull(_isAboveNothing),
    'slim_weight_kg': _orNull(_isAboveNothing),
    'activity': _orNull(_key),
    'training': _orNull(_key),
  },
};

Never _refuse() => throw const FormatException('not as described');

Map<String, Object?> _object(Object? json, Set<String> known) =>
    json is Map<String, Object?> && json.keys.every(known.contains)
    ? json
    : _refuse();

List<Object?> _list(Object? json, int most) =>
    json is List && json.length <= most ? json : _refuse();

String _id(Object? json) => _isId(json) ? json! as String : _refuse();

/// A change number.
int _count(Object? json) =>
    json is int && json > 0 && json <= 1 << 52 ? json : _refuse();

int _moment(Object? json) => _isMoment(json) ? json! as int : _refuse();
int? _momentOrNull(Object? json) => json == null ? null : _moment(json);

/// Only there if it is so.
bool _flag(Map<String, Object?> json, String name) =>
    json.containsKey(name) && (json[name] == true || _refuse());
