// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// Run through tools/check-licenses.sh. Checks that
//   - every package in pubspec.lock, direct or not, has a licence on the
//     allowlist in docs/THIRD_PARTY.md, read from the package's own licence
//     file (SDK packages: Flutter's LICENSE);
//   - every direct package has a row in THIRD_PARTY.md with its version and
//     licence, and every font family one with the version and licence in use.
// The whole text counts, not a phrase in it: a text that is not in
// tools/known-licences.txt fails until a person has read and listed it.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Copyright lines name people and years, so they differ between packages with
/// the same licence. A line that sets a condition is not one of them.
bool _isCopyrightLine(String line) =>
    RegExp(
      r'^\s*(//\s*)?copyright\b.*\d{4}',
      caseSensitive: false,
    ).hasMatch(line) &&
    !RegExp(
      r'\b(not|only|licen[cs]e|permi\w+|prohibit\w*|must|may)\b',
      caseSensitive: false,
    ).hasMatch(line);

/// The words of a licence text without copyright lines, case, line breaks and
/// punctuation.
String normalised(String text) => const LineSplitter()
    .convert(text)
    .where((line) => !_isCopyrightLine(line))
    .join('\n')
    .toLowerCase()
    .replaceAll(RegExp('[^a-z0-9]+'), ' ')
    .trim();

/// Identifies a whole licence text, so that an added condition changes it.
/// Git computes it, because the app needs no hashing package of its own.
String fingerprint(String text) {
  final folder = Directory.systemTemp.createTempSync('licence');
  try {
    final file = File('${folder.path}/text')
      ..writeAsStringSync(normalised(text));
    final result = Process.runSync('git', [
      'hash-object',
      '--no-filters',
      file.path,
    ]);
    if (result.exitCode != 0) throw StateError('git: ${result.stderr}');
    return (result.stdout as String).trim();
  } finally {
    folder.deleteSync(recursive: true);
  }
}

/// The texts a person has read, from tools/known-licences.txt: fingerprint to
/// SPDX id.
Map<String, String> knownLicences(String list) => {
  for (final line in const LineSplitter().convert(list))
    if (line.split('#').first.trim().split(RegExp(r'\s+')) case [
      final print,
      final id,
    ])
      print: id,
};

/// The SPDX id of [text], or what to do if nobody has read it yet.
String licenceOf(String text, Map<String, String> known) {
  if (normalised(text).isEmpty) return 'no licence text';
  final print = fingerprint(text);
  return known[print] ?? 'unread text $print';
}

/// The ids listed in the first paragraph below "## Licence allowlist".
Set<String> allowlist(String thirdParty) {
  final section = thirdParty.split('## Licence allowlist').last.trimLeft();
  return section
      .split(RegExp(r'\r?\n\r?\n'))
      .first
      .split(RegExp(r',\s*(?:and\s+)?|\s+and\s+'))
      .map((item) => item.trim().split(' ').first)
      .toSet();
}

/// Rows of the table "## Direct dependencies": name to (version, licence).
Map<String, (String, String)> directRows(String thirdParty) {
  final section = thirdParty
      .split('## Direct dependencies')
      .last
      .split('\n## ')
      .first;
  return {
    for (final line in section.split('\n'))
      if (line.startsWith('|'))
        if (line.split('|').map((cell) => cell.trim()).toList() case [
          _,
          final name,
          final version,
          final licence,
          ...,
        ])
          name: (version, licence),
  };
}

/// The packages of a pubspec.lock: name to (dependency, source, version).
Map<String, (String, String, String)> lockedPackages(String lock) {
  final packages = <String, Map<String, String>>{};
  var inPackages = false;
  String? name;
  for (final line in const LineSplitter().convert(lock)) {
    if (!line.startsWith(' ')) inPackages = line == 'packages:';
    if (!inPackages) continue;
    final package = RegExp(r'^  (\S+):$').firstMatch(line);
    if (package != null) name = package[1];
    final field = RegExp(r'^    (\w+): "?([^"]*)"?$').firstMatch(line);
    if (field != null && name != null) {
      (packages[name] ??= {})[field[1]!] = field[2]!;
    }
  }
  return {
    for (final MapEntry(:key, :value) in packages.entries)
      key: (value['dependency']!, value['source']!, value['version']!),
  };
}

