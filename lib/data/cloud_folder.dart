// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

/// A file in a [CloudFolder], and how many bytes it has.
typedef CloudEntry = ({String name, int size});

/// The app's folder in the user's own cloud, as little as WebDAV and Google Drive
/// both have. Nothing else is assumed (docs/DATA_FORMAT.md, "What is assumed of
/// the folder"): no file is ever written over, renamed or locked, a [write] may
/// stop half-way and leave a part of the file, and [list] may be late.
///
/// Each throws a [CloudFolderException] if it could not be done, or nobody can
/// tell.
abstract interface class CloudFolder {
  /// All files that lie directly in it. If the same name is there twice, as Drive
  /// allows, it is listed once.
  Future<List<CloudEntry>> list();

  /// Null if there is no such file any more. Gives up with an exception once it
  /// has more than [most] bytes.
  Future<Uint8List?> read(String name, {required int most});

  /// Makes a new file. Nobody else writes one with this [name].
  Future<void> write(String name, Uint8List bytes);

  /// Also right if there is no such file any more.
  Future<void> delete(String name);
}

/// The folder can't be reached, or it did not do what it was asked for. Holds no
/// address and no name.
final class CloudFolderException implements Exception {
  const CloudFolderException();
}
