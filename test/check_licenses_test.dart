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

  test('tells the licence texts of this repository apart', () {
    String text(String path) => File(path).readAsStringSync();
    expect(licencesIn(text('LICENSES/GPL-3.0-or-later.txt')), contains('GPL'));
    expect(licencesIn(text('LICENSES/CC0-1.0.txt')), {'CC0-1.0'});
  });

  test('does not pass an unknown or a restricted licence', () {
    expect(licencesIn('All rights reserved.'), {'unrecognised'});
    expect(
      licencesIn(
        'Redistribution and use in source and binary forms are permitted '
        'for non-commercial purposes.',
      ),
      contains('non-commercial'),
    );
  });
}
