import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tts_and_haptics_test.dart';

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
  }) {
    throw UnimplementedError();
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

  test('fetchNextDirection cycles all 4 directions and fires haptics', () async {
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
    expect(haptics.directions, NavigationDirection.values);
  });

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

  test('network errors mark backend disconnected and trigger alert haptic', () async {
    final repo = _FakeRepository()
      ..nextNavigateError =
          const AppException('Cannot reach server', isNetworkError: true);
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
  });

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

  test('startNavigation and stopNavigation toggle active state cleanly', () async {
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
  });

  test('stale checkConnection result does not overwrite newer connection check',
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

    // Old check now fails late — must be ignored!
    slowStale.completeError(const AppException('Old URL down', isNetworkError: true));
    final staleResult = await staleFuture;
    expect(staleResult, isFalse);
    expect(controller.connectionStatus, ConnectionStateStatus.connected);
  });

  test('speaks directions in English/Telugu, repeats, stops, and persists voice settings',
      () async {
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
    expect(adapter.spokenTexts.last, contains('ముందుకు'));

    await controller.repeatLastInstruction();
    expect(adapter.spokenTexts.length, 2);

    final stopsBefore = adapter.stopCalls;
    controller.stopNavigation();
    expect(adapter.stopCalls, greaterThan(stopsBefore));

    await controller.updateTtsEnabled(false);
    await controller.fetchNextDirection(forceSpeak: true);
    expect(adapter.spokenTexts.length, 2); // Muted — no new speech.

    // Persistence check across new controller instance.
    final reloaded = NavigationController(
      repository: _FakeRepository(),
      settingsService: SettingsService(),
      hapticService: _FakeHapticService(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    addTearDown(reloaded.dispose);
    await reloaded.initialize();
    expect(reloaded.appLanguage, AppLanguage.telugu);
    expect(reloaded.speechRate, 0.60);
    expect(reloaded.ttsEnabled, isFalse);
  });
}
