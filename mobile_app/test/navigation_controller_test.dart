import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navastra_app/core/constants/app_language.dart';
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
import 'package:navastra_app/domain/repositories/navigation_repository.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_service_test.dart';
import 'location_and_osm_test.dart';
import 'tts_and_haptics_test.dart';
import 'voice_command_and_stt_test.dart';

class _FakeHapticService extends HapticService {
  final List<NavigationDirection> directions = [];
  int alerts = 0;

  @override
  Future<void> playForDirection(NavigationDirection direction) async {
    directions.add(direction);
  }

  @override
  Future<void> playAlert() async {
    alerts += 1;
  }
}

class _FakeRepository implements NavigationRepository {
  final List<NavigationDirection> sequence = [
    NavigationDirection.forward,
    NavigationDirection.left,
    NavigationDirection.right,
    NavigationDirection.stop,
  ];
  int _index = 0;
  Completer<HealthStatus>? healthCompleter;
  bool failHealth = false;
  AppException? nextNavigateError;
  Completer<NavigationResponse>? pendingCompleter;
  int navigateCalls = 0;
  int frameCalls = 0;
  LocationData? lastSentLocation;

  @override
  Future<HealthStatus> checkHealth() async {
    if (healthCompleter != null) {
      return healthCompleter!.future;
    }
    if (failHealth) {
      throw const AppException('Offline', isNetworkError: true);
    }
    return const HealthStatus(
      status: 'ok',
      app: 'NavAstra Backend',
      version: '0.1.0',
      engine: 'dummy',
    );
  }

  @override
  Future<EngineStatus> getEngineStatus() async {
    return const EngineStatus(
      status: 'ready',
      engine: 'dummy',
      dummyStrategy: 'cycle',
      availableDirections: NavigationDirection.values,
      frameEndpoint: '/api/v1/navigate/frame',
      jsonEndpoint: '/api/v1/navigate',
    );
  }

