// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import '../data/app_database.dart';
import '../data/data_file.dart';
import '../data/data_file_store.dart';
import '../platform/user_files.dart';
import '../widgets/app_text.dart' show shortened;
import 'data_moving.dart';

/// Takes in a file that somebody else has sent. It is read by the same code as
/// one that the user picks (`DataMoving`), and added by the same code.
///
/// All throw a StoreException if it is about the data on the phone, a
/// [DataFileException] if it is about what is in the file, and a
/// [UserFileException] if the file can't be reached.
class Receiving {
  Receiving(AppDatabase store)
    : _data = DataFileStore(store),
      _moving = DataMoving(store);

  final DataFileStore _data;
  final DataMoving _moving;

  /// What is at [place] beside what is on this phone. Changes nothing. Null
  /// stands for something that can't be read. The [password] as for
  /// [DataMoving.read].
  Future<ReceivedFile> read(FilePlace? place, {String? password}) async {
    if (place == null) throw const UserFileException(UserFileProblem.other);
    final file = await _moving.read(place, password: password);
    // Nobody cooks that, and a page about it would not end.
    if (file.recipes.any((it) => it.ingredients.length > _mostIngredients)) {
      throw const DataFileException(FileProblem.damaged);
    }
    final (it, hasCutNames) = _withShortNames(file);
    return _data.look(it, hasCutNames: hasCutNames);
  }

  static const _mostIngredients = 1000;

  /// The same file, whose recipes go [into] another folder.
  Future<ReceivedFile> putInto(ReceivedFile file, IntoFolder into) =>
      _data.look(file.whole, into: into, hasCutNames: file.hasCutNames);

  /// Adds what was [shown]. The answer is not [ReceivedFile.isKept] if something
  /// else would come of it by now; then nothing was added.
  Future<ReceivedFile> keep(ReceivedFile shown) => _data.keep(shown);
}

/// More than the app takes from somebody who types, with room for a number
/// behind it, and than it keeps from Open Food Facts. So nothing that somebody
/// has made with the app is changed.
const mostLettersOfName = 120;

/// [file] with the names that are saved, and whether any was longer.
(DataFile, bool) _withShortNames(DataFile file) {
  var hasCut = false;
  String cut(String name) {
    final short = shortened(name, most: mostLettersOfName);
    if (short != name) hasCut = true;
    return short;
  }

  final short = file.withNames(cut);
  return (short, hasCut);
}
