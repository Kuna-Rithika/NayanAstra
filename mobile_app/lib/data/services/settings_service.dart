import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists user-configurable app settings (server URL, polling, voice, haptics).
class SettingsService {
  SettingsService({this._prefs});

  static const String _keyBaseUrl = 'navastra_base_url';
  static const String _keyPollSeconds = 'navastra_poll_seconds';
  static const String _keyHapticsEnabled = 'navastra_haptics_enabled';
  static const String _keyTtsEnabled = 'navastra_tts_enabled';
  static const String _keySpeechRate = 'navastra_speech_rate';
  static const String _keyLanguage = 'navastra_language';

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  Future<String> loadBaseUrl() async {
    final prefs = await _instance();
    final stored = prefs.getString(_keyBaseUrl);
    if (stored != null && AppConfig.validateBaseUrl(stored) == null) {
      return AppConfig.normalizeBaseUrl(stored);
    }
    return AppConfig.defaultBaseUrl;
  }

  Future<void> saveBaseUrl(String rawUrl) async {
    final error = AppConfig.validateBaseUrl(rawUrl);
    if (error != null) {
      throw ArgumentError(error);
    }
    final prefs = await _instance();
    await prefs.setString(_keyBaseUrl, AppConfig.normalizeBaseUrl(rawUrl));
  }

  Future<int> loadPollIntervalSeconds() async {
    final prefs = await _instance();
    final stored = prefs.getInt(_keyPollSeconds);
    if (stored == null) {
      return AppConfig.defaultPollIntervalSeconds;
    }
    return stored.clamp(
      AppConfig.minPollIntervalSeconds,
      AppConfig.maxPollIntervalSeconds,
    );
  }

  Future<void> savePollIntervalSeconds(int seconds) async {
    final clamped = seconds.clamp(
      AppConfig.minPollIntervalSeconds,
      AppConfig.maxPollIntervalSeconds,
    );
    final prefs = await _instance();
    await prefs.setInt(_keyPollSeconds, clamped);
  }

  Future<bool> loadHapticsEnabled() async {
    final prefs = await _instance();
    return prefs.getBool(_keyHapticsEnabled) ?? true;
  }

  Future<void> saveHapticsEnabled(bool enabled) async {
    final prefs = await _instance();
    await prefs.setBool(_keyHapticsEnabled, enabled);
  }

  Future<bool> loadTtsEnabled() async {
    final prefs = await _instance();
    return prefs.getBool(_keyTtsEnabled) ?? true;
  }

  Future<void> saveTtsEnabled(bool enabled) async {
    final prefs = await _instance();
    await prefs.setBool(_keyTtsEnabled, enabled);
  }

  Future<double> loadSpeechRate() async {
    final prefs = await _instance();
    final stored = prefs.getDouble(_keySpeechRate);
    if (stored == null) {
      return AppConfig.defaultSpeechRate;
    }
    return stored.clamp(AppConfig.minSpeechRate, AppConfig.maxSpeechRate);
  }

  Future<void> saveSpeechRate(double rate) async {
    final clamped = rate.clamp(AppConfig.minSpeechRate, AppConfig.maxSpeechRate);
    final prefs = await _instance();
    await prefs.setDouble(_keySpeechRate, clamped);
  }

  Future<AppLanguage> loadLanguage() async {
    final prefs = await _instance();
    return AppLanguage.fromStorageValue(prefs.getString(_keyLanguage));
  }

  Future<void> saveLanguage(AppLanguage language) async {
    final prefs = await _instance();
    await prefs.setString(_keyLanguage, language.storageValue);
  }
}
