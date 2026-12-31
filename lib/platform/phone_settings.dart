// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';

const _channel = MethodChannel('io.github.vondor.macromamba/settings');

/// Opens the page about this app in the phone's settings, where the user allows
/// it the camera. False if that did not work.
Future<bool> openPhoneSettings() async {
  try {
    return await _channel.invokeMethod<bool>('openAppSettings') ?? false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
