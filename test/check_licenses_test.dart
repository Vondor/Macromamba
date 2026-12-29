// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../tools/check_licenses.dart';

void main() {
  // Read from the real files, so that a change of their shape shows here.
  final thirdParty = File('docs/THIRD_PARTY.md').readAsStringSync();
  final locked = lockedPackages(File('pubspec.lock').readAsStringSync());

  test('reads the allowlist of docs/THIRD_PARTY.md', () {
    expect(allowlist(thirdParty), {
      'MIT',
      'BSD-2-Clause',
      'BSD-3-Clause',
      'ISC',
      'Apache-2.0',
      'Zlib',
      'Unlicense',
      'CC0-1.0',
      'MPL-2.0',
      'LGPL-2.1-or-later',
      'LGPL-3.0-or-later',
      'GPL-3.0-or-later',
      'OFL-1.1',
    });
  });

  test('reads pubspec.lock and the rows of the direct dependencies', () {
    expect(locked['intl'], ('direct main', 'hosted', '0.20.3'));
    expect(locked['flutter'], ('direct main', 'sdk', '0.0.0'));
    expect(directRows(thirdParty)['intl'], ('0.20.3', 'BSD-3-Clause'));
  });

  final known = knownLicences(
    File('tools/known-licences.txt').readAsStringSync(),
  );
  final ofl = File('assets/fonts/OFL.txt').readAsStringSync();

  test('knows a text that was read, whoever holds the copyright', () {
    expect(licenceOf(ofl, known), 'OFL-1.1');
    expect(
      licenceOf('Copyright (c) 1999 Example Authors\n$ofl', known),
      'OFL-1.1',
    );
  });

  test('does not pass a known text with a condition added', () {
    for (final extra in [
      'The Software shall be used for Good, not Evil.',
      'Copyright 2026 Example Authors. Not for commercial use.',
    ]) {
      expect(licenceOf('$ofl\n$extra', known), startsWith('unread text'));
    }
  });

  test('does not pass an unknown or a missing text', () {
    expect(licenceOf('All rights reserved.', known), startsWith('unread text'));
    expect(licenceOf('', known), 'no licence text');
  });

  test('reads the version of the font', () {
    final font = File('assets/fonts/Figtree-Variable.ttf').readAsBytesSync();
    expect(fontVersion(font), directRows(thirdParty)['Figtree']!.$1);
  });
}
