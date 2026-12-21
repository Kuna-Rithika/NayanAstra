import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';

/// Represents current backend reachability shown on Home and Settings screens.
enum ConnectionStateStatus {
  unknown,
  checking,
  connected,
  disconnected,
}

/// Manages NavAstra navigation guidance state, backend checks, voice, and haptics.
class NavigationController extends ChangeNotifier {
  NavigationController({
    required this._repository,
    required this._settingsService,
    this._hapticService = const HapticService(),
    TtsService? ttsService,
    String? sessionId,
  })  : _ttsService = ttsService ?? TtsService(),
        _sessionId =
            sessionId ?? 'mobile-${DateTime.now().millisecondsSinceEpoch}';

  final NavigationRepository _repository;
  final SettingsService _settingsService;
  final HapticService _hapticService;
  final TtsService _ttsService;
  final String _sessionId;

  String _baseUrl = AppConfig.defaultBaseUrl;
  int _pollIntervalSeconds = AppConfig.defaultPollIntervalSeconds;
  bool _hapticsEnabled = true;
  bool _ttsEnabled = true;
  double _speechRate = AppConfig.defaultSpeechRate;
  AppLanguage _appLanguage = AppLanguage.english;

  ConnectionStateStatus _connectionStatus = ConnectionStateStatus.unknown;
  HealthStatus? _healthStatus;
  EngineStatus? _engineStatus;
  String? _connectionError;

  bool _isInitialized = false;
  bool _isNavigating = false;
  bool _isRequestInFlight = false;
  NavigationResponse? _lastResponse;
  String? _navigationError;
  int _stepCount = 0;

  Timer? _pollTimer;
  int _navigationRunToken = 0;
  int _connectionCheckToken = 0;
  bool _disposed = false;

  String get baseUrl => _baseUrl;
  int get pollIntervalSeconds => _pollIntervalSeconds;
  bool get hapticsEnabled => _hapticsEnabled;
  bool get ttsEnabled => _ttsEnabled;
  double get speechRate => _speechRate;
  AppLanguage get appLanguage => _appLanguage;
  String? get ttsWarning => _ttsService.lastWarning;
  bool get ttsAvailable => _ttsService.isAvailable;
  String get sessionId => _sessionId;

  ConnectionStateStatus get connectionStatus => _connectionStatus;
  HealthStatus? get healthStatus => _healthStatus;
  EngineStatus? get engineStatus => _engineStatus;
  String? get connectionError => _connectionError;

  bool get isInitialized => _isInitialized;
  bool get isNavigating => _isNavigating;
  bool get isRequestInFlight => _isRequestInFlight;
  NavigationResponse? get lastResponse => _lastResponse;
  String? get navigationError => _navigationError;
  int get stepCount => _stepCount;

  /// Loads persisted settings, initializes TTS, and checks backend health.
  Future<void> initialize() async {
    if (_isInitialized) {
      return;
    }
    _baseUrl = await _settingsService.loadBaseUrl();
    _pollIntervalSeconds = await _settingsService.loadPollIntervalSeconds();
    _hapticsEnabled = await _settingsService.loadHapticsEnabled();
    _ttsEnabled = await _settingsService.loadTtsEnabled();
    _speechRate = await _settingsService.loadSpeechRate();
    _appLanguage = await _settingsService.loadLanguage();
    await _ttsService.initialize(
      language: _appLanguage,
      speechRate: _speechRate,
    );
    _isInitialized = true;
    _safeNotify();
    await checkConnection();
  }

  /// Checks `/health` and `/api/v1/status` to verify backend availability.
  Future<bool> checkConnection() async {
    final checkToken = ++_connectionCheckToken;
    _connectionStatus = ConnectionStateStatus.checking;
    _connectionError = null;
    _safeNotify();

    try {
      final health = await _repository.checkHealth();
      if (checkToken != _connectionCheckToken || _disposed) {
        return false;
      }
      if (!health.isHealthy) {
        throw AppException('Server reported unhealthy status: ${health.status}.');
      }
      final status = await _repository.getEngineStatus();
      if (checkToken != _connectionCheckToken || _disposed) {
        return false;
      }
      _healthStatus = health;
      _engineStatus = status;
      _connectionStatus = ConnectionStateStatus.connected;
      _connectionError = null;
      _safeNotify();
      return true;
    } on AppException catch (e) {
      if (checkToken != _connectionCheckToken || _disposed) {
        return false;
      }
      _healthStatus = null;
      _engineStatus = null;
      _connectionStatus = ConnectionStateStatus.disconnected;
      _connectionError = e.message;
      _safeNotify();
      return false;
    } catch (_) {
      if (checkToken != _connectionCheckToken || _disposed) {
        return false;
      }
      _healthStatus = null;
      _engineStatus = null;
      _connectionStatus = ConnectionStateStatus.disconnected;
      _connectionError = 'Unexpected error while checking the server.';
      _safeNotify();
      return false;
    }
  }

