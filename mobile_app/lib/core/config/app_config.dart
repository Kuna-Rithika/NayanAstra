/// Central configuration constants and URL validation for NavAstra.
class AppConfig {
  const AppConfig._();

  static const String appName = 'NavAstra';
  static const String appSubtitle =
      'Context-Aware Navigation Assistance';

  /// Android Emulator reaches the host PC's localhost via 10.0.2.2.
  static const String defaultBaseUrl = 'http://10.0.2.2:8000';

  /// Useful for local desktop testing or when using `adb reverse tcp:8000 tcp:8000`.
  static const String localhostBaseUrl = 'http://127.0.0.1:8000';

  /// REST API endpoints matching the Day 1 FastAPI contract.
  static const String healthPath = '/health';
  static const String statusPath = '/api/v1/status';
  static const String navigatePath = '/api/v1/navigate';
  static const String navigateFramePath = '/api/v1/navigate/frame';

  /// Polling settings for continuous guidance mode.
  static const int defaultPollIntervalSeconds = 2;
  static const int minPollIntervalSeconds = 1;
  static const int maxPollIntervalSeconds = 10;

  /// Speech rate settings for Android TTS (flutter_tts scale: 0.5 ~ normal).
  static const double defaultSpeechRate = 0.48;
  static const double minSpeechRate = 0.25;
  static const double maxSpeechRate = 0.90;
  static const double speechRateStep = 0.05;

  /// Minimum time before repeating an identical non-STOP direction in auto mode.
  static const Duration repeatedDirectionCooldown = Duration(seconds: 4);

  /// Network timeout per backend request.
  static const Duration requestTimeout = Duration(seconds: 8);

  /// Removes surrounding whitespace and trailing slashes.
  static String normalizeBaseUrl(String raw) {
    var cleaned = raw.trim();
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned;
  }

  /// Returns a clear error message if [raw] is invalid, or `null` if valid.
  static String? validateBaseUrl(String raw) {
    final cleaned = normalizeBaseUrl(raw);
    if (cleaned.isEmpty) {
      return 'Server URL cannot be empty.';
    }
    if (RegExp(r'\s').hasMatch(cleaned)) {
      return 'Server URL cannot contain spaces.';
    }

    final uri = Uri.tryParse(cleaned);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return 'Enter a full URL such as http://10.0.2.2:8000.';
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'Server URL must start with http:// or https://.';
    }
    if (uri.hasQuery || uri.hasFragment) {
      return 'Server URL must not include ?query or #fragment parts.';
    }
    if (uri.path.isNotEmpty) {
      return 'Enter only the server address (e.g., http://10.0.2.2:8000), without paths like /api/v1.';
    }
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) {
      return 'Port number must be between 1 and 65535.';
    }
    return null;
  }
}
