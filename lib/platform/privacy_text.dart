// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/services.dart';

const _channel = MethodChannel('io.github.vondor.macromamba/browser');

const _english =
    'https://github.com/Vondor/Macromamba/blob/main/docs/privacy.md';

/// Where the full privacy text stands, to be shown. It has an English and a
/// German part. What is opened is fixed in PrivacyText.kt.
String privacyTextAddress({required bool isGerman}) =>
    isGerman ? '$_english#datenschutz-macromamba' : _english;

/// Opens the full privacy text in the phone's browser, or in another app that
/// takes the link. False if there is none.
Future<bool> openPrivacyText({required bool isGerman}) async {
  try {
    return await _channel.invokeMethod<bool>('openPrivacyText', {
          'isGerman': isGerman,
        }) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    return false;
  }
}