  /// Requests one navigation direction from `POST /api/v1/navigate`.
  Future<void> fetchNextDirection({
    String? voiceCommand,
    bool forceSpeak = false,
  }) async {
    if (_isRequestInFlight) {
      return;
    }
    _isRequestInFlight = true;
    _navigationError = null;
    _safeNotify();

    try {
      final response = await _repository.requestDirection(
        voiceCommand: voiceCommand,
        sessionId: _sessionId,
      );
      _lastResponse = response;
      _stepCount += 1;
      _connectionStatus = ConnectionStateStatus.connected;
      _connectionError = null;

      // Play urgent haptic feedback and speak direction concurrently.
      final feedbackFutures = <Future<void>>[];
      if (_hapticsEnabled) {
        feedbackFutures.add(_hapticService.playForDirection(response.direction));
      }
      if (_ttsEnabled) {
        feedbackFutures.add(
          _ttsService.speakNavigation(
            response,
            language: _appLanguage,
            force: forceSpeak,
          ),
        );
      }
      if (feedbackFutures.isNotEmpty) {
        await Future.wait(feedbackFutures);
      }
    } on AppException catch (e) {
      _navigationError = e.message;
      if (e.isNetworkError) {
        _connectionStatus = ConnectionStateStatus.disconnected;
        _connectionError = e.message;
      }
      if (_hapticsEnabled) {
        await _hapticService.playAlert();
      }
      if (_ttsEnabled) {
        await _ttsService.speakText(
          e.isNetworkError ? _appLanguage.networkErrorPhrase : e.message,
          interrupt: true,
        );
      }
    } catch (_) {
      _navigationError = 'Unexpected error while fetching navigation guidance.';
    } finally {
      _isRequestInFlight = false;
      _safeNotify();
    }
  }

  /// Repeats the latest navigation direction aloud on demand.
  Future<void> repeatLastInstruction() async {
    final response = _lastResponse;
    if (response == null) {
      return;
    }
    if (_hapticsEnabled) {
      await _hapticService.playForDirection(response.direction);
    }
    await _ttsService.speakNavigation(
      response,
      language: _appLanguage,
      force: true,
    );
    _safeNotify();
  }

  /// Speaks a sample phrase in the selected language so users can verify volume/speed.
  Future<void> speakTestPhrase() async {
    await _ttsService.speakTestPhrase(_appLanguage);
    _safeNotify();
  }

  /// Starts continuous guidance polling at the configured interval.
  Future<void> startNavigation() async {
    if (_isNavigating) {
      return;
    }
    final runToken = ++_navigationRunToken;
    _isNavigating = true;
    _navigationError = null;
    _safeNotify();

    await fetchNextDirection(forceSpeak: true);
    if (!_isNavigating || _disposed || runToken != _navigationRunToken) {
      return;
    }

    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      Duration(seconds: _pollIntervalSeconds),
      (_) => fetchNextDirection(),
    );
  }

  /// Stops continuous guidance polling and halts ongoing speech immediately.
  void stopNavigation() {
    _navigationRunToken += 1;
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_ttsService.stop());
    if (_isNavigating) {
      _isNavigating = false;
      _safeNotify();
    }
  }

  /// Clears previous direction results on demand (keeps settings intact).
  void clearSessionHistory() {
    _lastResponse = null;
    _navigationError = null;
    _stepCount = 0;
    _safeNotify();
  }

  /// Updates and persists the backend server URL, then re-checks connectivity.
  Future<void> updateBaseUrl(String rawUrl) async {
    final validationError = AppConfig.validateBaseUrl(rawUrl);
    if (validationError != null) {
      throw ArgumentError(validationError);
    }
    final normalized = AppConfig.normalizeBaseUrl(rawUrl);
    await _settingsService.saveBaseUrl(normalized);
    _baseUrl = normalized;
    _safeNotify();
    await checkConnection();
  }

  /// Updates and persists the polling interval; restarts active timer if running.
  Future<void> updatePollIntervalSeconds(int seconds) async {
    final clamped = seconds.clamp(
      AppConfig.minPollIntervalSeconds,
      AppConfig.maxPollIntervalSeconds,
    );
    await _settingsService.savePollIntervalSeconds(clamped);
    _pollIntervalSeconds = clamped;
    if (_isNavigating) {
      _pollTimer?.cancel();
      _pollTimer = Timer.periodic(
        Duration(seconds: _pollIntervalSeconds),
        (_) => fetchNextDirection(),
      );
    }
    _safeNotify();
  }

  /// Toggles tactile feedback for direction updates.
  Future<void> updateHapticsEnabled(bool enabled) async {
    await _settingsService.saveHapticsEnabled(enabled);
    _hapticsEnabled = enabled;
    _safeNotify();
  }

  /// Toggles spoken voice output (TTS).
  Future<void> updateTtsEnabled(bool enabled) async {
    await _settingsService.saveTtsEnabled(enabled);
    _ttsEnabled = enabled;
    if (!enabled) {
      await _ttsService.stop();
    }
    _safeNotify();
  }

  /// Updates and persists speech speed (`0.25` to `0.90`).
  Future<void> updateSpeechRate(double rate) async {
    final rounded = double.parse(
      rate.clamp(AppConfig.minSpeechRate, AppConfig.maxSpeechRate).toStringAsFixed(2),
    );
    await _settingsService.saveSpeechRate(rounded);
    _speechRate = rounded;
    await _ttsService.setSpeechRate(rounded);
    _safeNotify();
  }

  /// Switches spoken language between English and Telugu.
  Future<void> updateLanguage(AppLanguage language) async {
    await _settingsService.saveLanguage(language);
    _appLanguage = language;
    await _ttsService.configureLanguage(language);
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_ttsService.dispose());
    super.dispose();
  }
}
