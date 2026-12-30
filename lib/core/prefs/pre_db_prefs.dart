import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PreDbSettings {
  const PreDbSettings({
    required this.themeMode,
    required this.appLockEnabled,
    required this.protectScreenCapture,
  });

  final ThemeMode themeMode;
  final bool appLockEnabled;
  final bool protectScreenCapture;

  PreDbSettings copyWith({
    ThemeMode? themeMode,
    bool? appLockEnabled,
    bool? protectScreenCapture,
  }) =>
      PreDbSettings(
        themeMode: themeMode ?? this.themeMode,
        appLockEnabled: appLockEnabled ?? this.appLockEnabled,
        protectScreenCapture: protectScreenCapture ?? this.protectScreenCapture,
      );
}

class PreDbPrefsService {
  PreDbPrefsService(this._prefs);

  static const _kThemeMode = 'jtrain_theme_mode';
  static const _kAppLockEnabled = 'jtrain_app_lock_enabled';
  static const _kProtectScreenCapture = 'jtrain_protect_screen_capture';

  final SharedPreferences _prefs;

  static Future<PreDbPrefsService> create() async {
    final prefs = await SharedPreferences.getInstance();
    return PreDbPrefsService(prefs);
  }

  PreDbSettings read() {
    final rawTheme = _prefs.getString(_kThemeMode) ?? 'light';
    final themeMode = switch (rawTheme) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light,
    };
    return PreDbSettings(
      themeMode: themeMode,
      appLockEnabled: _prefs.getBool(_kAppLockEnabled) ?? false,
      protectScreenCapture: _prefs.getBool(_kProtectScreenCapture) ?? false,
    );
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await _prefs.setString(_kThemeMode, value);
  }

  Future<void> setAppLockEnabled(bool enabled) async {
    await _prefs.setBool(_kAppLockEnabled, enabled);
  }

  Future<void> setProtectScreenCapture(bool enabled) async {
    await _prefs.setBool(_kProtectScreenCapture, enabled);
  }
}
