import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/destination_parser.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/core/constants/voice_command.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/services/camera_service.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/location_service.dart';
import 'package:navastra_app/data/services/osm_navigation_service.dart';
import 'package:navastra_app/data/services/permission_service.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/data/services/stt_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/models/walking_route.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';
import 'package:navastra_app/domain/services/guidance_composer.dart';
import 'package:navastra_app/domain/services/navigation_safety_layer.dart';

/// Represents current backend reachability shown on Home and Settings screens.
enum ConnectionStateStatus { unknown, checking, connected, disconnected }

/// One-shot navigation events emitted by voice commands (handled by UI).
enum PendingVoiceAction { openGuidance, openSettings }

/// Explicit state machine for the hands-free voice-first navigation companion.
enum VoiceSessionState {
  idle,
  initializing,
  listeningForDestination,
  resolvingDestination,
  confirmingDestination,
  disambiguatingDestination,
  preparingSensors,
  calculatingRoute,
  navigating,
  paused,
  arrived,
  error,
}

/// Manages NavAstra navigation guidance state, backend checks, voice I/O, and haptics.
class NavigationController extends ChangeNotifier {
  NavigationController({
    required this._repository,
    required this._settingsService,
    this._hapticService = const HapticService(),
    TtsService? ttsService,
    SttService? sttService,
    CameraService? cameraService,
    LocationService? locationService,
    OsmNavigationService? osmService,
    this._permissionService = const PermissionService(),
    this._safetyLayer = const NavigationSafetyLayer(),
    DateTime Function()? clock,
    Future<void> Function(Duration)? delay,
    this.echoTailDelay = const Duration(milliseconds: 300),
    String? sessionId,
  }) : _ttsService = ttsService ?? TtsService(),
       _sttService = sttService ?? SttService(),
       _cameraService = cameraService ?? CameraService(),
       _locationService = locationService ?? LocationService(),
       _osmService = osmService ?? OsmNavigationService(),
       _clock = clock ?? DateTime.now,
       _delay = delay ?? Future<void>.delayed,
       _sessionId =
           sessionId ?? 'mobile-${DateTime.now().millisecondsSinceEpoch}';

  final NavigationRepository _repository;
  final SettingsService _settingsService;
  final HapticService _hapticService;
  final TtsService _ttsService;
  final SttService _sttService;
  final CameraService _cameraService;
  final LocationService _locationService;
  final OsmNavigationService _osmService;
  final PermissionService _permissionService;
  final NavigationSafetyLayer _safetyLayer;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _delay;
  final Duration echoTailDelay;
  final String _sessionId;

  String _baseUrl = AppConfig.defaultBaseUrl;
  int _pollIntervalSeconds = AppConfig.defaultPollIntervalSeconds;
  bool _hapticsEnabled = true;
  bool _ttsEnabled = true;
  double _speechRate = AppConfig.defaultSpeechRate;
  AppLanguage _appLanguage = AppLanguage.english;
  bool _cameraEnabled = true;
  bool _locationEnabled = true;
  bool _talkBackQuietMode = false;
  bool _voiceAutoStart = true;
  String? _savedHomePlace;
  String? _savedCollegePlace;

  VoiceSessionState _voiceSessionState = VoiceSessionState.idle;
  String _assistantPrompt = '';
  DestinationPlace? _pendingDestination;
  List<DestinationPlace> _disambiguationChoices = const [];
  int _destinationRetryCount = 0;
  DateTime? _lastPerceptionAt;
  SafetyDecision? _lastSafetyDecision;
  DateTime? _lastRerouteAt;
  bool _isRerouting = false;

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

  bool _isListening = false;
  bool _micPermissionPermanentlyDenied = false;
  String? _voiceNotice;
  String _lastRecognizedText = '';
  VoiceCommand? _lastVoiceCommand;
  PendingVoiceAction? _pendingVoiceAction;
  bool _finalResultHandled = false;

  bool _cameraPermissionPermanentlyDenied = false;
  bool _cameraPermissionBlocked = false;
  int _activePermissionRequests = 0;
  String? _cameraNotice;
  bool _lastFrameSent = false;
  int? _lastFrameSizeBytes;

  bool _locationPermissionPermanentlyDenied = false;
  bool _locationPermissionBlocked = false;
  String? _locationNotice;
  LocationData? _currentLocation;
  String? _currentAddress;
  bool _isSearchingDestination = false;
  bool _isLoadingRoute = false;
  String? _destinationError;
  List<DestinationPlace> _searchResults = const [];
  WalkingRoute? _activeRoute;

  Timer? _pollTimer;
  int _navigationRunToken = 0;
  int _requestToken = 0;
  int _connectionCheckToken = 0;
  int _listenToken = 0;
  int _cameraToken = 0;
  int _locationToken = 0;
  int _searchToken = 0;
  int _routeToken = 0;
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

  bool get cameraEnabled => _cameraEnabled;
  bool get talkBackQuietMode => _talkBackQuietMode;
  bool get voiceAutoStart => _voiceAutoStart;
  String? get savedHomePlace => _savedHomePlace;
  String? get savedCollegePlace => _savedCollegePlace;
  VoiceSessionState get voiceSessionState => _voiceSessionState;
  String get assistantPrompt => _assistantPrompt;
  DestinationPlace? get pendingDestination => _pendingDestination;
  List<DestinationPlace> get disambiguationChoices => _disambiguationChoices;
  SafetyDecision? get lastSafetyDecision => _lastSafetyDecision;
  DateTime? get lastPerceptionAt => _lastPerceptionAt;
  bool get cameraReady => _cameraService.isInitialized;
  bool get isCameraInitializing => _cameraService.isInitializing;
  bool get cameraPermissionPermanentlyDenied =>
      _cameraPermissionPermanentlyDenied;
  bool get cameraPermissionBlocked => _cameraPermissionBlocked;
  bool get isRequestingPermission => _activePermissionRequests > 0;
  String? get cameraError => _cameraNotice ?? _cameraService.lastError;
  bool get lastFrameSent => _lastFrameSent;
  int? get lastFrameSizeBytes => _lastFrameSizeBytes;
  Widget? get cameraPreviewWidget => _cameraService.buildPreview();
  double? get cameraPreviewAspectRatio => _cameraService.previewAspectRatio;

