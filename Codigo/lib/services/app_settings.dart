import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppSettings extends ChangeNotifier {
  AppSettings._({
    SharedPreferencesAsync? preferences,
    required this._themePreference,
    required this._showWaveform,
    required this._showRecommendations,
    required this._textSizePreference,
  }) : _preferencesOverride = preferences;

  static const _themeKey = 'theme';
  static const _waveformKey = 'show_waveform';
  static const _recommendationsKey = 'show_recommendations';
  static const _textSizeKey = 'textSize';
  static const _textSizeVersionKey = 'textSizeVersion';
  static const _textSizeVersion = 2;
  static const themeOptions = <String>{'system', 'light', 'dark'};
  static const textSizeOptions = <String, double>{
    'small': 1.0,
    'medium': 1.3,
    'large': 1.6,
  };
  static const _legacyTextSizeOptions = <String, String>{
    'standard': 'small',
    'large': 'medium',
  };

  final SharedPreferencesAsync? _preferencesOverride;
  late final SharedPreferencesAsync _preferences =
      _preferencesOverride ?? SharedPreferencesAsync();
  String _themePreference;
  bool _showWaveform;
  bool _showRecommendations;
  String _textSizePreference;

  String get themePreference => _themePreference;
  ThemeMode get themeMode => switch (_themePreference) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  bool get showWaveform => _showWaveform;
  bool get showRecommendations => _showRecommendations;
  String get textSizePreference => _textSizePreference;
  double get textSizeScale => textSizeOptions[_textSizePreference]!;

  factory AppSettings.defaults() => AppSettings._(
    themePreference: 'system',
    showWaveform: true,
    showRecommendations: true,
    textSizePreference: 'small',
  );

  static Future<AppSettings> load() async {
    final preferences = SharedPreferencesAsync();
    final storedTheme = await preferences.getString(_themeKey);
    final themePreference = themeOptions.contains(storedTheme)
        ? storedTheme!
        : 'system';
    final showWaveform = await preferences.getBool(_waveformKey) ?? true;
    final showRecommendations =
        await preferences.getBool(_recommendationsKey) ?? true;
    final storedTextSize = await preferences.getString(_textSizeKey);
    final storedTextSizeVersion =
        await preferences.getInt(_textSizeVersionKey) ?? 1;
    final migratingLegacySize = storedTextSizeVersion < _textSizeVersion;
    final migratedTextSize = migratingLegacySize
        ? _legacyTextSizeOptions[storedTextSize] ?? storedTextSize
        : storedTextSize;
    final textSizePreference = textSizeOptions.containsKey(migratedTextSize)
        ? migratedTextSize!
        : 'small';
    if (migratingLegacySize) {
      if (storedTextSize != null && storedTextSize != textSizePreference) {
        await preferences.setString(_textSizeKey, textSizePreference);
      }
      await preferences.setInt(_textSizeVersionKey, _textSizeVersion);
    }

    return AppSettings._(
      preferences: preferences,
      themePreference: themePreference,
      showWaveform: showWaveform,
      showRecommendations: showRecommendations,
      textSizePreference: textSizePreference,
    );
  }

  Future<void> setThemePreference(String value) async {
    if (!themeOptions.contains(value)) {
      throw ArgumentError.value(value, 'value', 'Unknown theme preference');
    }
    if (_themePreference == value) return;

    final previous = _themePreference;
    _themePreference = value;
    notifyListeners();
    try {
      await _preferences.setString(_themeKey, value);
    } catch (_) {
      _themePreference = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setShowWaveform(bool value) async {
    if (_showWaveform == value) return;

    final previous = _showWaveform;
    _showWaveform = value;
    notifyListeners();
    try {
      await _preferences.setBool(_waveformKey, value);
    } catch (_) {
      _showWaveform = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setShowRecommendations(bool value) async {
    if (_showRecommendations == value) return;

    final previous = _showRecommendations;
    _showRecommendations = value;
    notifyListeners();
    try {
      await _preferences.setBool(_recommendationsKey, value);
    } catch (_) {
      _showRecommendations = previous;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> setTextSizePreference(String value) async {
    if (!textSizeOptions.containsKey(value)) {
      throw ArgumentError.value(value, 'value', 'Unknown text size preference');
    }
    if (_textSizePreference == value) return;

    final previous = _textSizePreference;
    _textSizePreference = value;
    notifyListeners();
    try {
      await _preferences.setString(_textSizeKey, value);
      await _preferences.setInt(_textSizeVersionKey, _textSizeVersion);
    } catch (_) {
      _textSizePreference = previous;
      notifyListeners();
      rethrow;
    }
  }
}

class AppSettingsScope extends InheritedNotifier<AppSettings> {
  const AppSettingsScope({
    required AppSettings settings,
    required super.child,
    super.key,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<AppSettingsScope>();
    assert(scope != null, 'AppSettingsScope is missing from the widget tree');
    return scope!.notifier!;
  }
}
