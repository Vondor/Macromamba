// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

// Run through tools/check-licenses.sh. Checks that
//   - every package in pubspec.lock, direct or not, has a licence on the
//     allowlist in docs/THIRD_PARTY.md, read from the package's own licence
//     file (SDK packages: Flutter's LICENSE);
//   - every direct package and every font family has a row in THIRD_PARTY.md
//     with its version and licence.
// A licence text that is not recognised fails: a person has to read it.

import 'dart:convert';
import 'dart:io';

/// Phrases that must all occur in a licence text, by SPDX id.
const _licences = {
  'BSD-3-Clause': [
    'Redistribution and use in source and binary forms',
    'may be used to endorse or promote',
  ],
  'BSD-2-Clause': ['Redistribution and use in source and binary forms'],
  'MIT': [
    'Permission is hereby granted, free of charge, to any person obtaining',
    'The above copyright notice and this permission notice',
  ],
  'Apache-2.0': ['Apache License', 'Version 2.0, January 2004'],
  'ISC': [
    'Permission to use, copy, modify, and/or distribute this software for any',
  ],
  'Zlib': ["This software is provided 'as-is', without any express or implied"],
  'MPL-2.0': ['Mozilla Public License Version 2.0'],
  'Unlicense': ['This is free and unencumbered software released into the'],
  'CC0-1.0': ['CC0 1.0 Universal'],
  'GPL': ['GNU GENERAL PUBLIC LICENSE'],
  'LGPL': ['GNU LESSER GENERAL PUBLIC LICENSE'],
  'AGPL': ['GNU AFFERO GENERAL PUBLIC LICENSE'],
};

/// Words of licences or conditions that never pass without a person.
const _refused = [
  'Server Side Public License',
  'Business Source License',
  'Commons Clause',
  'noncommercial',
  'non-commercial',
  'All advertising materials',
];

/// The SPDX ids of the licences found in [text]; `unrecognised` if none, and
/// the refused words that occur.
Set<String> licencesIn(String text) {
  // Line breaks and comment marks differ between files.
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  bool has(String phrase) => flat.contains(phrase.toLowerCase());
  final found = {
    for (final MapEntry(:key, :value) in _licences.entries)
      if (value.every(has)) key,
    for (final word in _refused)
      if (has(word)) word,
  };
  // Every BSD-3 text also holds the BSD-2 phrase.
  if (found.contains('BSD-3-Clause')) found.remove('BSD-2-Clause');
  return found.isEmpty ? {'unrecognised'} : found;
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

  void checkRow(String name, String version, Set<String> found) {
    final row = rows[name];
    if (row == null) {
      problems.add('$name: no row in docs/THIRD_PARTY.md');
    } else if (row.$1 != version) {
      problems.add('$name: THIRD_PARTY.md says ${row.$1}, in use is $version');
    } else if (found.isNotEmpty && !found.contains(row.$2)) {
      problems.add(
        '$name: THIRD_PARTY.md says ${row.$2}, the file says $found',
      );
    }
  }

  checkRow('Flutter', flutterVersion, licencesIn(flutterLicence));
  for (final MapEntry(key: name, value: (dependency, source, version))
      in locked.entries) {
    final root = roots[name];
    if (root == null) {
      problems.add('$name: not installed, run flutter pub get');
      continue;
    }
    final found = licencesIn(
      source == 'sdk' ? flutterLicence : _licenceFile(root),
    );
    final bad = found.difference(allowed);
    if (bad.isNotEmpty) {
      problems.add('$name $version: not on the allowlist: ${bad.join(', ')}');
    }
    if (dependency.startsWith('direct')) {
      checkRow(name, source == 'sdk' ? flutterVersion : version, found);
    }
  }
  final fonts = RegExp(r'- family: (.+)$', multiLine: true);
  for (final match in fonts.allMatches(
    File('pubspec.yaml').readAsStringSync(),
  )) {
    final name = match[1]!.trim();
    final row = rows[name];
    if (row == null || !allowed.contains(row.$2)) {
      problems.add('font $name: needs a row with an allowed licence');
    }
  }

  if (problems.isNotEmpty) {
    problems.forEach(stderr.writeln);
    exit(1);
  }
  stdout.writeln('${locked.length} packages, all licences on the allowlist');
}
