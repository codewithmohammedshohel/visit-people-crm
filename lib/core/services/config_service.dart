import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-configurable API keys. Build-time --dart-define values are used as
/// defaults, but keys can also be entered from the Settings screen so the app
/// never becomes unusable because a key was not baked into the APK.
class AppConfig {
  const AppConfig({
    this.geminiKey = '',
    this.mapsKey = '',
    this.driveClientId = '',
  });

  final String geminiKey;
  final String mapsKey;
  final String driveClientId;

  AppConfig copyWith({
    String? geminiKey,
    String? mapsKey,
    String? driveClientId,
  }) {
    return AppConfig(
      geminiKey: geminiKey ?? this.geminiKey,
      mapsKey: mapsKey ?? this.mapsKey,
      driveClientId: driveClientId ?? this.driveClientId,
    );
  }
}

class ConfigNotifier extends StateNotifier<AppConfig> {
  ConfigNotifier() : super(const AppConfig()) {
    _load();
  }

  static const _geminiKey = 'gemini_api_key';
  static const _mapsKey = 'google_maps_api_key';
  static const _driveKey = 'google_server_client_id';

  final String _envGemini = const String.fromEnvironment('GEMINI_API_KEY');
  final String _envMaps = const String.fromEnvironment('GOOGLE_MAPS_API_KEY');
  final String _envDrive = const String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = AppConfig(
      geminiKey: prefs.getString(_geminiKey) ?? _envGemini,
      mapsKey: prefs.getString(_mapsKey) ?? _envMaps,
      driveClientId: prefs.getString(_driveKey) ?? _envDrive,
    );
  }

  Future<void> saveGeminiKey(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_geminiKey, value.trim());
    state = state.copyWith(geminiKey: value.trim());
  }

  Future<void> saveMapsKey(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_mapsKey, value.trim());
    state = state.copyWith(mapsKey: value.trim());
  }

  Future<void> saveDriveClientId(String value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_driveKey, value.trim());
    state = state.copyWith(driveClientId: value.trim());
  }
}

final configProvider = StateNotifierProvider<ConfigNotifier, AppConfig>((ref) {
  return ConfigNotifier();
});
