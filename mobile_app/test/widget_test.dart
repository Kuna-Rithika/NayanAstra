import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/app.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/data/services/camera_service.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/location_service.dart';
import 'package:navastra_app/data/services/permission_service.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/data/services/stt_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/services/navigation_safety_layer.dart';
import 'package:navastra_app/presentation/widgets/direction_banner.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_service_test.dart';
import 'location_and_osm_test.dart';
import 'tts_and_haptics_test.dart';
import 'voice_command_and_stt_test.dart';

class _NoopHaptics extends HapticService {
  const _NoopHaptics();

  @override
  Future<void> playForDirection(NavigationDirection direction) async {}

  @override
  Future<void> playAlert() async {}
}

class _StubRepository implements NavigationRepository {
  int _idx = 0;

  @override
  Future<HealthStatus> checkHealth() async => const HealthStatus(
    status: 'ok',
    app: 'NavAstra Backend',
    version: '0.1.0',
    engine: 'dummy',
  );

  @override
  Future<EngineStatus> getEngineStatus() async => const EngineStatus(
    status: 'ready',
    engine: 'dummy',
    dummyStrategy: 'cycle',
    availableDirections: NavigationDirection.values,
    frameEndpoint: '/api/v1/navigate/frame',
    jsonEndpoint: '/api/v1/navigate',
  );

  @override
  Future<NavigationResponse> requestDirection({
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    final dir = NavigationDirection.values[_idx % 4];
    _idx += 1;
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
      timestamp: DateTime.utc(2026, 12, 21),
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
    return requestDirection(
      location: location,
      voiceCommand: voiceCommand,
      sessionId: sessionId,
    );
  }
}

Widget _buildTestApp(
  NavigationController controller, {
  double textScale = 1.0,
}) {
  return ChangeNotifierProvider<NavigationController>.value(
    value: controller,
    child: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: const NavAstraApp(),
    ),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('DirectionBanner immediately displays safety STOP over FORWARD', (
    tester,
  ) async {
    final response = NavigationResponse(
      direction: NavigationDirection.forward,
      instruction: 'Continue straight.',
      confidence: 0.95,
      obstacles: [
        DetectedObstacle(
          label: 'stale_obstacle',
          confidence: 0.9,
          distanceM: 4.0,
        ),
      ],
      engine: 'real',
      modelVersion: 'test',
      frameReceived: true,
      perceptionVerified: true,
      timestamp: DateTime.utc(2026, 12, 30),
    );
    const decision = SafetyDecision(
      effectiveDirection: NavigationDirection.stop,
      isSafeToProceed: false,
      isOverridden: true,
      warningCode: SafetyWarningCode.criticalObstacle,
      reason: 'Safety hold: obstacle detected. Please stop.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DirectionBanner(
            response: response,
            isLoading: false,
            safetyDecision: decision,
          ),
        ),
      ),
    );

