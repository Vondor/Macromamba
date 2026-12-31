// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';

const _channel = MethodChannel('io.github.vondor.macromamba/files');

/// Why a file could not be picked, written or read.
enum UserFileProblem {
  /// The phone has no window to pick files in, or an app to send one with.
  noWindow,

  /// No room left where the file goes.
  full,

  /// It is larger than what was asked for.
  tooLarge,
  other,
}

class UserFileException implements Exception {
  const UserFileException(
    this.problem, {
    this.isLeft = false,
    this.isOldLost = false,
  });

  final UserFileProblem problem;

  /// A file that is not whole may be left where it was to be written.
  final bool isLeft;

  /// The user picked a file that was there already, and its content is gone.
  final bool isOldLost;

  @override
  String toString() => 'UserFileException: ${problem.name}';
}

/// Where a picked file lies: an address that Android has let the app into.
typedef FilePlace = String;

/// A file that was picked before Android closed the app behind the window.
/// [isNew] if it is to be written.
typedef PickedFile = ({FilePlace place, bool isNew});

/// Asks where to put a new file, in Android's own window. Null if the user
/// closed it. Android makes the empty file itself. The other side of all of
/// these is UserFiles.kt; all throw a [UserFileException].
Future<FilePlace?> pickNewFile(String name) =>
    _call<String>('pickNewFile', {'name': name});

/// Asks for a file that is there, in Android's own window.
Future<FilePlace?> pickFile() => _call<String>('pickFile');

/// Ends without an error only if all [bytes] are written.
Future<void> writeFile(FilePlace place, Uint8List bytes) =>
    _call<Object?>('writeFile', {'place': place, 'bytes': bytes});

/// Not more than [most] bytes.
Future<Uint8List> readFile(FilePlace place, {required int most}) async =>
    await _call<Uint8List>('readFile', {'place': place, 'most': most}) ??
    (throw const UserFileException(UserFileProblem.other));

/// The answer that came when nobody waited for it any more, once.
Future<PickedFile?> takePicked() async =>
    switch (await _call<Map<Object?, Object?>>('takePicked')) {
      {'place': final String place, 'isNew': final bool isNew} => (
        place: place,
        isNew: isNew,
      ),
      _ => null,
    };

/// Shows the apps that can take a file with this [name] and these [bytes], in
/// Android's own window. Is over when the user is back, whether they picked one
/// or not: Android does not say. The other side of this one is SentFiles.kt.
Future<void> sendFile(String name, Uint8List bytes) =>
    _call<Object?>('sendFile', {'name': name, 'bytes': bytes});

Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
  try {
    return await _channel.invokeMethod<T>(method, arguments);
  } on PlatformException catch (error) {
    final details = error.details;
    throw UserFileException(
      switch (error.code) {
        'noWindow' => UserFileProblem.noWindow,
        'full' => UserFileProblem.full,
        'tooLarge' => UserFileProblem.tooLarge,
        _ => UserFileProblem.other,
      },
      isLeft: details is Map && details['isLeft'] == true,
      isOldLost: details is Map && details['isOldLost'] == true,
    );
  } on MissingPluginException {
    throw const UserFileException(UserFileProblem.other);
  }
}
