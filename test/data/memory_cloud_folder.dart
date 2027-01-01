// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:typed_data';

import 'package:macromamba/data/cloud_folder.dart';

/// The app or the phone stopped here: nothing after it has happened.
final class Stopped extends Error {}

/// A folder in the user's cloud, in memory. Each device has one of its own on the
/// same [files], so that only one of them can fail.
base class MemoryCloudFolder implements CloudFolder {
  MemoryCloudFolder([Map<String, Uint8List>? files]) : files = files ?? {};

  final Map<String, Uint8List> files;

  /// What was done so far.
  final done = <String>[];

  /// From this call on the folder does not answer, or the app is [Stopped]. An
  /// upload is cut off half-way then.
  int? failAt, stopAt;

  /// Deleting does not work.
  bool keepsAll = false;

  /// What is wrong if something fails.
  CloudFolderProblem problem = CloudFolderProblem.unreachable;

  /// So many bytes fit into one file, as if the cloud were nearly full.
  int? room;

  /// Changes what arrives of a file.
  Uint8List Function(String name, Uint8List bytes)? arrives;

  /// What [list] says of it, instead of what is there.
  Iterable<String> Function(Iterable<String> names)? shows;

  void reset() {
    failAt = stopAt = null;
    done.clear();
  }

  void _next(String what, [void Function()? half]) {
    if (done.length == stopAt) {
      half?.call();
      throw Stopped();
    }
    if (failAt case final at? when done.length >= at) {
      if (done.length == at) half?.call();
      done.add('no $what');
      throw CloudFolderException(problem);
    }
    done.add(what);
  }

  @override
  Future<List<CloudEntry>> list() async {
    _next('list');
    final names = files.keys.toList();
    return [
      for (final it in shows?.call(names) ?? names)
        (name: it, size: files[it]!.length),
    ];
  }

  @override
  Future<Uint8List?> read(String name, {required int most}) async {
    _next('read $name');
    final bytes = files[name];
    if (bytes != null && bytes.length > most) {
      throw const CloudFolderException();
    }
    return bytes == null
        ? null
        : Uint8List.fromList(arrives?.call(name, bytes) ?? bytes);
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    if (files.containsKey(name)) throw StateError('written twice: $name');
    _next('write $name', () {
      files[name] = Uint8List.sublistView(bytes, 0, bytes.length ~/ 2);
    });
    if (bytes.length > (room ?? bytes.length)) {
      throw const CloudFolderException(CloudFolderProblem.full);
    }
    files[name] = Uint8List.fromList(bytes);
  }

  @override
  Future<void> delete(String name) async {
    _next('delete $name');
    if (keepsAll) throw CloudFolderException(problem);
    files.remove(name);
  }
}