    expect(find.text('STOP'), findsOneWidget);
    expect(
      find.text('Safety hold: obstacle detected. Please stop.'),
      findsOneWidget,
    );
    expect(find.text('FORWARD'), findsNothing);
    expect(find.text('stale_obstacle'), findsNothing);
    expect(find.textContaining('Confidence:'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'DirectionBanner shows STOP when response is missing and safety blocks',
    (tester) async {
      const decision = SafetyDecision(
        effectiveDirection: NavigationDirection.stop,
        isSafeToProceed: false,
        isOverridden: true,
        warningCode: SafetyWarningCode.backendOffline,
        reason: 'Safety hold: backend perception is offline. Please stop.',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DirectionBanner(
              response: null,
              isLoading: false,
              safetyDecision: decision,
            ),
          ),
        ),
      );

      expect(find.text('STOP'), findsOneWidget);
      expect(
        find.textContaining('backend perception is offline'),
        findsOneWidget,
      );
      expect(find.text('READY'), findsNothing);
      expect(find.text('CONNECTING...'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('Home screen renders cleanly at 2x font scale without overflow', (
    tester,
  ) async {
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller, textScale: 2.0));
    await tester.pumpAndSettle();

    expect(find.text('NavAstra'), findsOneWidget);
    expect(find.text('Backend Connected'), findsOneWidget);
    expect(find.text('Start Navigation'), findsOneWidget);
    expect(find.text('Server Settings'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Navigation screen cycles FORWARD -> LEFT -> RIGHT -> STOP', (
    tester,
  ) async {
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: FakeSttAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();
    expect(find.text('READY'), findsOneWidget);

    await tester.ensureVisible(find.text('Get Next Direction'));
    await tester.tap(find.text('Get Next Direction'));
    await tester.pumpAndSettle();
    expect(find.text('STOP'), findsOneWidget);
    expect(find.text('FORWARD'), findsNothing);
  });

  testWidgets('Settings screen validates URL and applies presets', (
    tester,
  ) async {
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Server Settings'));
    await tester.tap(find.text('Server Settings'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField), 'bad-url');
    await tester.ensureVisible(find.text('Save & Test Connection'));
    await tester.tap(find.text('Save & Test Connection'));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a full URL such as http://10.0.2.2:8000.'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.text('Localhost (127.0.0.1:8000)'));
    await tester.tap(find.text('Localhost (127.0.0.1:8000)'));
    await tester.ensureVisible(find.text('Save & Test Connection'));
    await tester.tap(find.text('Save & Test Connection'));
    await tester.pumpAndSettle();

    expect(controller.baseUrl, 'http://127.0.0.1:8000');
  });

  testWidgets(
    'Settings switches to Telugu and Navigation shows Repeat + Telugu text',
    (tester) async {
      final adapter = FakeTtsAdapter(availableLocales: {'en-IN', 'te-IN'});
      final controller = NavigationController(
        repository: _StubRepository(),
        settingsService: SettingsService(),
        hapticService: const _NoopHaptics(),
        ttsService: TtsService(adapter: adapter),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_buildTestApp(controller));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Server Settings'));
      await tester.tap(find.text('Server Settings'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('తెలుగు (Telugu)'));
      await tester.tap(find.text('తెలుగు (Telugu)'));
      await tester.pumpAndSettle();
      expect(controller.appLanguage, AppLanguage.telugu);

      await tester.ensureVisible(find.text('Test Voice'));
      await tester.tap(find.text('Test Voice'));
      await tester.pumpAndSettle();
      expect(adapter.spokenTexts.last, contains('నవ్‌అస్త్ర'));

      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Get Next Direction'));
      await tester.tap(find.text('Get Next Direction'));
      await tester.pumpAndSettle();
      expect(find.text('STOP'), findsOneWidget);
      expect(find.text('Repeat Voice Instruction'), findsOneWidget);
    },
  );

  testWidgets(
    'Voice command on Home navigates to Live Guidance and stops on command',
    (tester) async {
      final sttAdapter = FakeSttAdapter();
      final controller = NavigationController(
        repository: _StubRepository(),
        settingsService: SettingsService(),
        hapticService: const _NoopHaptics(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: sttAdapter),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_buildTestApp(controller));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Voice Command (EN)'));
      await tester.tap(find.text('Voice Command (EN)'));
      await tester.pumpAndSettle();
      expect(find.text('Listening... Tap to Stop'), findsOneWidget);

      sttAdapter.emitResult('start navigation', isFinal: true);
      await tester.pumpAndSettle();

      expect(find.text('Live Guidance'), findsOneWidget);
      expect(find.text('Stop Guidance'), findsOneWidget);
      expect(find.text('STOP'), findsOneWidget);

      await controller.handleRecognizedCommand('stop');
      await tester.pumpAndSettle();
      expect(find.text('Start Auto Guidance'), findsOneWidget);

      // Regression: saying "start navigation" while already on Live Guidance
      // must consume openGuidance so pressing Back stays on Home.
      await controller.handleRecognizedCommand('start navigation');
      await tester.pumpAndSettle();
      expect(controller.pendingVoiceAction, isNull);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('NavAstra Assistant'), findsOneWidget);
    },
  );

  testWidgets('Navigation screen shows camera preview when camera is ready', (
    tester,
  ) async {
    final readyController = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: FakeSttAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    await readyController.initialize();
    addTearDown(readyController.dispose);

    await tester.pumpWidget(_buildTestApp(readyController));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();
    expect(find.text('Camera Ready (rear lens)'), findsOneWidget);

    await tester.ensureVisible(find.text('Get Next Direction'));
    await tester.tap(find.text('Get Next Direction'));
    await tester.pumpAndSettle();
    expect(find.text('STOP'), findsOneWidget);
    expect(find.text('6 B'), findsOneWidget);
  });

  testWidgets(
    'Navigation screen shows fallback when camera permission is permanently denied',
    (tester) async {
      final deniedController = NavigationController(
        repository: _StubRepository(),
        settingsService: SettingsService(),
        hapticService: const _NoopHaptics(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        permissionService: PermissionService(
          adapter: FakePermissionAdapter(
            status: PermissionStatus.permanentlyDenied,
          ),
        ),
      );
      await deniedController.initialize();
      addTearDown(deniedController.dispose);

      await tester.pumpWidget(_buildTestApp(deniedController));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();
      expect(find.text('Camera Unavailable (Fallback Active)'), findsOneWidget);
      // Both Camera and Location cards offer Open App Settings when permanently denied.
      expect(find.text('Open App Settings'), findsNWidgets(2));
    },
  );

  testWidgets('inactive lifecycle keeps guidance running; paused stops it', (
    tester,
  ) async {
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: FakeSttAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start Auto Guidance'));
    await tester.tap(find.text('Start Auto Guidance'));
    await tester.pumpAndSettle();
    expect(controller.isNavigating, isTrue);

    // Permission dialogs / transient overlays emit inactive -> must keep running.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(controller.isNavigating, isTrue);

    // Leaving the app transitions inactive -> hidden -> paused in Flutter.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pumpAndSettle();
    expect(controller.isNavigating, isFalse);
    expect(controller.cameraReady, isFalse);
  });

  testWidgets('Navigation screen renders GPS & OpenStreetMap walking card', (
    tester,
  ) async {
    final locAdapter = FakeLocationAdapter(
      initialLocation: LocationData(latitude: 17.7341, longitude: 83.3211),
    );
    addTearDown(locAdapter.dispose);
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: FakeTtsAdapter()),
      sttService: SttService(adapter: FakeSttAdapter()),
      cameraService: CameraService(adapter: FakeCameraAdapter()),
      locationService: LocationService(adapter: locAdapter),
      permissionService: PermissionService(adapter: FakePermissionAdapter()),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();

    expect(find.text('GPS & Walking Route (OpenStreetMap)'), findsOneWidget);
    expect(find.text('Where Am I?'), findsOneWidget);
    expect(find.text('Find Walking Route'), findsOneWidget);
    expect(find.textContaining('17.7341, 83.3211'), findsWidgets);
  });

  testWidgets(
    'Settings toggles TalkBack-quiet mode and disables banner liveRegion',
    (tester) async {
      final locAdapter = FakeLocationAdapter();
      addTearDown(locAdapter.dispose);
      final controller = NavigationController(
        repository: _StubRepository(),
        settingsService: SettingsService(),
        hapticService: const _NoopHaptics(),
        ttsService: TtsService(adapter: FakeTtsAdapter()),
        sttService: SttService(adapter: FakeSttAdapter()),
        cameraService: CameraService(adapter: FakeCameraAdapter()),
        locationService: LocationService(adapter: locAdapter),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(_buildTestApp(controller));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Server Settings'));
      await tester.tap(find.text('Server Settings'));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('TalkBack-quiet mode'));
      await tester.tap(find.text('TalkBack-quiet mode'));
      await tester.pumpAndSettle();
      expect(controller.talkBackQuietMode, isTrue);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start Navigation'));
      await tester.pumpAndSettle();

      final bannerSemantics = tester.widget<Semantics>(
        find.byWidgetPredicate(
          (w) =>
              w is Semantics &&
              (w.properties.label?.startsWith('Ready to navigate.') ?? false),
        ),
      );
      expect(bannerSemantics.properties.liveRegion, isFalse);
    },
  );
}
