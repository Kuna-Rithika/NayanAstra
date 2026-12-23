import 'package:flutter/services.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Thin adapter wrapping `SpeechToText` so unit tests run cleanly without mics.
abstract interface class SpeechToTextAdapter {
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  });

  Future<List<String>> availableLocaleIds();

  Future<void> listen({
    required String? localeId,
    required void Function(String words, bool isFinal) onResult,
    required Duration listenFor,
    required Duration pauseFor,
  });

  Future<void> stop();
  Future<void> cancel();
}

/// Real Android/platform implementation backed by `speech_to_text`.
///
/// Instantiates `SpeechToText` lazily so construction never touches channels.
class PlatformSpeechToTextAdapter implements SpeechToTextAdapter {
  PlatformSpeechToTextAdapter([SpeechToText? speech]) : _speech = speech;

  SpeechToText? _speech;
  SpeechToText get _instance => _speech ??= SpeechToText();

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String error) onError,
  }) {
    return _instance.initialize(
      onStatus: onStatus,
      onError: (err) => onError(err.errorMsg),
    );
  }

  @override
  Future<List<String>> availableLocaleIds() async {
    final locales = await _instance.locales();
    return locales.map((l) => l.localeId).toList(growable: false);
  }

  @override
  Future<void> listen({
    required String? localeId,
    required void Function(String words, bool isFinal) onResult,
    required Duration listenFor,
    required Duration pauseFor,
  }) async {
    await _instance.listen(
      listenOptions: SpeechListenOptions(
        localeId: localeId,
        listenFor: listenFor,
        pauseFor: pauseFor,
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.confirmation,
      ),
      onResult: (result) {
        onResult(result.recognizedWords, result.finalResult);
      },
    );
  }

  @override
  Future<void> stop() => _instance.stop();

  @override
  Future<void> cancel() => _instance.cancel();
}

/// Manages Speech-to-Text voice command recognition in English and Telugu.
class SttService {
  SttService({SpeechToTextAdapter? adapter})
      : _adapter = adapter ?? PlatformSpeechToTextAdapter();

  final SpeechToTextAdapter _adapter;

  bool _initialized = false;
  bool _isAvailable = false;
  bool _isListening = false;
  List<String> _localeIds = const [];
  String? _activeLocaleId;
  String? _lastWarning;

  void Function(String status)? _statusCallback;
  void Function(String error)? _errorCallback;

  bool get isAvailable => _isAvailable;
  bool get isListening => _isListening;
  String? get activeLocaleId => _activeLocaleId;
  String? get lastWarning => _lastWarning;

  Future<bool> initialize({
    void Function(String status)? onStatus,
    void Function(String error)? onError,
  }) async {
    _statusCallback = onStatus;
    _errorCallback = onError;
    if (_initialized) {
      return _isAvailable;
    }

    try {
      _isAvailable = await _adapter.initialize(
        onStatus: (status) {
          if (status == 'listening') {
            _isListening = true;
          } else if (status == 'notListening' || status == 'done') {
            _isListening = false;
          }
          _statusCallback?.call(status);
        },
        onError: (error) {
          _isListening = false;
          _lastWarning = _friendlyError(error);
          _errorCallback?.call(_lastWarning!);
        },
      );
      _initialized = true;
      if (_isAvailable) {
        try {
          _localeIds = await _adapter.availableLocaleIds();
        } catch (_) {
          // Keep STT usable with default candidate locales if listing fails.
          _localeIds = const [];
        }
        _lastWarning = null;
      } else {
        _lastWarning =
            'Speech recognition is not available on this device. '
            'Check that Google Speech Services is enabled.';
      }
      return _isAvailable;
    } on MissingPluginException {
      _initialized = true;
      _isAvailable = false;
      _lastWarning =
          'Speech recognition is not available on this device or platform.';
      return false;
    } catch (_) {
      _initialized = true;
      _isAvailable = false;
      _lastWarning = 'Could not initialize speech recognition.';
      return false;
    }
  }

  /// Selects the best installed STT locale for [language].
  String? resolveLocale(AppLanguage language) {
    _lastWarning = null;
    if (_localeIds.isEmpty) {
      _activeLocaleId = language.sttLocaleCandidates.first;
      return _activeLocaleId;
    }

    for (final candidate in language.sttLocaleCandidates) {
      final matched = _findMatchingLocale(candidate);
      if (matched != null) {
        _activeLocaleId = matched;
        return matched;
      }
    }

    // Fall back to English if Telugu speech recognition pack isn't installed.
    if (language != AppLanguage.english) {
      for (final fallback in AppLanguage.english.sttLocaleCandidates) {
        final matched = _findMatchingLocale(fallback);
        if (matched != null) {
          _activeLocaleId = matched;
          _lastWarning =
              'Telugu speech recognition is not installed on this device. '
              'Listening in English ($matched).';
          return matched;
        }
      }
    }

    _activeLocaleId = _localeIds.first;
    _lastWarning =
        'Neither ${language.displayLabel} nor English speech recognition was found. '
        'Using $_activeLocaleId.';
    return _activeLocaleId;
  }

  String? _findMatchingLocale(String candidate) {
    final normalized = candidate.replaceAll('-', '_').toLowerCase();
    for (final id in _localeIds) {
      final idNorm = id.replaceAll('-', '_').toLowerCase();
      if (idNorm == normalized ||
          (normalized.length == 2 && idNorm.startsWith('${normalized}_'))) {
        return id;
      }
    }
    return null;
  }

  Future<bool> startListening({
    required AppLanguage language,
    required void Function(String words, bool isFinal) onResult,
    void Function(String status)? onStatus,
    void Function(String error)? onError,
    Duration listenFor = const Duration(seconds: 8),
    Duration pauseFor = const Duration(seconds: 3),
  }) async {
    final ready = await initialize(onStatus: onStatus, onError: onError);
    if (!ready) {
      return false;
    }

    final localeId = resolveLocale(language);
    _isListening = true;
    try {
      await _adapter.listen(
        localeId: localeId,
        onResult: (words, isFinal) {
          if (isFinal) {
            _isListening = false;
          }
          onResult(words, isFinal);
        },
        listenFor: listenFor,
        pauseFor: pauseFor,
      );
      return true;
    } catch (_) {
      _isListening = false;
      _lastWarning = 'Could not start microphone listening.';
      return false;
    }
  }

  Future<void> stopListening() async {
    if (!_initialized) {
      return;
    }
    _isListening = false;
    try {
      await _adapter.stop();
    } catch (_) {
      // Safe no-op during teardown.
    }
  }

  Future<void> cancel() async {
    if (!_initialized) {
      return;
    }
    _isListening = false;
    try {
      await _adapter.cancel();
    } catch (_) {
      // Safe no-op during teardown.
    }
  }

  String _friendlyError(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('no_match') || lower.contains('no match')) {
      return 'No speech detected. Tap Voice Command and try again.';
    }
    if (lower.contains('network')) {
      return 'Speech recognition needs internet or an offline language pack.';
    }
    if (lower.contains('permission')) {
      return 'Microphone permission is required for voice commands.';
    }
    return 'Voice recognition error: $raw';
  }

  Future<void> dispose() async {
    await cancel();
  }
}
