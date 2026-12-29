// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';
import 'dart:math';

final _random = Random.secure();

/// 128 random bits as 32 hexadecimal characters: the id of a device or a row.
String newId() => [
  for (var i = 0; i < 16; i++)
    _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
].join();

/// This phone's id. It lies in a file of its own in a folder that Android
/// copies to no other phone, and not only in the database, which it may copy:
/// two phones must never write under the same id.
class DeviceIdFile {
  const DeviceIdFile(this.folder);

  final Directory folder;

  File get _file => File('${folder.path}/device_id');

  /// Whether this phone ever had an id, even one that cannot be read any more.
  Future<bool> exists() => _file.exists();

  /// Null if there is none, or none that can be used.
  Future<String?> read() async {
    if (!await _file.exists()) return null;
    final text = String.fromCharCodes(await _file.readAsBytes());
    return RegExp(r'^[0-9a-f]{32}$').hasMatch(text) ? text : null;
  }

  Future<void> write(String id) async {
    await folder.create(recursive: true);
    final unfinished = File('${_file.path}.tmp');
    await unfinished.writeAsString(id, flush: true);
    await unfinished.rename(_file.path);
  }
}