/// The version in a TrueType font's name table (name 5, "Version 2.002").
String fontVersion(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  for (var table = 0; table < data.getUint16(4); table++) {
    final entry = 12 + table * 16;
    if (ascii.decode(bytes.sublist(entry, entry + 4)) != 'name') continue;
    final names = data.getUint32(entry + 8);
    final strings = names + data.getUint16(names + 4);
    for (var i = 0; i < data.getUint16(names + 2); i++) {
      final record = names + 6 + i * 12;
      if (data.getUint16(record + 6) != 5) continue;
      final start = strings + data.getUint16(record + 10);
      final text = bytes.sublist(start, start + data.getUint16(record + 8));
      // Windows and Unicode names are UTF-16; its zero bytes drop out here.
      final plain = String.fromCharCodes(text.where((byte) => byte != 0));
      return RegExp(r'\d+\.\d+').firstMatch(plain)?[0] ?? 'unknown';
    }
  }
  return 'unknown';
}

String _licenceFile(Directory package) {
  final files = package.listSync().whereType<File>().where(
    (file) => RegExp(
      r'^(licen[cs]e|copying)(\.\w+)?$',
      caseSensitive: false,
    ).hasMatch(file.uri.pathSegments.last),
  );
  return files.map((file) => file.readAsStringSync()).join('\n');
}

void main() {
  final thirdParty = File('docs/THIRD_PARTY.md').readAsStringSync();
  final allowed = allowlist(thirdParty);
  final rows = directRows(thirdParty);
  final locked = lockedPackages(File('pubspec.lock').readAsStringSync());
  final known = knownLicences(
    File('tools/known-licences.txt').readAsStringSync(),
  );
  final configFile = File('.dart_tool/package_config.json').absolute;
  final config = jsonDecode(configFile.readAsStringSync()) as Map;
  final roots = {
    for (final package in (config['packages'] as List).cast<Map>())
      package['name'] as String: Directory.fromUri(
        configFile.uri.resolve('${package['rootUri']}/'),
      ),
  };
  // <flutter>/packages/flutter
  final flutter = roots['flutter']!.parent.parent;
  final flutterLicence = File('${flutter.path}/LICENSE').readAsStringSync();
  final flutterVersion = RegExp(
    r'^  flutter: (\S+)$',
    multiLine: true,
  ).firstMatch(File('pubspec.yaml').readAsStringSync())![1]!;

  final problems = <String>[];
  if (locked.isEmpty) problems.add('no packages read from pubspec.lock');

  void checkRow(String name, String version, String found) {
    final row = rows[name];
    if (row == null) {
      problems.add('$name: no row in docs/THIRD_PARTY.md');
    } else if (row.$1 != version) {
      problems.add('$name: THIRD_PARTY.md says ${row.$1}, in use is $version');
    } else if (found != row.$2) {
      problems.add('$name: THIRD_PARTY.md says ${row.$2}, in use is $found');
    }
  }

  checkRow('Flutter', flutterVersion, licenceOf(flutterLicence, known));
  for (final MapEntry(key: name, value: (dependency, source, version))
      in locked.entries) {
    final root = roots[name];
    if (root == null) {
      problems.add('$name: not installed, run flutter pub get');
      continue;
    }
    final found = licenceOf(
      source == 'sdk' ? flutterLicence : _licenceFile(root),
      known,
    );
    if (!allowed.contains(found)) {
      problems.add('$name $version: not on the allowlist: $found');
    }
    if (dependency.startsWith('direct')) {
      checkRow(name, source == 'sdk' ? flutterVersion : version, found);
    }
  }
  // Fonts are files of this repository: the version is the one in the font, and
  // the licence the one that lies beside it.
  final pubspec = File('pubspec.yaml').readAsStringSync();
  final fonts = RegExp(r'- family: (.+)\n\s+fonts:\n\s+- asset: (\S+)');
  final families = RegExp('- family:').allMatches(pubspec).length;
  if (fonts.allMatches(pubspec).length != families) {
    problems.add('pubspec.yaml: a font family could not be read');
  }
  for (final match in fonts.allMatches(pubspec)) {
    final font = File(match[2]!);
    final found = licenceOf(
      File('${font.parent.path}/OFL.txt').readAsStringSync(),
      known,
    );
    if (!allowed.contains(found)) {
      problems.add('font ${match[1]}: not on the allowlist: $found');
    }
    checkRow(match[1]!.trim(), fontVersion(font.readAsBytesSync()), found);
  }

  if (problems.isNotEmpty) {
    problems.forEach(stderr.writeln);
    exit(1);
  }
  stdout.writeln('${locked.length} packages, all licences on the allowlist');
}
