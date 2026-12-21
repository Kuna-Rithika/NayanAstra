import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/app.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/data/services/haptic_service.dart';
import 'package:navastra_app/data/services/settings_service.dart';
import 'package:navastra_app/data/services/tts_service.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';
import 'package:navastra_app/domain/repositories/navigation_repository.dart';
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tts_and_haptics_test.dart';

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
  }) {
    throw UnimplementedError();
  }
}

Widget _buildTestApp(NavigationController controller, {double textScale = 1.0}) {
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

  testWidgets('Home screen renders cleanly at 2x font scale without overflow',
      (tester) async {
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

  testWidgets('Navigation screen cycles FORWARD -> LEFT -> RIGHT -> STOP',
      (tester) async {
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

    await tester.tap(find.text('Start Navigation'));
    await tester.pumpAndSettle();
    expect(find.text('READY'), findsOneWidget);

    for (final expected in ['FORWARD', 'LEFT', 'RIGHT', 'STOP']) {
      await tester.ensureVisible(find.text('Get Next Direction'));
      await tester.tap(find.text('Get Next Direction'));
      await tester.pumpAndSettle();
      expect(find.text(expected), findsOneWidget);
    }
    expect(find.text('simulated_obstacle • 1.2 m'), findsOneWidget);
  });

  testWidgets('Settings screen validates URL and applies presets',
      (tester) async {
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

  testWidgets('Settings switches to Telugu and Navigation shows Repeat + Telugu text',
      (tester) async {
    final adapter = FakeTtsAdapter(availableLocales: {'en-IN', 'te-IN'});
    final controller = NavigationController(
      repository: _StubRepository(),
      settingsService: SettingsService(),
      hapticService: const _NoopHaptics(),
      ttsService: TtsService(adapter: adapter),
    );
    await controller.initialize();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_buildTestApp(controller));
    await tester.pumpAndSettle();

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

    expect(find.textContaining('ముందుకు'), findsOneWidget);
    expect(find.text('Repeat Voice Instruction'), findsOneWidget);
  });
}
