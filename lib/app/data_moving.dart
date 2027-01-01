// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:isolate';
import 'dart:typed_data';

import '../data/app_database.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../platform/user_files.dart';

/// The [bytes] of a file, what is in it, and whether it has a password.
typedef PreparedFile = ({Uint8List bytes, DataCounts counts, bool isLocked});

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

  /// Everything as it is now, ready to be written. With a [password] nobody can
  /// read it without.
  Future<PreparedFile> prepare({String? password}) async {
    final file = await _data.readAll(today: now());
    return (
      bytes: await _encode(
        file,
        password == null ? null : await composed(password),
      ),
      counts: countsOf(file),
      isLocked: password != null,
    );
  }

  Future<void> write(FilePlace place, PreparedFile file) =>
      writeFile(place, file.bytes);

  /// If the file has a password and none is given, that is a
  /// [FileProblem.locked].
  Future<DataFile> read(FilePlace place, {String? password}) async {
    try {
      return await _decode(
        await readFile(place, most: mostBytes),
        password == null ? null : await composed(password),
      );
    } on UserFileException catch (error) {
      if (error.problem != UserFileProblem.tooLarge) rethrow;
      throw const DataFileException(FileProblem.damaged);
    }
  }

  Future<AddedData> add(DataFile file) => _data.add(file);

  // Static, so that nothing but the argument goes to the other side.
  static Future<Uint8List> _encode(DataFile file, String? password) =>
      Isolate.run(
        () => password == null
            ? encodeDataFile(file)
            : encodeLockedDataFile(file, password),
      );
  static Future<DataFile> _decode(Uint8List bytes, String? password) =>
      Isolate.run(
        () => password == null
            ? decodeDataFile(bytes)
            : decodeLockedDataFile(bytes, password),
      );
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