  bool get locationEnabled => _locationEnabled;
  bool get locationReady => _locationService.isTracking;
  bool get locationPermissionPermanentlyDenied =>
      _locationPermissionPermanentlyDenied;
  bool get locationPermissionBlocked => _locationPermissionBlocked;
  String? get locationError => _locationNotice ?? _locationService.lastError;
  LocationData? get currentLocation => _currentLocation;
  String? get currentAddress => _currentAddress;
  bool get isSearchingDestination => _isSearchingDestination;
  bool get isLoadingRoute => _isLoadingRoute;
  String? get destinationError => _destinationError;
  List<DestinationPlace> get searchResults => _searchResults;
  WalkingRoute? get activeRoute => _activeRoute;

  bool get isListening => _isListening;
  bool get sttAvailable => _sttService.isAvailable;
  bool get micPermissionPermanentlyDenied => _micPermissionPermanentlyDenied;
  String? get sttWarning => _voiceNotice ?? _sttService.lastWarning;
  String get lastRecognizedText => _lastRecognizedText;
  VoiceCommand? get lastVoiceCommand => _lastVoiceCommand;
  PendingVoiceAction? get pendingVoiceAction => _pendingVoiceAction;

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

  /// Consumes and clears a pending one-shot screen action from a voice command.
  PendingVoiceAction? consumePendingVoiceAction() {
    final action = _pendingVoiceAction;
    _pendingVoiceAction = null;
    return action;
  }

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
    _cameraEnabled = await _settingsService.loadCameraEnabled();
    _locationEnabled = await _settingsService.loadLocationEnabled();
    _talkBackQuietMode = await _settingsService.loadTalkBackQuietMode();
    _voiceAutoStart = await _settingsService.loadVoiceAutoStart();
    _savedHomePlace = await _settingsService.loadSavedPlace('home');
    _savedCollegePlace = await _settingsService.loadSavedPlace('college');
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
        throw AppException(
          'Server reported unhealthy status: ${health.status}.',
        );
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

  /// Requests camera permission and initializes the rear camera.
  ///
  /// Falls back cleanly to metadata-only `/api/v1/navigate` mode if permission
  /// is denied or the device/emulator has no usable camera.
  Future<bool> prepareCamera() async {
    if (!_cameraEnabled) {
      return false;
    }
    if (_cameraService.isInitialized) {
      return true;
    }
    if (isRequestingPermission) {
      return false;
    }
    final cameraToken = ++_cameraToken;
    _cameraNotice = null;
    _cameraPermissionPermanentlyDenied = false;
    _cameraPermissionBlocked = false;
    _activePermissionRequests += 1;
    _safeNotify();

    final PermissionOutcome permission;
    try {
      permission = await _permissionService.requestCamera();
    } finally {
      _activePermissionRequests -= 1;
    }
    if (cameraToken != _cameraToken || _disposed || !_cameraEnabled) {
      return false;
    }
    if (permission == PermissionOutcome.denied) {
      _cameraPermissionBlocked = true;
      _cameraNotice =
          'Camera permission denied. Continuing in metadata-only mode.';
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.permanentlyDenied) {
      _cameraPermissionBlocked = true;
      _cameraPermissionPermanentlyDenied = true;
      _cameraNotice = 'Camera permission is permanently denied. Open App Settings to enable it.';
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.unavailable) {
      _cameraPermissionBlocked = true;
      _cameraNotice = 'Camera permission is unavailable on this platform. Using metadata-only mode.';
      _safeNotify();
      return false;
    }

    _safeNotify();
    final initialized = await _cameraService.initialize();
    if (cameraToken != _cameraToken || _disposed || !_cameraEnabled) {
      if (initialized) {
        await _cameraService.dispose();
      }
      return false;
    }
    if (!initialized) {
      _cameraNotice = _cameraService.lastError;
    }
    _safeNotify();
    return initialized;
  }

  /// Releases camera hardware safely (call on screen exit or app background).
  Future<void> releaseCamera({bool notify = true}) async {
    _cameraToken += 1;
    await _cameraService.dispose();
    if (notify) {
      _safeNotify();
    }
  }

  /// Toggles TalkBack-quiet mode to prevent double speech with `flutter_tts`.
  Future<void> updateTalkBackQuietMode(bool enabled) async {
    await _settingsService.saveTalkBackQuietMode(enabled);
    _talkBackQuietMode = enabled;
    _safeNotify();
  }

  /// Toggles automatic voice greeting & destination listening on app launch.
  Future<void> updateVoiceAutoStart(bool enabled) async {
    await _settingsService.saveVoiceAutoStart(enabled);
    _voiceAutoStart = enabled;
    _safeNotify();
  }

  /// Saves an optional place query for `"home"` or `"college"` voice aliases.
  Future<void> updateSavedPlace(String alias, String? placeQuery) async {
    await _settingsService.savePlace(alias, placeQuery);
    final trimmed = placeQuery?.trim();
    final stored = (trimmed != null && trimmed.isNotEmpty) ? trimmed : null;
    if (alias == 'home') {
      _savedHomePlace = stored;
    } else {
      _savedCollegePlace = stored;
    }
    _safeNotify();
  }

  /// Starts the autonomous voice-first companion startup sequence:
  /// greet -> wait for TTS completion -> acoustic tail -> open mic for destination.
  Future<void> startVoiceAssistantFlow({bool greet = true}) async {
    if (_disposed) {
      return;
    }
    _destinationRetryCount = 0;
    _pendingDestination = null;
    _disambiguationChoices = const [];
    _voiceSessionState = VoiceSessionState.initializing;
    _safeNotify();

    final useTelugu =
        _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
    final greeting = greet
        ? (useTelugu
            ? 'నవ్‌అస్త్రకు స్వాగతం. మీరు ఎక్కడికి వెళ్లాలనుకుంటున్నారు?'
            : 'Welcome to NavAstra. Where would you like to go?')
        : (useTelugu
            ? 'మీరు ఎక్కడికి వెళ్లాలనుకుంటున్నారు?'
            : 'Where would you like to go?');

    await _promptAndListenForDestination(greeting);
  }

  Future<void> _promptAndListenForDestination(
    String prompt, {
    VoiceSessionState targetState = VoiceSessionState.listeningForDestination,
  }) async {
    if (_disposed) {
      return;
    }
    _assistantPrompt = prompt;
    _voiceSessionState = targetState;
    _safeNotify();

    if (_ttsEnabled) {
      await _ttsService.speakAndWait(prompt, interrupt: true);
    }
    if (_disposed || _voiceSessionState != targetState) {
      return;
    }
    await _delay(echoTailDelay);
    if (_disposed || _voiceSessionState != targetState) {
      return;
    }
    await startListening();
  }

