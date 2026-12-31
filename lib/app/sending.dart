// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/widgets.dart' show StringCharacters;

import '../data/app_database.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../platform/user_files.dart';

/// The [bytes] of a file for somebody else, and the [content] that a page shows
/// of it: what the receiving app reads out of the same bytes.
typedef FileToSend = ({Uint8List bytes, DataFile content});

/// Sends recipes to somebody through another app (docs/DATA_FORMAT.md, "A file
/// for somebody else").
class Sending {
  Sending(AppDatabase store, {this.now = DateTime.now})
    : _data = DataFileStore(store);

  final DataFileStore _data;
  final DateTime Function() now;

  /// What is [picked], as it is now. To compare it with one from before, take the
  /// day of that one, [savedOn]. Throws a StoreException, or a
  /// [DataFileException] if it is too much for a file.
  Future<FileToSend> prepare(Picked picked, {DateTime? savedOn}) async =>
      _encode(await _data.readPicked(picked, today: savedOn ?? now()));

  /// Shows the apps of the phone that can take the file, and is over when
  /// that window is closed. Nobody knows then whether it was sent. Throws a
  /// [UserFileException] if the window did not open.
  Future<void> send(FileToSend file, String name) => sendFile(name, file.bytes);

  // Static, so that nothing but the argument goes to the other side.
  static Future<FileToSend> _encode(DataFile file) => Isolate.run(() {
    final bytes = encodeDataFile(file);
    return (bytes: bytes, content: decodeDataFile(bytes));
  });
}

/// What a file is called that has [what] in it, such as
/// "Macromamba-Chili-con-carne.json". Only letters and digits of any language
/// are left of it: other apps and phones trip over the rest, and signs that
/// nobody sees could make a file look like one of another kind.
String sentFileName(String what) {
  final words = what
      .replaceAll(_noLetters, '-')
      .replaceAll(RegExp('^-+|-+\$'), '');
  final name = StringBuffer();
  var bytes = 0;
  for (final letter in words.characters.take(60)) {
    // Android takes 255 for the whole name, and a letter can have many accents.
    bytes += utf8.encode(letter).length;
    if (bytes > 180) break;
    name.write(letter);
  }
  final short = name.toString().replaceAll(RegExp(r'-+$'), '');
  return 'Macromamba${short.isEmpty ? '' : '-'}$short.json';
}

/// Among the letters and accents some have nothing to see either: those that
/// choose between two looks of a sign, joiners, and Korean fillers.
final _noLetters = RegExp(
  r'([^\p{L}\p{M}\p{N}]|\p{Default_Ignorable_Code_Point}|\p{Me})+',
  unicode: true,
);
