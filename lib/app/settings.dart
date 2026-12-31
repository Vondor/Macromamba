// SPDX-FileCopyrightText: 2026 Macromamba contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import 'package:flutter/widgets.dart';

import '../data/app_database.dart';
import '../data/tables.dart';
import '../domain/units.dart';
import 'daily_comparison.dart';
import 'gym_view.dart';
import 'meal_chart.dart';
import 'start_tab.dart';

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
  var _units = Units.standard;
  MealChart _chart = MealChart.standard;
  var _comparesWithDay = DailyComparison.standard;
  StartTab _startTab = StartTab.standard;
  var _isGymView = GymView.standard;
  AppDatabase? _store;

  /// What was chosen last in this run of the app.
  final _chosen = <SettingKey, String>{};
  final _unsaved = <SettingKey>{};

  AppLanguage get language => _language;
  AppLook get look => _look;

  /// How amounts are shown and typed, never how they are stored.
  Units get units => _units;
  MealChart get chart => _chart;

  /// Whether amounts are compared with those for a day.
  bool get comparesWithDay => _comparesWithDay;

  /// Whether protein and grams come first.
  bool get isGymView => _isGymView;

  /// Counts from the next start of the app.
  StartTab get startTab => _startTab;

  /// A choice counts that could not be saved, and has not been since.
  bool get hasUnsaved => _unsaved.isNotEmpty;

  /// Takes the choices from [store], and keeps later ones there. A value this
  /// version does not know counts as none. Throws a StoreException.
  Future<void> load(AppDatabase store) async {
    final language = await store.readSetting(SettingKey.language);
    final look = await store.readSetting(SettingKey.look);
    final units = await store.readSetting(SettingKey.units);
    final chart = await store.readSetting(SettingKey.chart);
    final daily = await store.readSetting(SettingKey.daily);
    final start = await store.readSetting(SettingKey.start);
    final view = await store.readSetting(SettingKey.view);
    _store = store;
    _language = AppLanguage.values.asNameMap()[language] ?? AppLanguage.phone;
    _look = AppLook.values.asNameMap()[look] ?? AppLook.phone;
    _units = Units.values.asNameMap()[units] ?? Units.standard;
    _chart = MealChart.values.asNameMap()[chart] ?? MealChart.standard;
    _comparesWithDay = switch (daily) {
      _on => true,
      _off => false,
      _ => DailyComparison.standard,
    };
    _startTab = StartTab.values.asNameMap()[start] ?? StartTab.standard;
    _isGymView = switch (view) {
      _gym => true,
      _simple => false,
      _ => GymView.standard,
    };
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

  /// Like [setLanguage].
  Future<void> setUnits(Units units) {
    _units = units;
    notifyListeners();
    return _save(SettingKey.units, units.name);
  }

  /// Like [setLanguage].
  Future<void> setChart(MealChart chart) {
    _chart = chart;
    notifyListeners();
    return _save(SettingKey.chart, chart.name);
  }

  static const _on = 'on';
  static const _off = 'off';

  /// Like [setLanguage].
  Future<void> setComparesWithDay(bool isOn) {
    _comparesWithDay = isOn;
    notifyListeners();
    return _save(SettingKey.daily, isOn ? _on : _off);
  }

  static const _gym = 'gym';
  static const _simple = 'simple';

  /// Like [setLanguage].
  Future<void> setGymView(bool isOn) {
    _isGymView = isOn;
    notifyListeners();
    return _save(SettingKey.view, isOn ? _gym : _simple);
  }

  /// Throws a StoreException like [setLanguage], but then the choice is lost:
  /// it would only have counted from the next start.
  Future<void> setStartTab(StartTab tab) {
    _startTab = tab;
    notifyListeners();
    return _save(SettingKey.start, tab.name);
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