  Future<void> _handleDestinationTranscript(String transcript) async {
    final useTelugu =
        _appLanguage == AppLanguage.telugu &&
        !_ttsService.isUsingEnglishFallback;

    final parsed = DestinationParser.extractDestination(transcript);
    if (parsed == null || !parsed.isValid) {
      _destinationRetryCount += 1;
      if (_destinationRetryCount >= 3) {
        _voiceSessionState = VoiceSessionState.idle;
        _assistantPrompt = useTelugu
            ? 'గమ్యం గుర్తించలేకపోయాము. మళ్ళీ మాట్లాడటానికి బటన్‌ను నొక్కండి.'
            : 'Could not recognize the destination. Tap Speak whenever you are ready.';
        if (_ttsEnabled) {
          await _ttsService.speakText(_assistantPrompt, interrupt: true);
        }
        _safeNotify();
        return;
      }
      await _promptAndListenForDestination(
        useTelugu
            ? 'క్షమించండి, అర్థం కాలేదు. దయచేసి మీ గమ్యాన్ని మళ్ళీ చెప్పండి.'
            : 'Sorry, I did not catch that destination. Please say where you would like to go.',
      );
      return;
    }

    String query = parsed.query;
    if (parsed.savedAlias == 'home') {
      if (_savedHomePlace == null) {
        _voiceSessionState = VoiceSessionState.idle;
        _assistantPrompt = useTelugu
            ? 'ఇంటి చిరునామా సేవ్ చేయబడలేదు. దయచేసి సెట్టింగ్స్‌లో సేవ్ చేయండి.'
            : 'Home address is not saved yet. Please save it in Settings or say the place name.';
        if (_ttsEnabled) {
          await _ttsService.speakText(_assistantPrompt, interrupt: true);
        }
        _safeNotify();
        return;
      }
      query = _savedHomePlace!;
    } else if (parsed.savedAlias == 'college') {
      if (_savedCollegePlace == null) {
        _voiceSessionState = VoiceSessionState.idle;
        _assistantPrompt = useTelugu
            ? 'కాలేజ్ చిరునామా సేవ్ చేయబడలేదు. దయచేసి సెట్టింగ్స్‌లో సేవ్ చేయండి.'
            : 'College address is not saved yet. Please save it in Settings or say the place name.';
        if (_ttsEnabled) {
          await _ttsService.speakText(_assistantPrompt, interrupt: true);
        }
        _safeNotify();
        return;
      }
      query = _savedCollegePlace!;
    }

    _voiceSessionState = VoiceSessionState.resolvingDestination;
    _assistantPrompt = useTelugu
        ? '$query కోసం వెతుకుతున్నాను...'
        : 'Searching for $query...';
    _safeNotify();

    await searchDestination(query);
    if (_disposed ||
        _voiceSessionState != VoiceSessionState.resolvingDestination) {
      return;
    }

    if (_searchResults.isEmpty) {
      await _promptAndListenForDestination(
        useTelugu
            ? '$query కనుగొనబడలేదు. దయచేసి మరోసారి చెప్పండి.'
            : 'I could not find $query. Please repeat the destination.',
      );
      return;
    }

    if (_searchResults.length == 1) {
      _pendingDestination = _searchResults.first;
      _disambiguationChoices = const [];
      await _promptAndListenForDestination(
        useTelugu
            ? 'మీరు ${_pendingDestination!.shortName} అన్నారా? ప్రారంభించడానికి అవును లేదా మార్చడానికి కాదు అని చెప్పండి.'
            : 'Did you say ${_pendingDestination!.shortName}? Say yes to start, or no to repeat.',
        targetState: VoiceSessionState.confirmingDestination,
      );
      return;
    }

    // Never silently pick an ambiguous destination — ask the user verbally.
    final top = _searchResults.take(3).toList(growable: false);
    _disambiguationChoices = top;
    _pendingDestination = null;
    final optionsText = [
      for (var i = 0; i < top.length; i++)
        useTelugu
            ? '${i + 1} ${top[i].shortName}'
            : '${i + 1} for ${top[i].shortName}',
    ].join(', ');
    await _promptAndListenForDestination(
      useTelugu
          ? 'నేను ${top.length} ప్రదేశాలను కనుగొన్నాను. ఎంచుకోవడానికి $optionsText అని చెప్పండి.'
          : 'I found ${top.length} matching places. Say $optionsText, or say cancel.',
      targetState: VoiceSessionState.disambiguatingDestination,
    );
  }

  Future<void> _handleConfirmationTranscript(String transcript) async {
    final useTelugu =
        _appLanguage == AppLanguage.telugu &&
        !_ttsService.isUsingEnglishFallback;
    final decision = DestinationParser.parseConfirmation(transcript);
    if (decision == true && _pendingDestination != null) {
      await _launchAutonomousRoute(_pendingDestination!);
      return;
    }
    if (decision == false) {
      _pendingDestination = null;
      await _promptAndListenForDestination(
        useTelugu
            ? 'సరే. మీరు ఎక్కడికి వెళ్లాలనుకుంటున్నారు?'
            : 'Okay. Where would you like to go instead?',
      );
      return;
    }
    await _promptAndListenForDestination(
      useTelugu
          ? 'దయచేసి అవును లేదా కాదు అని చెప్పండి. మీ గమ్యం ${_pendingDestination?.shortName ?? ''}.'
          : 'Please say yes to confirm ${_pendingDestination?.shortName ?? 'this place'}, or no to repeat.',
      targetState: VoiceSessionState.confirmingDestination,
    );
  }

  Future<void> _handleDisambiguationTranscript(String transcript) async {
    final useTelugu =
        _appLanguage == AppLanguage.telugu &&
        !_ttsService.isUsingEnglishFallback;
    if (DestinationParser.parseConfirmation(transcript) == false) {
      _disambiguationChoices = const [];
      await _promptAndListenForDestination(
        useTelugu
            ? 'సరే. దయచేసి మీ గమ్యాన్ని మళ్ళీ చెప్పండి.'
            : 'Okay. Please say the destination again.',
      );
      return;
    }
    final idx = DestinationParser.parseSelectionIndex(
      transcript,
      _disambiguationChoices.length,
    );
    if (idx != null) {
      final chosen = _disambiguationChoices[idx];
      _disambiguationChoices = const [];
      _pendingDestination = chosen;
      await _promptAndListenForDestination(
        useTelugu
            ? 'మీరు ${chosen.shortName} ఎంచుకున్నారు. ప్రారంభించడానికి అవును అని చెప్పండి.'
            : 'You selected ${chosen.shortName}. Say yes to start walking guidance.',
        targetState: VoiceSessionState.confirmingDestination,
      );
      return;
    }
    await _promptAndListenForDestination(
      useTelugu
          ? 'దయచేసి ఒకటి, రెండు, లేదా మూడు అని చెప్పండి.'
          : 'Please say one, two, or three, or say cancel.',
      targetState: VoiceSessionState.disambiguatingDestination,
    );
  }

