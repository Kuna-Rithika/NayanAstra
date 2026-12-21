import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

/// Thin adapter wrapping `FlutterTts` so unit tests can mock speech easily.
abstract interface class TtsEngineAdapter {
  Future<void> awaitSpeakCompletion(bool awaitCompletion);
  Future<bool> isLanguageAvailable(String locale);
  Future<void> setLanguage(String locale);
  Future<void> setSpeechRate(double rate);
  Future<void> setVolume(double volume);
  Future<void> setPitch(double pitch);
  Future<void> speak(String text);
  Future<void> stop();
}

/// Real Android/platform implementation backed by `flutter_tts`.
///
/// Instantiates `FlutterTts` lazily so constructing `TtsService` never touches
/// platform channels before `initialize()` is called.
class FlutterTtsAdapter implements TtsEngineAdapter {
  FlutterTtsAdapter([FlutterTts? tts]) : _tts = tts;

  FlutterTts? _tts;
  FlutterTts get _instance => _tts ??= FlutterTts();

  @override
  Future<void> awaitSpeakCompletion(bool awaitCompletion) async {
    await _instance.awaitSpeakCompletion(awaitCompletion);
  }

  @override
  Future<bool> isLanguageAvailable(String locale) async {
    final result = await _instance.isLanguageAvailable(locale);
    return result == true || result == 1;
  }

  @override
  Future<void> setLanguage(String locale) async {
    await _instance.setLanguage(locale);
  }

  @override
  Future<void> setSpeechRate(double rate) async {
    await _instance.setSpeechRate(rate);
  }

  @override
  Future<void> setVolume(double volume) async {
    await _instance.setVolume(volume);
  }

  @override
  Future<void> setPitch(double pitch) async {
    await _instance.setPitch(pitch);
  }

  @override
  Future<void> speak(String text) async {
    await _instance.speak(text);
  }

  @override
  Future<void> stop() async {
    await _instance.stop();
  }
}

/// Manages spoken navigation guidance in English and Telugu.
///
/// Key safety rules:
/// - `STOP` always interrupts ongoing speech immediately with elevated pitch.
/// - Identical non-`STOP` directions are rate-limited in auto mode so speech
///   stays calm, while manual taps (`force: true`) always speak immediately.
/// - Missing Telugu voice packs fall back cleanly to English with a clear notice.
class TtsService {
  TtsService({
    TtsEngineAdapter? adapter,
    DateTime Function()? clock,
    this.repeatCooldown = AppConfig.repeatedDirectionCooldown,
  })  : _adapter = adapter ?? FlutterTtsAdapter(),
        _clock = clock ?? DateTime.now;

  final TtsEngineAdapter _adapter;
  final DateTime Function() _clock;
  final Duration repeatCooldown;

  bool _initialized = false;
  bool _isAvailable = true;
  AppLanguage _requestedLanguage = AppLanguage.english;
  String? _activeLocale;
  double _speechRate = AppConfig.defaultSpeechRate;
  String? _lastWarning;

  NavigationDirection? _lastSpokenDirection;
  DateTime? _lastSpokenAt;
  String? _lastSpokenText;

  bool get isAvailable => _isAvailable;
  String? get activeLocale => _activeLocale;
  String? get lastWarning => _lastWarning;
  AppLanguage get requestedLanguage => _requestedLanguage;

  Future<void> initialize({
    required AppLanguage language,
    required double speechRate,
  }) async {
    if (_initialized) {
      await configureLanguage(language);
      await setSpeechRate(speechRate);
      return;
    }

    try {
      await _adapter.awaitSpeakCompletion(false);
      await _adapter.setVolume(1.0);
      await _adapter.setPitch(1.0);
      _isAvailable = true;
      _initialized = true;
      await setSpeechRate(speechRate);
      await configureLanguage(language);
    } on MissingPluginException {
      _markUnavailable(
        'Text-to-Speech is not available on this device or platform.',
      );
    } catch (_) {
      _markUnavailable(
        'Could not initialize Text-to-Speech. Check device voice settings.',
      );
    }
  }

