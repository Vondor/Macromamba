// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';

import 'package:sqflite/sqlite_api.dart';

import '../domain/sync/content.dart';
import '../domain/sync/thing.dart';
import 'tables.dart';

/// Between the table `version` (docs/DATA_FORMAT.md, "Who wrote what") and the
/// things of `lib/domain/sync/`. What is used of a thing lies in its own table
/// and is not written a second time; `is_in_row` says so.

/// Reads with a SELECT, inside of a transaction.
typedef Reader = Future<List<Map<String, Object?>>> Function(
  String sql, [
  List<Object?>? arguments,
]);

/// Stands for the content that the thing's own row has, as long as nobody needs
/// to know which that is.
const contentOfRow = Content({'': true});

/// Android hands over 2 MB at a time, and a letter can have four bytes.
const _mostLetters = 400000;

/// SQLite on old phones takes 999 arguments at most.
const _mostArguments = 500;

/// The things of [kind] with these [ids], or all. The content of the row is
/// [contentOfRow].
Future<Map<String, Thing>> readVersions(
  Reader select,
  SyncKind kind, {
  Iterable<String>? ids,
}) async {
  final table = SyncedTable.of(kind).sqlName;
  final things = <String, Thing>{};
  Future<void> read(String where, List<Object?> arguments) async {
    final its = <String, List<(String, Version)>>{};
    for (final row in await select('''
SELECT id, part, written_by, written_no, written_at, is_in_row, folder_id,
    deleted_at, beaten_by, passed_at, is_erased, is_gone_with_pot, is_replaced,
    is_copy, knew, length(content) AS length,
    CASE WHEN length(content) <= $_mostLetters THEN content END AS content
  FROM version WHERE table_name = '$table'$where''', arguments)) {
      (its[row['id']! as String] ??= []).add((
        row['part']! as String,
        _versionOf(row, switch (row['length']) {
          final int length when length > _mostLetters => await _readLong(
            select,
            table,
            row,
            length,
          ),
          _ => row['content'] as String?,
        }),
      ));
    }
    for (final MapEntry(key: id, value: all) in its.entries) {
      Versions of(String part) => {
        for (final (its, it) in all)
          if (its == part) it.id: it,
      };
      things[id] = Thing(
        contents: of('content'),
        returns: of('return'),
        moves: of('move'),
      );
    }
  }

  if (ids == null) {
    await read('', const []);
  } else {
    for (final some in _inParts(ids)) {
      await read(' AND id IN (${_marks(some)})', some);
    }
  }
  return things;
}

Future<String> _readLong(
  Reader select,
  String table,
  Map<String, Object?> row,
  int length,
) async {
  final text = StringBuffer();
  for (var i = 1; i <= length; i += _mostLetters) {
    text.write(
      (await select(
        '''
SELECT substr(content, $i, $_mostLetters) AS some FROM version
  WHERE table_name = ? AND id = ? AND part = ? AND written_by = ?
    AND written_no = ?''',
        [table, row['id'], row['part'], row['written_by'], row['written_no']],
      )).single['some'],
    );
  }
  return '$text';
}

Version _versionOf(Map<String, Object?> row, String? content) {
  bool flag(String name) => row[name] == 1;
  return Version(
    (by: row['written_by']! as String, no: row['written_no']! as int),
    at: row['written_at']! as int,
    content: flag('is_in_row')
        ? contentOfRow
        : content == null
        ? null
        : decodeContent(content),
    folderId: row['folder_id'] as String?,
    deletedAt: row['deleted_at'] as int?,
    beatenBy: {
      if (row['beaten_by'] case final String text)
        for (final [String by, int no, int at] in jsonDecode(text) as List)
          (by: by, no: no): at,
    },
    passedAt: row['passed_at'] as int?,
    isErased: flag('is_erased'),
    isGoneWithPot: flag('is_gone_with_pot'),
    isReplaced: flag('is_replaced'),
    isCopy: flag('is_copy'),
    knew: switch (row['knew']) {
      final String text => {...(jsonDecode(text) as List).cast<String>()},
      _ => null,
    },
  );
}