  /// Acquires GPS, calculates pedestrian route, prepares camera, connects to
  /// FastAPI, and starts hands-free guidance automatically.
  Future<bool> _launchAutonomousRoute(DestinationPlace destination) async {
    final useTelugu =
        _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
    _voiceSessionState = VoiceSessionState.preparingSensors;
    _assistantPrompt = useTelugu
        ? '${destination.shortName} కు మార్గం సిద్ధం చేస్తున్నాను.'
        : 'Preparing GPS, camera, and route to ${destination.shortName}.';
    _pendingVoiceAction = PendingVoiceAction.openGuidance;
    _safeNotify();

    if (_ttsEnabled) {
      await _ttsService.speakText(_assistantPrompt, interrupt: true);
    }

    // Sequential permission/sensor prep avoids overlapping Android dialogs.
    if (_cameraEnabled &&
        !_cameraService.isInitialized &&
        !_cameraPermissionBlocked) {
      await prepareCamera();
    }
    if (_disposed) return false;
    if (_locationEnabled &&
        !_locationService.isTracking &&
        !_locationPermissionBlocked) {
      await prepareLocation();
    }
    if (_disposed) return false;

    _voiceSessionState = VoiceSessionState.calculatingRoute;
    _safeNotify();

    final routeOk = await selectDestination(destination);
    if (_disposed) return false;
    if (!routeOk) {
      _voiceSessionState = VoiceSessionState.error;
      _assistantPrompt =
          _destinationError ??
          'Unable to calculate walking route. Check GPS and internet.';
      _safeNotify();
      return false;
    }

    _pendingDestination = null;
    _voiceSessionState = VoiceSessionState.navigating;
    _assistantPrompt = useTelugu
        ? '${destination.shortName} కు మార్గదర్శకత్వం ప్రారంభమైంది.'
        : 'Guidance started to ${destination.shortName}.';
    await startNavigation();
    return true;
  }

  /// Pauses active guidance polling cleanly while keeping the route active.
  Future<void> pauseNavigation() async {
    _navigationRunToken += 1;
    _requestToken += 1;
    _isRequestInFlight = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    _isNavigating = false;
    _voiceSessionState = VoiceSessionState.paused;
    final useTelugu =
        _appLanguage == AppLanguage.telugu &&
        !_ttsService.isUsingEnglishFallback;
    _assistantPrompt = VoiceCommand.pauseNavigation.spokenFeedback(
      useTelugu ? AppLanguage.telugu : AppLanguage.english,
    );
    _safeNotify();
    if (_ttsEnabled) {
      await _ttsService.speakText(_assistantPrompt, interrupt: true);
    }
  }

  /// Resumes guidance after pause (or starts fresh if idle).
  Future<void> resumeNavigation() async {
    _voiceSessionState = VoiceSessionState.navigating;
    _safeNotify();
    await startNavigation();
  }

  void _handleLiveRouteProgress(LocationData location) {
    final route = _activeRoute;
    if (route == null ||
        !_isNavigating ||
        location.latitude == null ||
        location.longitude == null) {
      return;
    }
    // Require a reliable GPS fix for arrival and rerouting decisions.
    if (location.accuracyM == null || location.accuracyM! > 10.0) {
      return;
    }

    final lat = location.latitude!;
    final lon = location.longitude!;

    if (route.hasArrived(lat, lon)) {
      final useTelugu =
          _appLanguage == AppLanguage.telugu &&
          !_ttsService.isUsingEnglishFallback;
      final arrivedMsg = GuidanceComposer.composeSpokenGuidance(
        safety: const SafetyDecision(
          effectiveDirection: NavigationDirection.stop,
          isSafeToProceed: false,
          isOverridden: false,
          warningCode: SafetyWarningCode.none,
        ),
        language: useTelugu ? AppLanguage.telugu : AppLanguage.english,
        route: route,
        location: location,
        arrived: true,
      );
      stopNavigation(stopSpeech: false);
      _voiceSessionState = VoiceSessionState.arrived;
      _assistantPrompt = arrivedMsg;
      _safeNotify();
      if (_ttsEnabled) {
        unawaited(_ttsService.speakText(arrivedMsg, interrupt: true));
      }
      if (_hapticsEnabled) {
        unawaited(_hapticService.playForDirection(NavigationDirection.forward));
      }
      return;
    }

    // Off-route deviation detection + polite throttled recalculation (20s cooldown).
    final now = _clock();
    final canReroute = !_isRerouting &&
        (_lastRerouteAt == null ||
            now.difference(_lastRerouteAt!) >= const Duration(seconds: 20));
    if (canReroute && route.hasDeviated(lat, lon)) {
      _isRerouting = true;
      _lastRerouteAt = now;
      final useTelugu =
          _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
      final msg = useTelugu
          ? 'మీరు మార్గం నుండి దూరంగా వెళ్లారు. కొత్త నడక మార్గాన్ని లెక్కిస్తున్నాను.'
          : 'You are off route. Recalculating walking path.';
      if (_ttsEnabled) {
        unawaited(_ttsService.speakText(msg, interrupt: true));
      }
      unawaited(
        _osmService
            .fetchWalkingRoute(
              fromLatitude: lat,
              fromLongitude: lon,
              destination: route.destination,
            )
            .then((updated) {
              if (!_disposed &&
                  _activeRoute?.destination == route.destination) {
                _activeRoute = updated;
                _safeNotify();
              }
            })
            .catchError((_) {})
            .whenComplete(() {
              _isRerouting = false;
            }),
      );
    }
  }

  /// Toggles camera frame streaming mode (`POST /api/v1/navigate/frame`).
  Future<void> updateCameraEnabled(bool enabled) async {
    await _settingsService.saveCameraEnabled(enabled);
    _cameraEnabled = enabled;
    _cameraNotice = null;
    _cameraPermissionPermanentlyDenied = false;
    _cameraPermissionBlocked = false;
    if (!enabled) {
      await releaseCamera();
    } else {
      _safeNotify();
    }
  }

