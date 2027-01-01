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
/// [isNew] if it is to be written, and [isLocked] if that was to be with a
/// password. The password itself is gone.
typedef PickedFile = ({FilePlace place, bool isNew, bool isLocked});

/// Asks where to put a new file, in Android's own window. Null if the user
/// closed it. Android makes the empty file itself. [isLocked] comes back with
/// [takePicked]. The other side of all of these is UserFiles.kt; all throw a
/// [UserFileException].
Future<FilePlace?> pickNewFile(String name, {bool isLocked = false}) =>
    _call<String>('pickNewFile', {'name': name, 'isLocked': isLocked});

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
      {
        'place': final String place,
        'isNew': final bool isNew,
        'isLocked': final bool isLocked,
      } =>
        (place: place, isNew: isNew, isLocked: isLocked),
      _ => null,
    };

/// [password] with every letter in one sign: a keyboard can send "ż" as one or
/// as "z" and a dot, which look the same and are other bytes (Unicode's NFC).
Future<String> composed(String password) async =>
    await _call<String>('composed', {'text': password}) ??
    (throw const UserFileException(UserFileProblem.other));

/// A file that another app has handed over. Without a [place] it is something
/// that this app can't read. The [id] is for [forgetOpened].
typedef OpenedFile = ({int id, FilePlace? place});

/// The next file that was opened with this app or shared with it, once. Null if
/// there is none. The other side is OpenedFiles.kt.
Future<OpenedFile?> takeOpened() async =>
    switch (await _call<Map<Object?, Object?>>('takeOpened')) {
      {'id': final int id, 'place': final String? place} => (
        id: id,
        place: place,
      ),
      _ => null,
    };

/// The user is done with it. Otherwise [takeOpened] has it again if Android ends
/// the app and brings it back.
Future<void> forgetOpened(int id) => _call<Object?>('forgetOpened', {'id': id});

/// Calls [told] whenever there is a new one for [takeOpened] while the app is
/// open. Null ends it.
void whenFileOpened(void Function()? told) => _channel.setMethodCallHandler(
  told == null
      ? null
      : (call) async {
          if (call.method != 'fileOpened') throw MissingPluginException();
          told();
        },
);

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