  /// Picks the best installed locale for [language], falling back to English.
  Future<void> configureLanguage(AppLanguage language) async {
    _requestedLanguage = language;
    _lastWarning = null;
    if (!_initialized || !_isAvailable) {
      return;
    }

    try {
      for (final candidate in language.ttsLocaleCandidates) {
        if (await _adapter.isLanguageAvailable(candidate)) {
          await _adapter.setLanguage(candidate);
          _activeLocale = candidate;
          return;
        }
      }

      // If Telugu voice pack isn't installed, fall back cleanly to English.
      if (language != AppLanguage.english) {
        for (final fallback in AppLanguage.english.ttsLocaleCandidates) {
          if (await _adapter.isLanguageAvailable(fallback)) {
            await _adapter.setLanguage(fallback);
            _activeLocale = fallback;
            _lastWarning =
                'Telugu voice pack is not installed on this device. '
                'Using English speech ($fallback). Install Telugu in Android '
                'Settings → Text-to-speech.';
            return;
          }
        }
      }

      _lastWarning =
          'No compatible voice pack found for ${language.displayLabel}.';
    } catch (_) {
      _lastWarning =
          'Could not switch speech language to ${language.displayLabel}.';
    }
  }

  Future<void> setSpeechRate(double rate) async {
    _speechRate = rate.clamp(AppConfig.minSpeechRate, AppConfig.maxSpeechRate);
    if (!_initialized || !_isAvailable) {
      return;
    }
    try {
      await _adapter.setSpeechRate(_speechRate);
    } catch (_) {
      _lastWarning = 'Could not update speech rate on this device.';
    }
  }

  /// Speaks a navigation decision using the active language & urgency rules.
  Future<bool> speakNavigation(
    NavigationResponse response, {
    required AppLanguage language,
    bool force = false,
  }) async {
    if (!_initialized || !_isAvailable) {
      return false;
    }
    if (language != _requestedLanguage) {
      await configureLanguage(language);
    }

    final direction = response.direction;
    final now = _clock();
    final isUrgent = direction == NavigationDirection.stop;

    // Anti-spam rule: never suppress STOP or manual force requests.
    if (!isUrgent &&
        !force &&
        _lastSpokenDirection == direction &&
        _lastSpokenAt != null &&
        now.difference(_lastSpokenAt!) < repeatCooldown) {
      return false;
    }

    final useEnglishFallback =
        language == AppLanguage.telugu &&
        _activeLocale != null &&
        _activeLocale!.startsWith('en');
    final text = useEnglishFallback
        ? AppLanguage.english.instructionFor(response)
        : language.instructionFor(response);

    return _speakInternal(
      text,
      interrupt: true,
      pitch: isUrgent ? 1.12 : 1.0,
      direction: direction,
      timestamp: now,
    );
  }

  Future<bool> speakText(
    String text, {
    bool interrupt = true,
    double pitch = 1.0,
  }) async {
    if (!_initialized || !_isAvailable || text.trim().isEmpty) {
      return false;
    }
    return _speakInternal(
      text.trim(),
      interrupt: interrupt,
      pitch: pitch,
    );
  }

  Future<bool> speakTestPhrase(AppLanguage language) async {
    if (!_initialized || !_isAvailable) {
      return false;
    }
    await configureLanguage(language);
    final useEnglishFallback =
        language == AppLanguage.telugu &&
        _activeLocale != null &&
        _activeLocale!.startsWith('en');
    final phrase = useEnglishFallback
        ? AppLanguage.english.testPhrase
        : language.testPhrase;
    return speakText(phrase, interrupt: true);
  }

  Future<bool> repeatLastInstruction() async {
    final text = _lastSpokenText;
    if (text == null || text.isEmpty) {
      return false;
    }
    return _speakInternal(
      text,
      interrupt: true,
      pitch: _lastSpokenDirection == NavigationDirection.stop ? 1.12 : 1.0,
      direction: _lastSpokenDirection,
      timestamp: _clock(),
    );
  }

  Future<void> stop() async {
    if (!_initialized || !_isAvailable) {
      return;
    }
    try {
      await _adapter.stop();
    } catch (_) {
      // Safe no-op during teardown.
    }
  }

  Future<bool> _speakInternal(
    String text, {
    required bool interrupt,
    required double pitch,
    NavigationDirection? direction,
    DateTime? timestamp,
  }) async {
    try {
      if (interrupt) {
        await _adapter.stop();
      }
      await _adapter.setPitch(pitch);
      await _adapter.setSpeechRate(_speechRate);
      await _adapter.speak(text);
      _lastSpokenText = text;
      if (direction != null) {
        _lastSpokenDirection = direction;
        _lastSpokenAt = timestamp ?? _clock();
      }
      return true;
    } catch (_) {
      _lastWarning = 'Speech playback failed on this device.';
      return false;
    }
  }

  void _markUnavailable(String message) {
    _isAvailable = false;
    _initialized = true;
    _lastWarning = message;
  }

  Future<void> dispose() async {
    await stop();
  }
}