  /// Requests location permission and starts live GPS tracking.
  ///
  /// Safe on emulators/devices without GPS — falls back cleanly with a notice.
  Future<bool> prepareLocation() async {
    if (!_locationEnabled) {
      return false;
    }
    if (_locationService.isTracking) {
      return true;
    }
    if (isRequestingPermission) {
      return false;
    }
    final locationToken = ++_locationToken;
    _locationNotice = null;
    _locationPermissionPermanentlyDenied = false;
    _locationPermissionBlocked = false;
    _activePermissionRequests += 1;
    _safeNotify();

    final PermissionOutcome permission;
    try {
      permission = await _permissionService.requestLocation();
    } finally {
      _activePermissionRequests -= 1;
    }
    if (locationToken != _locationToken || _disposed || !_locationEnabled) {
      return false;
    }
    if (permission == PermissionOutcome.denied) {
      _locationPermissionBlocked = true;
      _locationNotice = 'Location permission denied. Allow GPS for "Where Am I" and walking routes.';
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.permanentlyDenied) {
      _locationPermissionBlocked = true;
      _locationPermissionPermanentlyDenied = true;
      _locationNotice = 'Location permission is permanently denied. Open App Settings to enable GPS.';
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.unavailable) {
      _locationPermissionBlocked = true;
      _locationNotice = 'Location permission is unavailable on this platform.';
      _safeNotify();
      return false;
    }

    final started = await _locationService.startTracking(
      onLocation: (location) {
        if (locationToken != _locationToken || _disposed) {
          return;
        }
        _currentLocation = location;
        _locationNotice = null;
        _handleLiveRouteProgress(location);
        _safeNotify();
      },
      onError: (error) {
        if (locationToken != _locationToken || _disposed) {
          return;
        }
        _locationNotice = error;
        _safeNotify();
      },
    );
    if (locationToken != _locationToken || _disposed || !_locationEnabled) {
      if (started) {
        await _locationService.stopTracking();
      }
      return false;
    }
    if (!started) {
      _locationNotice = _locationService.lastError;
    }
    _safeNotify();
    return started;
  }

  /// Stops live GPS tracking cleanly (call on background or screen exit).
  Future<void> releaseLocation({bool notify = true}) async {
    _locationToken += 1;
    await _locationService.stopTracking();
    if (notify) {
      _safeNotify();
    }
  }

  /// Toggles GPS & OpenStreetMap walking navigation.
  Future<void> updateLocationEnabled(bool enabled) async {
    await _settingsService.saveLocationEnabled(enabled);
    _locationEnabled = enabled;
    _locationNotice = null;
    _locationPermissionPermanentlyDenied = false;
    _locationPermissionBlocked = false;
    if (!enabled) {
      _searchToken += 1;
      _routeToken += 1;
      _currentLocation = null;
      _currentAddress = null;
      _activeRoute = null;
      _searchResults = const [];
      _destinationError = null;
      await releaseLocation();
    } else {
      _safeNotify();
    }
  }

  /// Speaks the user's current street address (via free OSM Nominatim) or
  /// rounded GPS coordinates as an offline fallback.
  Future<String> announceCurrentLocation() async {
    final useTeluguText =
        _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
    if (!_locationEnabled) {
      final msg = useTeluguText
          ? 'సెట్టింగ్స్‌లో జీపీఎస్ ఆఫ్‌లో ఉంది.'
          : 'GPS is turned off in Settings.';
      _locationNotice = msg;
      if (_ttsEnabled) {
        await _ttsService.speakText(msg, interrupt: true);
      }
      _safeNotify();
      return msg;
    }

    var loc = _currentLocation ?? _locationService.lastLocation;
    if (loc == null && !_locationPermissionBlocked) {
      await prepareLocation();
      if (_disposed) {
        return '';
      }
      if (!_locationPermissionBlocked && _locationEnabled) {
        loc = _currentLocation ?? await _locationService.getCurrentLocation();
        if (loc != null) {
          _currentLocation = loc;
        }
      }
    }

    if (loc == null || loc.latitude == null || loc.longitude == null) {
      final msg = useTeluguText
          ? VoiceCommand.whereAmI.spokenFeedback(AppLanguage.telugu)
          : (_locationNotice ??
                _locationService.lastError ??
                VoiceCommand.whereAmI.spokenFeedback(AppLanguage.english));
      if (_ttsEnabled && !_disposed) {
        await _ttsService.speakText(msg, interrupt: true);
      }
      _safeNotify();
      return msg;
    }

    final lat = loc.latitude!;
    final lon = loc.longitude!;
    String spoken;
    try {
      final address = await _osmService.reverseGeocode(lat, lon);
      if (_disposed) {
        return '';
      }
      _currentAddress = address;
      _locationNotice = null;
      spoken = useTeluguText
          ? 'మీరు $address సమీపంలో ఉన్నారు.'
          : 'You are near $address.';
    } on AppException {
      if (_disposed) {
        return '';
      }
      spoken = useTeluguText
          ? 'ఇంటర్నెట్ అందుబాటులో లేదు. మీ స్థానం ${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}.'
          : 'Offline address lookup. Your coordinates are ${lat.toStringAsFixed(4)}, ${lon.toStringAsFixed(4)}.';
    }

    if (_ttsEnabled && !_disposed) {
      await _ttsService.speakText(spoken, interrupt: true);
    }
    _safeNotify();
    return spoken;
  }

  /// Searches destinations via free OpenStreetMap Nominatim.
  Future<void> searchDestination(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      _searchToken += 1;
      _destinationError =
          'Enter at least 2 characters to search a destination.';
      _searchResults = const [];
      _isSearchingDestination = false;
      _safeNotify();
      return;
    }

