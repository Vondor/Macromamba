// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/app_database.dart';
import '../data/tables.dart';

/// The names are what is stored (docs/DATA_FORMAT.md), so they stay.
enum AppLanguage {
  phone,
  de,
  en,
  pl;

  /// Null means: as the phone is set.
  Locale? get locale => this == phone ? null : Locale(name);
}

/// The names are what is stored (docs/DATA_FORMAT.md), so they stay.
enum AppLook { phone, light, dark }

/// The choices of the user that every page needs. A change counts at once.
class AppSettings extends ChangeNotifier {
  AppLanguage _language = AppLanguage.phone;
  AppLook _look = AppLook.phone;
  AppDatabase? _store;

  /// What was chosen last in this run of the app.
  final _chosen = <SettingKey, String>{};
  final _unsaved = <SettingKey>{};

  AppLanguage get language => _language;
  AppLook get look => _look;

  /// A choice counts that could not be saved, and has not been since.
  bool get hasUnsaved => _unsaved.isNotEmpty;

  /// Takes the choices from [store], and keeps later ones there. A value this
  /// version does not know counts as none. Throws a StoreException.
  Future<void> load(AppDatabase store) async {
    final language = await store.readSetting(SettingKey.language);
    final look = await store.readSetting(SettingKey.look);
    _store = store;
    _language = AppLanguage.values.asNameMap()[language] ?? AppLanguage.phone;
    _look = AppLook.values.asNameMap()[look] ?? AppLook.phone;
    notifyListeners();
  }

  /// Throws a StoreException if it could not be saved, unless the user has
  /// chosen something else by then. The choice counts nevertheless, until the
  /// app is closed.
  Future<void> setLanguage(AppLanguage language) {
    _language = language;
    notifyListeners();
    return _save(SettingKey.language, language.name);
  }

  /// Like [setLanguage].
  Future<void> setLook(AppLook look) {
    _look = look;
    notifyListeners();
    return _save(SettingKey.look, look.name);
  }

  Future<void> _save(SettingKey key, String value) async {
    _chosen[key] = value;
    try {
      await _store?.writeSetting(key, value);
      if (_chosen[key] == value) _unsaved.remove(key);
    } catch (_) {
      if (_chosen[key] != value) return;
      _unsaved.add(key);
      rethrow;
    }
  }
}

/// The first of the phone's languages that the app has, otherwise English.
Locale appLocale(List<Locale>? wanted, Iterable<Locale> supported) {
  for (final locale in wanted ?? const <Locale>[]) {
    for (final own in supported) {
      if (own.languageCode == locale.languageCode) return own;
    }
  }
  return const Locale('en');
}