  @override
  Future<NavigationResponse> requestDirection({
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    navigateCalls += 1;
    lastSentLocation = location;
    if (pendingCompleter != null) {
      return pendingCompleter!.future;
    }
    if (nextNavigateError != null) {
      final err = nextNavigateError!;
      nextNavigateError = null;
      throw err;
    }
    final dir = sequence[_index % sequence.length];
    _index += 1;
    return NavigationResponse(
      direction: dir,
      instruction: dir.spokenFallback,
      confidence: 0.85,
      obstacles: dir == NavigationDirection.stop
          ? const [
              DetectedObstacle(
                label: 'simulated_obstacle',
                confidence: 0.9,
                distanceM: 1.2,
                position: 'center',
              ),
            ]
          : const [],
      distanceM: dir == NavigationDirection.stop ? 1.2 : null,
      engine: 'dummy',
      modelVersion: 'dummy-v1',
      frameReceived: false,
      timestamp: DateTime.utc(2026, 12, 21, 10, 0),
    );
  }

  @override
  Future<NavigationResponse> requestDirectionFromFrame({
    required Uint8List imageBytes,
    required String filename,
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    frameCalls += 1;
    lastSentLocation = location;
    final dir = sequence[_index % sequence.length];
    _index += 1;
    return NavigationResponse(
      direction: dir,
      instruction: dir.spokenFallback,
      confidence: 0.85,
      obstacles: const [],
      engine: 'dummy',
      modelVersion: 'dummy-v1',
      frameReceived: true,
      frameInfo: FrameInfo(
        filename: filename,
        contentType: 'application/octet-stream',
        sizeBytes: imageBytes.length,
      ),
      timestamp: DateTime.utc(2026, 12, 22, 11, 0),
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('initialize loads defaults and checks backend connection', () async {
    final repo = _FakeRepository();
    final controller = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.isInitialized, isTrue);
    expect(controller.baseUrl, 'http://10.0.2.2:8000');
    expect(controller.connectionStatus, ConnectionStateStatus.connected);
    expect(controller.engineStatus?.dummyStrategy, 'cycle');
  });

  test(
    'fetchNextDirection cycles all 4 directions and fires haptics',
    () async {
      final repo = _FakeRepository();
      final haptics = _FakeHapticService();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: haptics,
        ttsService: TtsService(adapter: FakeTtsAdapter()),
      );
      addTearDown(controller.dispose);

      for (var i = 0; i < 4; i++) {
        await controller.fetchNextDirection();
      }

      expect(controller.stepCount, 4);
      expect(controller.lastResponse?.direction, NavigationDirection.stop);
      expect(haptics.directions, List.filled(4, NavigationDirection.stop));
    },
  );

  test('ignores overlapping requests while one is in flight', () async {
    final repo = _FakeRepository()
      ..pendingCompleter = Completer<NavigationResponse>();
    final controller = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(controller.dispose);

    final first = controller.fetchNextDirection();
    final second = controller.fetchNextDirection();
    expect(repo.navigateCalls, 1);

    repo.pendingCompleter!.complete(
      NavigationResponse(
        direction: NavigationDirection.forward,
        instruction: 'Go forward.',
        confidence: 0.9,
        obstacles: const [],
        engine: 'dummy',
        modelVersion: 'dummy-v1',
        frameReceived: false,
        timestamp: DateTime.utc(2026, 12, 21),
      ),
    );
    await Future.wait([first, second]);
    expect(controller.stepCount, 1);
  });

  test(
    'network errors mark backend disconnected and trigger alert haptic',
    () async {
      final repo = _FakeRepository()
        ..nextNavigateError = const AppException(
          'Cannot reach server',
          isNetworkError: true,
        );
      final haptics = _FakeHapticService();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: haptics,
        ttsService: TtsService(adapter: FakeTtsAdapter()),
      );
      addTearDown(controller.dispose);

      await controller.fetchNextDirection();

      expect(controller.connectionStatus, ConnectionStateStatus.disconnected);
      expect(controller.navigationError, 'Cannot reach server');
      expect(haptics.alerts, 1);
    },
  );

  test('persists server URL, poll interval, and haptics toggle', () async {
    final repo = _FakeRepository();
    final controller = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(controller.dispose);

    await controller.updateBaseUrl('http://192.168.1.55:8000/');
    await controller.updatePollIntervalSeconds(4);
    await controller.updateHapticsEnabled(false);

    expect(controller.baseUrl, 'http://192.168.1.55:8000');
    expect(controller.pollIntervalSeconds, 4);
    expect(controller.hapticsEnabled, isFalse);

    final reloaded = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(reloaded.dispose);
    await reloaded.initialize();

    expect(reloaded.baseUrl, 'http://192.168.1.55:8000');
    expect(reloaded.pollIntervalSeconds, 4);
    expect(reloaded.hapticsEnabled, isFalse);
  });

  test(
    'startNavigation and stopNavigation toggle active state cleanly',
    () async {
      final repo = _FakeRepository();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
      );
      addTearDown(controller.dispose);

      await controller.startNavigation();
      expect(controller.isNavigating, isTrue);
      expect(controller.stepCount, 1);

      controller.stopNavigation();
      expect(controller.isNavigating, isFalse);
    },
  );

