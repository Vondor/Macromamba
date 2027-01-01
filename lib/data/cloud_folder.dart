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
/// tell. None may wait for ever: the connection has to give up after a while, as
/// nothing above it does.
abstract interface class CloudFolder {
  /// All files that lie directly in it. If a name is there more than once, as
  /// Drive allows, it is listed once, with the size of the file that [read] gives.
  Future<List<CloudEntry>> list();

  /// Null if there is no such file any more. Gives up with an exception once it
  /// has more than [most] bytes. Of more than one with this name it takes the one
  /// made last. What [write] has just made has to be found here at once, also if
  /// [list] does not show it yet.
  Future<Uint8List?> read(String name, {required int most});

  /// Makes a new file. Nobody else writes one with this [name].
  Future<void> write(String name, Uint8List bytes);

  /// All files with this [name]. Also right if there is none any more, or [list]
  /// has never shown it.
  Future<void> delete(String name);
}

/// What somebody can do something about.
enum CloudFolderProblem {
  /// There is no room for the file.
  full,

  /// The cloud does not let the app in any more: somebody has to sign in again.
  signInRefused,

  /// No internet, no answer in time, or anything else. Later it may work.
  unreachable,
}

/// The folder did not do what it was asked for. Holds no address and no name.
final class CloudFolderException implements Exception {
  const CloudFolderException([this.problem = CloudFolderProblem.unreachable]);

  final CloudFolderProblem problem;

  @override
  String toString() => 'CloudFolderException: ${problem.name}';
}