    final token = ++_searchToken;
    _isSearchingDestination = true;
    _destinationError = null;
    _safeNotify();
    try {
      final results = await _osmService.searchDestinations(trimmed);
      if (token != _searchToken || _disposed) {
        return;
      }
      _searchResults = results;
      if (results.isEmpty) {
        _destinationError = 'No OpenStreetMap places found for "$trimmed".';
        if (_ttsEnabled) {
          await _ttsService.speakText(_destinationError!, interrupt: true);
        }
      }
    } on AppException catch (e) {
      if (token != _searchToken || _disposed) {
        return;
      }
      _searchResults = const [];
      _destinationError = e.message;
      if (_ttsEnabled) {
        await _ttsService.speakText(e.message, interrupt: true);
      }
    } catch (_) {
      if (token != _searchToken || _disposed) {
        return;
      }
      _searchResults = const [];
      _destinationError = 'Could not search destinations right now.';
      if (_ttsEnabled) {
        await _ttsService.speakText(_destinationError!, interrupt: true);
      }
    } finally {
      if (token == _searchToken) {
        _isSearchingDestination = false;
        _safeNotify();
      }
    }
  }

  /// Fetches a free OSRM pedestrian walking route to [destination].
  Future<bool> selectDestination(DestinationPlace destination) async {
    if (!_locationEnabled) {
      _destinationError = 'Enable GPS in Settings to compute a walking route.';
      if (_ttsEnabled) {
        await _ttsService.speakText(_destinationError!, interrupt: true);
      }
      _safeNotify();
      return false;
    }

    final token = ++_routeToken;
    _isLoadingRoute = true;
    _destinationError = null;
    _safeNotify();
    try {
      var loc = _currentLocation ?? _locationService.lastLocation;
      if (loc == null && !_locationPermissionBlocked) {
        await prepareLocation();
        if (token != _routeToken || _disposed) {
          return false;
        }
        if (!_locationPermissionBlocked && _locationEnabled) {
          loc = _currentLocation ?? await _locationService.getCurrentLocation();
          if (loc != null) {
            _currentLocation = loc;
          }
        }
      }
      if (token != _routeToken || _disposed) {
        return false;
      }
      if (loc == null || loc.latitude == null || loc.longitude == null) {
        _destinationError =
            _locationNotice ??
            _locationService.lastError ??
            'Waiting for a GPS fix before calculating a walking route.';
        if (_ttsEnabled) {
          await _ttsService.speakText(_destinationError!, interrupt: true);
        }
        return false;
      }

      final route = await _osmService.fetchWalkingRoute(
        fromLatitude: loc.latitude!,
        fromLongitude: loc.longitude!,
        destination: destination,
      );
      if (token != _routeToken || _disposed) {
        return false;
      }
      _activeRoute = route;
      _searchResults = const [];

      if (_ttsEnabled && !_disposed) {
        final useTeluguText =
            _appLanguage == AppLanguage.telugu &&
            !_ttsService.isUsingEnglishFallback;
        final next =
            route.nextStep?.localizedInstruction(
              useTeluguText ? AppLanguage.telugu : AppLanguage.english,
            ) ??
            '';
        final summary = useTeluguText
            ? '${destination.shortName} కు నడక దూరం ${route.formattedDistance}. $next'
            : 'Walking route to ${destination.shortName}, ${route.formattedDistance}, about ${route.formattedDuration}. $next';
        await _ttsService.speakText(summary, interrupt: true);
      }
      return true;
    } on AppException catch (e) {
      if (token != _routeToken || _disposed) {
        return false;
      }
      _destinationError = e.message;
      if (_ttsEnabled) {
        await _ttsService.speakText(e.message, interrupt: true);
      }
      return false;
    } catch (_) {
      if (token != _routeToken || _disposed) {
        return false;
      }
      _destinationError = 'Could not load walking route right now.';
      if (_ttsEnabled) {
        await _ttsService.speakText(_destinationError!, interrupt: true);
      }
      return false;
    } finally {
      if (token == _routeToken) {
        _isLoadingRoute = false;
        _safeNotify();
      }
    }
  }

  /// Clears active walking route and destination search results.
  void clearWalkingRoute() {
    _searchToken += 1;
    _routeToken += 1;
    _activeRoute = null;
    _searchResults = const [];
    _destinationError = null;
    _isSearchingDestination = false;
    _isLoadingRoute = false;
    _safeNotify();
  }

  /// Requests one navigation direction (uploads a camera frame when ready,
  /// otherwise falls back cleanly to metadata-only `/api/v1/navigate`).
  Future<void> fetchNextDirection({
    String? voiceCommand,
    bool forceSpeak = false,
  }) async {
    if (_isRequestInFlight) {
      return;
    }
    final requestToken = ++_requestToken;
    _isRequestInFlight = true;
    _navigationError = null;
    _safeNotify();

    try {
      NavigationResponse response;
      if (_cameraEnabled && _cameraService.isInitialized) {
        final frame = await _cameraService.captureFrame();
        if (requestToken != _requestToken || _disposed) {
          return;
        }
        if (frame != null) {
          response = await _repository.requestDirectionFromFrame(
            imageBytes: frame.bytes,
            filename: frame.filename,
            location: _currentLocation,
            voiceCommand: voiceCommand,
            sessionId: _sessionId,
          );
          if (requestToken != _requestToken || _disposed) {
            return;
          }
          _lastFrameSent = true;
          _lastFrameSizeBytes = frame.bytes.length;
          _cameraNotice = null;
        } else {
          _cameraNotice =
              _cameraService.lastError ??
              'Could not capture camera frame. Using metadata fallback.';
          response = await _repository.requestDirection(
            location: _currentLocation,
            voiceCommand: voiceCommand,
            sessionId: _sessionId,
          );
          if (requestToken != _requestToken || _disposed) {
            return;
          }
          _lastFrameSent = false;
          _lastFrameSizeBytes = null;
        }
      } else {
        response = await _repository.requestDirection(
          location: _currentLocation,
          voiceCommand: voiceCommand,
          sessionId: _sessionId,
        );
        if (requestToken != _requestToken || _disposed) {
          return;
        }
        _lastFrameSent = false;
        _lastFrameSizeBytes = null;
      }

      _lastResponse = response;
      _lastPerceptionAt =
          (_lastFrameSent &&
              response.frameReceived &&
              response.perceptionVerified &&
              response.engine.trim().toLowerCase() == 'real')
          ? _clock()
          : null;
      _stepCount += 1;
      _connectionStatus = ConnectionStateStatus.connected;
      _connectionError = null;

      final safetyDecision = _safetyLayer.evaluate(
        proposedResponse: response,
        backendConnected: true,
        now: _clock(),
        lastPerceptionAt: _lastPerceptionAt,
        currentLocation: _currentLocation,
      );
      _lastSafetyDecision = safetyDecision;

      final feedbackFutures = <Future<void>>[];
      if (_hapticsEnabled) {
        feedbackFutures.add(
          _hapticService.playForDirection(safetyDecision.effectiveDirection),
        );
      }
      if (_ttsEnabled) {
        if (safetyDecision.isOverridden) {
          final useTelugu =
              _appLanguage == AppLanguage.telugu &&
              !_ttsService.isUsingEnglishFallback;
          final msg = GuidanceComposer.composeSpokenGuidance(
            safety: safetyDecision,
            language: useTelugu ? AppLanguage.telugu : AppLanguage.english,
            route: _activeRoute,
            location: _currentLocation,
          );
          feedbackFutures.add(_ttsService.speakText(msg, interrupt: true));
        } else {
          feedbackFutures.add(
            _ttsService.speakNavigation(
              response,
              language: _appLanguage,
              force: forceSpeak,
            ),
          );
        }
      }
      if (feedbackFutures.isNotEmpty) {
        await Future.wait(feedbackFutures);
      }
    } on AppException catch (e) {
      if (requestToken != _requestToken || _disposed) {
        return;
      }
      _navigationError = e.message;
      _lastPerceptionAt = null;
      if (e.isNetworkError) {
        _connectionStatus = ConnectionStateStatus.disconnected;
        _connectionError = e.message;
      }
      _lastSafetyDecision = _safetyLayer.evaluate(
        proposedResponse: _lastResponse,
        backendConnected: !e.isNetworkError,
        now: _clock(),
        lastPerceptionAt: null,
        currentLocation: _currentLocation,
      );
      if (_hapticsEnabled) {
        await _hapticService.playAlert();
      }
      if (_ttsEnabled && requestToken == _requestToken && !_disposed) {
        final phrase =
            _lastSafetyDecision?.reason ??
            (e.isNetworkError
                ? (_ttsService.isUsingEnglishFallback
                      ? AppLanguage.english.networkErrorPhrase
                      : _appLanguage.networkErrorPhrase)
                : e.message);
        await _ttsService.speakText(phrase, interrupt: true);
      }
    } catch (_) {
      if (requestToken != _requestToken || _disposed) {
        return;
      }
      _navigationError = 'Unexpected error while fetching navigation guidance.';
      _lastPerceptionAt = null;
      _lastSafetyDecision = _safetyLayer.evaluate(
        proposedResponse: _lastResponse,
        backendConnected:
            _connectionStatus != ConnectionStateStatus.disconnected,
        now: _clock(),
        lastPerceptionAt: null,
        currentLocation: _currentLocation,
      );
      if (_hapticsEnabled) {
        await _hapticService.playAlert();
      }
      if (_ttsEnabled && requestToken == _requestToken && !_disposed) {
        await _ttsService.speakText(
          _lastSafetyDecision?.reason ?? _navigationError!,
          interrupt: true,
        );
      }
    } finally {
      if (requestToken == _requestToken) {
        _isRequestInFlight = false;
        _safeNotify();
      }
    }
  }

  /// Speaks using Telugu only when Telugu TTS is actually active; otherwise falls back to English.
  Future<void> _speakFeedback(VoiceCommand command) async {
    if (!_ttsEnabled) {
      return;
    }
    final useEnglish =
        _appLanguage == AppLanguage.english ||
        _ttsService.isUsingEnglishFallback;
    final text = useEnglish
        ? command.spokenFeedback(AppLanguage.english)
        : command.spokenFeedback(AppLanguage.telugu);
    await _ttsService.speakText(
      command == VoiceCommand.switchToTelugu &&
              _ttsService.isUsingEnglishFallback
          ? 'Switched to Telugu mode. Install Telugu voice pack for Telugu speech.'
          : text,
      interrupt: true,
    );
  }

  /// Requests microphone permission, pauses TTS, and listens for a command.
  Future<bool> startListening() async {
    if (_isListening) {
      return true;
    }
    if (isRequestingPermission) {
      return false;
    }
    final listenToken = ++_listenToken;
    _voiceNotice = null;
    _micPermissionPermanentlyDenied = false;

    _activePermissionRequests += 1;
    final PermissionOutcome permission;
    try {
      permission = await _permissionService.requestMicrophone();
    } finally {
      _activePermissionRequests -= 1;
    }
    if (listenToken != _listenToken || _disposed) {
      return false;
    }
    if (permission == PermissionOutcome.denied) {
      final useTeluguText =
          _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
      _voiceNotice = useTeluguText
          ? 'మైక్రోఫోన్ అనుమతి నిరాకరించబడింది. వాయిస్ కమాండ్‌ల కోసం మైక్ అనుమతి ఇవ్వండి.'
          : 'Microphone permission denied. Allow mic access to use voice commands.';
      if (_ttsEnabled) {
        await _ttsService.speakText(_voiceNotice!, interrupt: true);
      }
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.permanentlyDenied) {
      _micPermissionPermanentlyDenied = true;
      final useTeluguText =
          _appLanguage == AppLanguage.telugu && !_ttsService.isUsingEnglishFallback;
      _voiceNotice = useTeluguText
          ? 'మైక్రోఫోన్ అనుమతి శాశ్వతంగా నిరాకరించబడింది. యాప్ సెట్టింగ్స్‌లో ఎనేబుల్ చేయండి.'
          : 'Microphone permission is permanently denied. Open App Settings to enable it.';
      if (_ttsEnabled) {
        await _ttsService.speakText(_voiceNotice!, interrupt: true);
      }
      _safeNotify();
      return false;
    }
    if (permission == PermissionOutcome.unavailable) {
      _voiceNotice =
          'Microphone permission check is unavailable on this device.';
      _safeNotify();
      return false;
    }

    // Crucial: stop ongoing TTS first so the mic never transcribes NavAstra's own voice.
    await _ttsService.stop();
    if (listenToken != _listenToken || _disposed) {
      return false;
    }
    _lastRecognizedText = '';
    _finalResultHandled = false;
    _isListening = true;
    _safeNotify();

    final started = await _sttService.startListening(
      language: _appLanguage,
      onResult: (words, isFinal) {
        if (listenToken != _listenToken || _disposed) {
          return;
        }
        _lastRecognizedText = words;
        _safeNotify();
        if (isFinal && !_finalResultHandled) {
          _finalResultHandled = true;
          _isListening = false;
          _safeNotify();
          unawaited(handleRecognizedCommand(words));
        }
      },
      onStatus: (status) {
        if (listenToken != _listenToken || _disposed) {
          return;
        }
        if (status == 'listening') {
          _isListening = true;
        } else if (status == 'notListening' || status == 'done') {
          _isListening = false;
        }
        _safeNotify();
      },
      onError: (error) {
        if (listenToken != _listenToken || _disposed) {
          return;
        }
        _isListening = false;
        _voiceNotice = error;
        _safeNotify();
      },
    );

    if (listenToken != _listenToken || _disposed) {
      if (started) {
        await _sttService.stopListening();
      }
      return false;
    }

    if (!started) {
      _isListening = false;
      _voiceNotice = _sttService.lastWarning ?? 'Could not start listening.';
      _safeNotify();
      return false;
    }

    return true;
  }

  /// Stops active microphone listening.
  Future<void> stopListening() async {
    _listenToken += 1;
    await _sttService.stopListening();
    if (_isListening) {
      _isListening = false;
      _safeNotify();
    }
  }

  /// Opens Android App Settings so users can re-enable a permanently denied permission.
  Future<bool> openAppPermissionSettings() {
    return _permissionService.openSystemSettings();
  }

  /// Parses and executes a recognized English or Telugu voice command
  /// (including natural-language destination extraction & confirmation).
  Future<VoiceCommand> handleRecognizedCommand(String transcript) async {
    _lastRecognizedText = transcript.trim();
    final command = VoiceCommand.parse(transcript);
    _lastVoiceCommand = command;
    _safeNotify();

    // Critical safety rule: STOP always wins regardless of conversation state.
    if (command == VoiceCommand.stopNavigation) {
      stopNavigation(stopSpeech: !_ttsEnabled);
      await _speakFeedback(command);
      _safeNotify();
      return command;
    }

    // State-aware conversational turns for destination discovery & confirmation.
    // Still allow global utility commands (language, settings, help) anytime.
    final isUtilityCommand =
        command == VoiceCommand.openSettings ||
        command == VoiceCommand.switchToEnglish ||
        command == VoiceCommand.switchToTelugu ||
        command == VoiceCommand.help;
    if (!isUtilityCommand) {
      if (_voiceSessionState == VoiceSessionState.confirmingDestination) {
        await _handleConfirmationTranscript(transcript);
        _safeNotify();
        return command;
      }
      if (_voiceSessionState == VoiceSessionState.disambiguatingDestination) {
        await _handleDisambiguationTranscript(transcript);
        _safeNotify();
        return command;
      }
      if (_voiceSessionState == VoiceSessionState.listeningForDestination) {
        await _handleDestinationTranscript(transcript);
        _safeNotify();
        return command;
      }
    }

    switch (command) {
      case VoiceCommand.stopNavigation:
        break; // Already handled above.
      case VoiceCommand.pauseNavigation:
        await pauseNavigation();
      case VoiceCommand.resumeNavigation:
        await resumeNavigation();
      case VoiceCommand.changeDestination:
        stopNavigation(stopSpeech: false);
        await startVoiceAssistantFlow(greet: false);
      case VoiceCommand.distanceToDestination:
        final useTelugu =
            _appLanguage == AppLanguage.telugu &&
            !_ttsService.isUsingEnglishFallback;
        final route = _activeRoute;
        final loc = _currentLocation;
        if (route != null && loc?.latitude != null && loc?.longitude != null) {
          final msg = GuidanceComposer.formatRemainingDistance(
            route: route,
            location: loc!,
            language: useTelugu ? AppLanguage.telugu : AppLanguage.english,
          );
          if (_ttsEnabled) {
            await _ttsService.speakText(msg, interrupt: true);
          }
        } else {
          await _speakFeedback(command);
        }
      case VoiceCommand.startNavigation:
        _pendingVoiceAction = PendingVoiceAction.openGuidance;
        _safeNotify();
        // Start immediately so the first direction speaks without getting cut off.
        await startNavigation();
      case VoiceCommand.repeatInstruction:
        if (_lastResponse == null) {
          if (_ttsEnabled) {
            final useTeluguText =
                _appLanguage == AppLanguage.telugu &&
                !_ttsService.isUsingEnglishFallback;
            await _ttsService.speakText(
              useTeluguText
                  ? 'ఇంకా ఎలాంటి సూచన అందలేదు.'
                  : 'No navigation instruction yet.',
              interrupt: true,
            );
          }
        } else {
          await repeatLastInstruction();
        }
      case VoiceCommand.nextDirection:
        await fetchNextDirection(
          voiceCommand: _lastRecognizedText,
          forceSpeak: true,
        );
      case VoiceCommand.switchToEnglish:
        await updateLanguage(AppLanguage.english);
        await _speakFeedback(command);
      case VoiceCommand.switchToTelugu:
        await updateLanguage(AppLanguage.telugu);
        await _speakFeedback(command);
      case VoiceCommand.openSettings:
        _pendingVoiceAction = PendingVoiceAction.openSettings;
        _safeNotify();
        await _speakFeedback(command);
      case VoiceCommand.whereAmI:
        await announceCurrentLocation();
      case VoiceCommand.help:
      case VoiceCommand.unknown:
        await _speakFeedback(command);
    }

    _safeNotify();
    return command;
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
    _voiceSessionState = VoiceSessionState.navigating;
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

  /// Stops continuous guidance polling, active speech, and mic listening.
  void stopNavigation({bool stopSpeech = true, bool notify = true}) {
    _navigationRunToken += 1;
    _requestToken += 1;
    _isRequestInFlight = false;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (stopSpeech) {
      unawaited(_ttsService.stop());
    }
    if (_isListening) {
      unawaited(stopListening());
    }
    if (_isNavigating) {
      _isNavigating = false;
      _voiceSessionState = VoiceSessionState.idle;
      if (notify) {
        _safeNotify();
      }
    } else if (_voiceSessionState ==
            VoiceSessionState.listeningForDestination ||
        _voiceSessionState == VoiceSessionState.confirmingDestination ||
        _voiceSessionState == VoiceSessionState.disambiguatingDestination ||
        _voiceSessionState == VoiceSessionState.paused) {
      _voiceSessionState = VoiceSessionState.idle;
      if (notify) {
        _safeNotify();
      }
    } else if (notify) {
      _safeNotify();
    }
  }

  /// Clears previous direction results on demand (keeps settings intact).
  void clearSessionHistory() {
    _lastResponse = null;
    _navigationError = null;
    _stepCount = 0;
    _lastFrameSent = false;
    _lastFrameSizeBytes = null;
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
      rate
          .clamp(AppConfig.minSpeechRate, AppConfig.maxSpeechRate)
          .toStringAsFixed(2),
    );
    await _settingsService.saveSpeechRate(rounded);
    _speechRate = rounded;
    await _ttsService.setSpeechRate(rounded);
    _safeNotify();
  }

  /// Switches spoken & listening language between English and Telugu.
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
    _requestToken += 1;
    _listenToken += 1;
    _cameraToken += 1;
    _locationToken += 1;
    _searchToken += 1;
    _routeToken += 1;
    _pollTimer?.cancel();
    _pollTimer = null;
    unawaited(_cameraService.dispose());
    unawaited(_locationService.dispose());
    _osmService.dispose();
    unawaited(_sttService.dispose());
    unawaited(_ttsService.dispose());
    super.dispose();
  }
}