  test(
    'stale checkConnection result does not overwrite newer connection check',
    () async {
      final repo = _FakeRepository();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
      );
      addTearDown(controller.dispose);

      final slowStale = Completer<HealthStatus>();
      repo.healthCompleter = slowStale;
      final staleFuture = controller.checkConnection();

      // Newer check succeeds immediately while old one is still pending.
      repo.healthCompleter = null;
      final freshOk = await controller.checkConnection();
      expect(freshOk, isTrue);
      expect(controller.connectionStatus, ConnectionStateStatus.connected);

      // The old check fails late and must be ignored.
      slowStale.completeError(
        const AppException('Old URL down', isNetworkError: true),
      );
      final staleResult = await staleFuture;
      expect(staleResult, isFalse);
      expect(controller.connectionStatus, ConnectionStateStatus.connected);
    },
  );

  test('speaks directions in English/Telugu, repeats, stops, and persists voice settings', () async {
    final adapter = FakeTtsAdapter();
    final tts = TtsService(adapter: adapter);
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: tts,
    );
    addTearDown(controller.dispose);

    await controller.initialize();
    await controller.updateLanguage(AppLanguage.telugu);
    await controller.updateSpeechRate(0.60);
    await controller.fetchNextDirection(forceSpeak: true);

    expect(controller.appLanguage, AppLanguage.telugu);
    expect(controller.speechRate, 0.60);
    expect(
      adapter.spokenTexts.last,
      contains('\u0C06\u0C17\u0C02\u0C21\u0C3F'),
    );

    await controller.repeatLastInstruction();
    expect(adapter.spokenTexts.length, 2);

    final stopsBefore = adapter.stopCalls;
    controller.stopNavigation();
    expect(adapter.stopCalls, greaterThan(stopsBefore));

    await controller.updateTtsEnabled(false);
    await controller.fetchNextDirection(forceSpeak: true);
    expect(adapter.spokenTexts.length, 2); // Muted Ã¢â‚¬â€ no new speech.

    // Persistence check across new controller instance.
    final reloaded = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: FakeSttAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.appLanguage, AppLanguage.telugu);
    expect(reloaded.speechRate, 0.60);
    expect(reloaded.ttsEnabled, isFalse);
  });

  test(
    'startListening stops TTS before opening mic and executes voice commands',
    () async {
      final ttsAdapter = FakeTtsAdapter();
      final sttAdapter = FakeSttAdapter();
      final permAdapter = FakePermissionAdapter(
        status: PermissionStatus.granted,
      );
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: ttsAdapter),
        sttService: SttService(adapter: sttAdapter),
        permissionService: PermissionService(adapter: permAdapter),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final stopsBeforeListen = ttsAdapter.stopCalls;
      final started = await controller.startListening();
      expect(started, isTrue);
      expect(controller.isListening, isTrue);
      expect(ttsAdapter.stopCalls, greaterThan(stopsBeforeListen));

      sttAdapter.emitResult('start navigation', isFinal: true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.isListening, isFalse);
      expect(controller.isNavigating, isTrue);
      expect(controller.lastVoiceCommand, VoiceCommand.startNavigation);
      expect(
        controller.consumePendingVoiceAction(),
        PendingVoiceAction.openGuidance,
      );

      final stopCmd = await controller.handleRecognizedCommand(
        'stop navigation',
      );
      expect(stopCmd, VoiceCommand.stopNavigation);
      expect(controller.isNavigating, isFalse);

      final teCmd = await controller.handleRecognizedCommand('telugu');
      expect(teCmd, VoiceCommand.switchToTelugu);
      expect(controller.appLanguage, AppLanguage.telugu);

      final whereCmd = await controller.handleRecognizedCommand('where am I');
      expect(whereCmd, VoiceCommand.whereAmI);
      expect(ttsAdapter.spokenTexts.last, isNotEmpty);
    },
  );

  test(
    'permanently denied mic permission sets warning and flag cleanly',
    () async {
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        permissionService: PermissionService(
          adapter: FakePermissionAdapter(
            status: PermissionStatus.permanentlyDenied,
          ),
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final started = await controller.startListening();
      expect(started, isFalse);
      expect(controller.micPermissionPermanentlyDenied, isTrue);
      expect(controller.sttWarning, contains('permanently denied'));
    },
  );

  test('stopListening during pending mic permission prevents listening from starting', () async {
    final permCompleter = Completer<PermissionStatus>();
    final permAdapter = FakePermissionAdapter()
      ..pendingCompleter = permCompleter;
    final sttAdapter = FakeSttAdapter();
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: sttAdapter),
      permissionService: PermissionService(adapter: permAdapter),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final listenFuture = controller.startListening();
    await controller.stopListening();
    permCompleter.complete(PermissionStatus.granted);

    final started = await listenFuture;
    expect(started, isFalse);
    expect(controller.isListening, isFalse);
    expect(sttAdapter.listenCalls, 0);
  });

  test(
    'switchToTelugu without Telugu TTS pack speaks English fallback notice',
    () async {
      final ttsAdapter = FakeTtsAdapter(availableLocales: {'en-IN'});
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: ttsAdapter),
        sttService: SttService(adapter: FakeSttAdapter()),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await controller.handleRecognizedCommand('telugu');
      expect(controller.appLanguage, AppLanguage.telugu);
      expect(
        ttsAdapter.spokenTexts.last,
        contains('Install Telugu voice pack'),
      );
    },
  );

  test('startNavigation voice command speaks first direction without cut-off banner', () async {
    final ttsAdapter = FakeTtsAdapter();
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: ttsAdapter),
      sttService: SttService(adapter: FakeSttAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.handleRecognizedCommand('start navigation');
    expect(ttsAdapter.spokenTexts, hasLength(1));
    expect(ttsAdapter.spokenTexts.single, contains('Safety hold:'));
  });

  test(
    'mic permission denied in Telugu sets localized Telugu notice',
    () async {
      final ttsAdapter = FakeTtsAdapter(availableLocales: {'en-IN', 'te-IN'});
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: ttsAdapter),
        sttService: SttService(adapter: FakeSttAdapter()),
        permissionService: PermissionService(
          adapter: FakePermissionAdapter(status: PermissionStatus.denied),
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.updateLanguage(AppLanguage.telugu);

      final started = await controller.startListening();
      expect(started, isFalse);
      expect(
        controller.sttWarning,
        contains('\u0C05\u0C28\u0C41\u0C2E\u0C24\u0C3F'),
      );
    },
  );

  test(
    'streams JPEG frame when camera ready and falls back on capture failure',
    () async {
      final repo = _FakeRepository();
      final camAdapter = FakeCameraAdapter();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: camAdapter),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final camOk = await controller.prepareCamera();
      expect(camOk, isTrue);
      expect(controller.cameraReady, isTrue);

      await controller.fetchNextDirection(forceSpeak: true);
      expect(repo.frameCalls, 1);
      expect(repo.navigateCalls, 0);
      expect(controller.lastFrameSent, isTrue);
      expect(controller.lastFrameSizeBytes, camAdapter.frameBytes.length);

      // Simulate transient capture error -> must fall back safely to metadata API.
      camAdapter.throwCameraException = true;
      await controller.fetchNextDirection(forceSpeak: true);
      expect(repo.frameCalls, 1);
      expect(repo.navigateCalls, 1);
      expect(controller.lastFrameSent, isFalse);

      // Disabling camera mode persists and releases camera immediately.
      await controller.updateCameraEnabled(false);
      expect(controller.cameraEnabled, isFalse);
      expect(controller.cameraReady, isFalse);

      final reloaded = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      addTearDown(reloaded.dispose);
      await reloaded.initialize();
      expect(reloaded.cameraEnabled, isFalse);
    },
  );

  test(
    'camera permission permanently denied sets flag and falls back safely',
    () async {
      final repo = _FakeRepository();
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        permissionService: PermissionService(
          adapter: FakePermissionAdapter(
            status: PermissionStatus.permanentlyDenied,
          ),
        ),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      expect(await controller.prepareCamera(), isFalse);
      expect(controller.cameraPermissionPermanentlyDenied, isTrue);
      expect(controller.cameraError, contains('permanently denied'));

      await controller.fetchNextDirection();
      expect(repo.navigateCalls, 1);
    },
  );

  test(
    'releaseCamera during pending permission prevents camera from opening',
    () async {
      final permCompleter = Completer<PermissionStatus>();
      final permAdapter = FakePermissionAdapter()
        ..pendingCompleter = permCompleter;
      final camAdapter = FakeCameraAdapter();
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: camAdapter),
        permissionService: PermissionService(adapter: permAdapter),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final prepFuture = controller.prepareCamera();
      await controller.releaseCamera();
      permCompleter.complete(PermissionStatus.granted);

      expect(await prepFuture, isFalse);
      expect(controller.cameraReady, isFalse);
    },
  );

  test('stopNavigation cancels in-flight fetchNextDirection without speaking or buzzing', () async {
    final repo = _FakeRepository()
      ..pendingCompleter = Completer<NavigationResponse>();
    final haptics = _FakeHapticService();
    final ttsAdapter = FakeTtsAdapter();
    final controller = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: haptics,
      ttsService: TtsService(adapter: ttsAdapter),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final reqFuture = controller.fetchNextDirection(forceSpeak: true);
    controller.stopNavigation();
    repo.pendingCompleter!.complete(
      NavigationResponse(
        direction: NavigationDirection.forward,
        instruction: 'Move forward.',
        confidence: 0.9,
        obstacles: const [],
        engine: 'dummy',
        modelVersion: 'dummy-v1',
        frameReceived: false,
        timestamp: DateTime.utc(2026, 12, 22),
      ),
    );
    await reqFuture;

    expect(controller.stepCount, 0);
    expect(controller.lastResponse, isNull);
    expect(haptics.directions, isEmpty);
    expect(ttsAdapter.spokenTexts, isEmpty);
  });

  test(
    'network error in Telugu fallback mode speaks offline safety warning',
    () async {
      final repo = _FakeRepository()
        ..nextNavigateError = const AppException(
          'Cannot reach server',
          isNetworkError: true,
        );
      final ttsAdapter = FakeTtsAdapter(availableLocales: {'en-IN'});
      final controller = NavigationController(
        repository: repo,
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: ttsAdapter),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.updateLanguage(AppLanguage.telugu);

      await controller.fetchNextDirection(forceSpeak: true);
      expect(
        ttsAdapter.spokenTexts.last,
        'Safety hold: backend perception is offline. Please stop and use your white cane or seek assistance.',
      );
    },
  );
  test('clearSessionHistory resets frame flags and denied camera blocks auto-retry', () async {
    final permAdapter = FakePermissionAdapter(status: PermissionStatus.denied);
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      permissionService: PermissionService(adapter: permAdapter),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    expect(await controller.prepareCamera(), isFalse);
    expect(controller.cameraPermissionBlocked, isTrue);

    await controller.updateCameraEnabled(true);
    expect(controller.cameraPermissionBlocked, isFalse);

    permAdapter.status = PermissionStatus.granted;
    expect(await controller.prepareCamera(), isTrue);
    await controller.fetchNextDirection();
    expect(controller.lastFrameSent, isTrue);
    expect(controller.lastFrameSizeBytes, isNotNull);

    controller.clearSessionHistory();
    expect(controller.lastFrameSent, isFalse);
    expect(controller.lastFrameSizeBytes, isNull);
    expect(controller.stepCount, 0);
  });

  test('Day 6 GPS location flows into backend calls and real Where Am I + OSM route', () async {
    final repo = _FakeRepository();
    final ttsAdapter = FakeTtsAdapter(availableLocales: {'en-IN', 'te-IN'});
    final locAdapter = FakeLocationAdapter(
      initialLocation: LocationData(
        latitude: 17.7341,
        longitude: 83.3211,
        heading: 120.0,
        speedMps: 1.0,
      ),
    );
    addTearDown(locAdapter.dispose);

    final osmClient = MockClient((request) async {
      if (request.url.path == '/reverse') {
        return http.Response(
          jsonEncode({
            'display_name': 'MVP Main Road, Visakhapatnam',
            'address': {'road': 'MVP Main Road', 'city': 'Visakhapatnam'},
          }),
          200,
        );
      }
      if (request.url.path == '/search') {
        return http.Response(
          jsonEncode([
            {
              'name': 'City Hospital',
              'display_name': 'City Hospital, Visakhapatnam',
              'lat': '17.7400',
              'lon': '83.3300',
            },
          ]),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'code': 'Ok',
          'routes': [
            {
              'distance': 600.0,
              'duration': 480.0,
              'legs': [
                {
                  'steps': [
                    {
                      'distance': 300.0,
                      'duration': 240.0,
                      'name': 'Main Road',
                      'maneuver': {'type': 'turn', 'modifier': 'right'},
                    },
                  ],
                },
              ],
            },
          ],
        }),
        200,
      );
    });

    final controller = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: ttsAdapter),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      locationService: LocationService(adapter: locAdapter),
      osmService: OsmNavigationService(
        httpClient: osmClient,
        delay: (_) async {},
      ),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    expect(await controller.prepareLocation(), isTrue);
    await controller.fetchNextDirection();
    expect(repo.lastSentLocation?.latitude, 17.7341);
    expect(repo.lastSentLocation?.longitude, 83.3211);

    final spoken = await controller.announceCurrentLocation();
    expect(spoken, contains('MVP Main Road'));
    expect(controller.currentAddress, contains('Visakhapatnam'));

    await controller.searchDestination('City Hospital');
    expect(controller.searchResults, hasLength(1));

    final routed = await controller.selectDestination(
      controller.searchResults.first,
    );
    expect(routed, isTrue);
    expect(controller.activeRoute?.formattedDistance, '600 m');
    expect(ttsAdapter.spokenTexts.last, contains('City Hospital'));

    controller.clearWalkingRoute();
    expect(controller.activeRoute, isNull);

    await controller.updateLocationEnabled(false);
    expect(controller.locationEnabled, isFalse);
    expect(controller.currentLocation, isNull);

    final reloaded = NavigationController(
      repository: repo,
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      locationService: LocationService(adapter: FakeLocationAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.locationEnabled, isFalse);
  });

  test(
    'announceCurrentLocation falls back to spoken GPS coordinates when offline',
    () async {
      final ttsAdapter = FakeTtsAdapter();
      final locAdapter = FakeLocationAdapter(
        initialLocation: LocationData(latitude: 17.7341, longitude: 83.3211),
      );
      addTearDown(locAdapter.dispose);
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: ttsAdapter),
        locationService: LocationService(adapter: locAdapter),
        osmService: OsmNavigationService(
          httpClient: MockClient(
            (_) async => throw http.ClientException('down'),
          ),
          delay: (_) async {},
        ),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      final msg = await controller.announceCurrentLocation();
      expect(msg, contains('17.7341'));
      expect(msg, contains('83.3211'));
    },
  );

  test('persists TalkBack-quiet mode setting across restarts', () async {
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.talkBackQuietMode, isFalse);

    await controller.updateTalkBackQuietMode(true);
    expect(controller.talkBackQuietMode, isTrue);

    final reloaded = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.talkBackQuietMode, isTrue);
  });

  test(
    'releaseLocation resets locationReady even with cached coordinates',
    () async {
      final locAdapter = FakeLocationAdapter(
        initialLocation: LocationData(latitude: 17.7341, longitude: 83.3211),
      );
      addTearDown(locAdapter.dispose);
      final controller = NavigationController(
        repository: _FakeRepository(),
        settingsService: SettingsService(),
        hapticService: _FakeHapticService(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        locationService: LocationService(adapter: locAdapter),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      expect(await controller.prepareLocation(), isTrue);
      expect(controller.locationReady, isTrue);
      expect(controller.currentLocation, isNotNull);

      await controller.releaseLocation();
      expect(controller.locationReady, isFalse);
    },
  );

  test('denied location permission skips getCurrentPosition in announceCurrentLocation', () async {
    final locAdapter = FakeLocationAdapter();
    addTearDown(locAdapter.dispose);
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      locationService: LocationService(adapter: locAdapter),
      permissionService: PermissionService(
        adapter: FakePermissionAdapter(status: PermissionStatus.denied),
      ),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    await controller.announceCurrentLocation();
    expect(controller.locationPermissionBlocked, isTrue);
    expect(locAdapter.getCurrentPositionCalls, 0);
  });

  test('stale destination search does not overwrite newer results and disable clears them', () async {
    final firstCompleter = Completer<http.Response>();
    final osmClient = MockClient((request) async {
      if (request.url.queryParameters['q'] == 'old') {
        return firstCompleter.future;
      }
      return http.Response(
        jsonEncode([
          {
            'name': 'New Place',
            'display_name': 'New Place, City',
            'lat': '17.74',
            'lon': '83.33',
          },
        ]),
        200,
      );
    });
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      osmService: OsmNavigationService(
        httpClient: osmClient,
        delay: (_) async {},
      ),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final staleSearch = controller.searchDestination('old');
    await controller.searchDestination('new');
    expect(controller.searchResults.single.shortName, 'New Place');

    firstCompleter.complete(
      http.Response(
        jsonEncode([
          {
            'name': 'Old Place',
            'display_name': 'Old Place, City',
            'lat': '17.70',
            'lon': '83.30',
          },
        ]),
        200,
      ),
    );
    await staleSearch;
    expect(controller.searchResults.single.shortName, 'New Place');

    await controller.updateLocationEnabled(false);
    expect(controller.searchResults, isEmpty);
    expect(controller.destinationError, isNull);
  });

  test('overlapping prepareLocation skips cleanly while camera permission dialog is open', () async {
    final permCompleter = Completer<PermissionStatus>();
    final permAdapter = FakePermissionAdapter()
      ..pendingCompleter = permCompleter;
    final locAdapter = FakeLocationAdapter();
    addTearDown(locAdapter.dispose);
    final controller = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      locationService: LocationService(adapter: locAdapter),
      permissionService: PermissionService(adapter: permAdapter),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final camFuture = controller.prepareCamera();
    expect(controller.isRequestingPermission, isTrue);

    // Must not collide with permission_handler or permanently block location.
    expect(await controller.prepareLocation(), isFalse);
    expect(controller.locationPermissionBlocked, isFalse);
    expect(controller.locationError, isNull);

    permAdapter.pendingCompleter = null;
    permAdapter.status = PermissionStatus.granted;
    permCompleter.complete(PermissionStatus.granted);
    expect(await camFuture, isTrue);

    expect(await controller.prepareLocation(), isTrue);
    expect(controller.locationReady, isTrue);
  });
}
