// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('io.github.vondor.macromamba/files');

/// The folder that Android leaves out of every backup and of the direct copy
/// to a new phone (docs/ARCHITECTURE.md). The other side is MainActivity.kt.
Future<Directory> noBackupFolder() async =>
    Directory((await _channel.invokeMethod<String>('noBackupFolder'))!);
