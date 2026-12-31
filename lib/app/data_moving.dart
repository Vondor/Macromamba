// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:isolate';
import 'dart:typed_data';

import '../data/app_database.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../platform/user_files.dart';

/// The [bytes] of a file, and what is in it.
typedef PreparedFile = ({Uint8List bytes, DataCounts counts});

/// Moves the recipes, foods, pots and days through a file of the user's own.
/// Turning them into bytes and back is done beside the pages, which stay alive.
///
/// All throw a StoreException if it is about the data on the phone, a
/// [DataFileException] if it is about what is in the file, and a
/// [UserFileException] if the file can't be reached.
class DataMoving {
  DataMoving(AppDatabase store, {this.now = DateTime.now})
    : _data = DataFileStore(store);

  final DataFileStore _data;
  final DateTime Function() now;

  /// Such as "Macromamba-2026-12-27.json".
  String get newFileName =>
      'Macromamba-${now().toIso8601String().substring(0, 10)}.json';

  /// What [prepare] would find.
  Future<DataCounts> count() => _data.count();

  /// Everything as it is now, ready to be written.
  Future<PreparedFile> prepare() async {
    final file = await _data.readAll(today: now());
    return (bytes: await _encode(file), counts: countsOf(file));
  }

  Future<void> write(FilePlace place, PreparedFile file) =>
      writeFile(place, file.bytes);

  Future<DataFile> read(FilePlace place) async {
    try {
      return await _decode(await readFile(place, most: mostBytes));
    } on UserFileException catch (error) {
      if (error.problem != UserFileProblem.tooLarge) rethrow;
      throw const DataFileException(FileProblem.damaged);
    }
  }

  Future<AddedData> add(DataFile file) => _data.add(file);

  // Static, so that nothing but the argument goes to the other side.
  static Future<Uint8List> _encode(DataFile file) =>
      Isolate.run(() => encodeDataFile(file));
  static Future<DataFile> _decode(Uint8List bytes) =>
      Isolate.run(() => decodeDataFile(bytes));
}

DataCounts countsOf(DataFile file) => (
  recipes: file.recipes.length,
  foods: file.foods.length,
  products: file.products.length,
  weights: file.weights.length,
  folders: file.folders.length,
  pots: file.pots.length,
  eaten: file.eaten.length,
);