String encodeContent(Content it) => jsonEncode({
  'values': it.values,
  if (it.parts.isNotEmpty) 'parts': it.parts,
});

Content decodeContent(String text) {
  final it = jsonDecode(text) as Map<String, Object?>;
  return Content(
    it['values']! as Map<String, Object?>,
    parts: [...?(it['parts'] as List?)?.cast<Map<String, Object?>>()],
  );
}

/// Writes what is different in [now] from what is stored, [before]. [row] is the
/// content that the thing's own row has, or null if it has none any more.
void writeVersions(
  Batch batch,
  SyncKind kind,
  String id, {
  required Thing? before,
  required Thing now,
  required Content? row,
}) {
  final table = SyncedTable.of(kind).sqlName;
  for (final (part, old, its) in [
    ('content', before?.contents, now.contents),
    ('return', before?.returns, now.returns),
    ('move', before?.moves, now.moves),
  ]) {
    for (final it in old?.keys ?? const <WriteId>[]) {
      if (its.containsKey(it)) continue;
      batch.delete(
        'version',
        where:
            'table_name = ? AND id = ? AND part = ? AND written_by = ? '
            'AND written_no = ?',
        whereArgs: [table, id, part, it.by, it.no],
      );
    }
    for (final it in its.values) {
      // One that stays as it is can have been in the row until now, or is now.
      if (old?[it.id] == it &&
          _isInRow(it.content, before?.content) == _isInRow(it.content, row)) {
        continue;
      }
      batch.insert(
        'version',
        rowOfVersion(table, id, part, it, row: row),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }
}

bool _isInRow(Content? content, Content? row) =>
    content != null && row != null && content.isSameAs(row);

Map<String, Object?> rowOfVersion(
  String table,
  String id,
  String part,
  Version it, {
  required Content? row,
}) {
  final content = it.content;
  final isInRow = _isInRow(content, row);
  int flag(bool it) => it ? 1 : 0;
  return {
    'table_name': table,
    'id': id,
    'part': part,
    'written_by': it.id.by,
    'written_no': it.id.no,
    'written_at': it.at,
    'is_in_row': flag(isInRow),
    'content': content == null || isInRow ? null : encodeContent(content),
    'folder_id': it.folderId,
    'deleted_at': it.deletedAt,
    'beaten_by': it.beatenBy.isEmpty
        ? null
        : jsonEncode([
            for (final MapEntry(key: by, value: at) in it.beatenBy.entries)
              [by.by, by.no, at],
          ]),
    'passed_at': it.passedAt,
    'is_erased': flag(it.isErased),
    'is_gone_with_pot': flag(it.isGoneWithPot),
    'is_replaced': flag(it.isReplaced),
    'is_copy': flag(it.isCopy),
    'knew': switch (it.knew) {
      final ids? => jsonEncode(ids.toList()..sort()),
      null => null,
    },
  };
}

/// Whether a version has a content of its own beside that of the row.
bool hasOwnContents(Thing thing) => thing.all.any(
  (it) => it.content != null && !identical(it.content, contentOfRow),
);

/// [thing] with [content] in the place of [contentOfRow].
Thing withRow(Thing thing, Content? content) => thing.mapped(
  (it) => identical(it.content, contentOfRow) ? it.withContent(content) : it,
);

/// The columns of the rows that are no content: who wrote them and when, where a
/// recipe is, and what only the copy has in which a recipe is changed.
const _notContent = {
  ...syncColumns,
  ...editColumns,
  'folder_id',
  'folder_set_at',
  'begun_by',
  'begun_no',
};

/// What the rows of [kind] with these [ids] have, or all of them. Of recipes only
/// the saved ones are shared; the others stay on this phone.
Future<Map<String, Content>> readContents(
  Reader select,
  SyncKind kind, {
  Iterable<String>? ids,
}) async {
  final table = SyncedTable.of(kind).sqlName;
  final isRecipe = kind == SyncKind.recipe;
  final contents = <String, Content>{};
  Future<void> read(String where, List<Object?> arguments) async {
    final parts = <Object?, List<Map<String, Object?>>>{};
    if (isRecipe) {
      for (final row in await select('''
SELECT i.* FROM recipe_ingredient i JOIN recipe t ON t.id = i.recipe_id
  WHERE t.kind = 'saved' AND i.deleted_at IS NULL$where
  ORDER BY i.recipe_id, i.position, i.id''', arguments)) {
        (parts[row['recipe_id']] ??= []).add(
          _without(row, const {...syncColumns, 'recipe_id'}),
        );
      }
    }
    for (final row in await select(
      'SELECT t.* FROM $table t '
      "WHERE ${isRecipe ? "t.kind = 'saved'" : '1'}$where",
      arguments,
    )) {
      contents[row['id']! as String] = Content(
        _without(row, isRecipe ? const {..._notContent, 'kind'} : _notContent),
        parts: parts[row['id']] ?? const [],
      );
    }
  }

  if (ids == null) {
    await read('', const []);
  } else {
    for (final some in _inParts(ids)) {
      await read(' AND t.id IN (${_marks(some)})', some);
    }
  }
  return contents;
}

Map<String, Object?> _without(Map<String, Object?> row, Set<String> columns) =>
    {
      for (final MapEntry(:key, :value) in row.entries)
        if (!columns.contains(key)) key: value,
    };

Iterable<List<String>> _inParts(Iterable<String> ids) sync* {
  final all = ids.toList();
  for (var i = 0; i < all.length; i += _mostArguments) {
    yield all.sublist(i, (i + _mostArguments).clamp(0, all.length));
  }
}

String _marks(List<String> ids) => List.filled(ids.length, '?').join(', ');

/// The own foods that are erased here and were corrections of the package
/// [product]. Only what another device has said of them is still known.
Future<List<String>> erasedCorrections(
  DatabaseExecutor db,
  String product,
) async => [
  for (final row in await db.rawQuery(
    "SELECT id, content FROM version WHERE table_name = 'food' "
    'AND content IS NOT NULL AND instr(content, ?) > 0 '
    'AND id NOT IN (SELECT id FROM food)',
    [product],
  ))
    if (decodeContent(row['content']! as String).values
        case {'copied_from_source': 'product', 'copied_from_key': final key}
        when key == product)
      row['id']! as String,
];

/// The ingredients made of one food become ones of another in every version of a
/// recipe that lies beside its row, as they do in the rows.
Future<void> replaceFoodInVersions(
  DatabaseExecutor db, {
  required (String source, String key) from,
  required (String source, String key) to,
}) async {
  for (final row in await db.rawQuery(
    "SELECT id FROM version WHERE table_name = 'recipe' "
    'AND content IS NOT NULL AND instr(content, ?) > 0 GROUP BY id',
    [from.$2],
  )) {
    final id = row['id']! as String;
    final thing = (await readVersions(
      db.rawQuery,
      SyncKind.recipe,
      ids: [id],
    ))[id]!;
    bool isFrom(Map<String, Object?> it) =>
        it['food_source'] == from.$1 && it['food_key'] == from.$2;
    final now = thing.mapped((it) {
      final content = it.content;
      return content == null || !content.parts.any(isFrom)
          ? it
          : it.withContent(
              Content(
                content.values,
                parts: [
                  for (final part in content.parts)
                    isFrom(part)
                        ? {...part, 'food_source': to.$1, 'food_key': to.$2}
                        : part,
                ],
              ),
            );
    });
    final batch = db.batch();
    writeVersions(
      batch,
      SyncKind.recipe,
      id,
      before: thing,
      now: now,
      row: contentOfRow,
    );
    await batch.commit(noResult: true);
  }
}
