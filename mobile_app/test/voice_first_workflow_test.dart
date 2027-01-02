import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/constants/destination_parser.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/core/constants/voice_command.dart';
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
import 'package:navastra_app/presentation/controllers/navigation_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'camera_service_test.dart';
import 'location_and_osm_test.dart';
import 'tts_and_haptics_test.dart';
import 'voice_command_and_stt_test.dart';

class _QuietHaptics extends HapticService {
  final List<NavigationDirection> played = [];

  @override
  Future<void> playForDirection(NavigationDirection direction) async {
    played.add(direction);
  }

  @override
  Future<void> playAlert() async {}
}

class _StubRepo implements NavigationRepository {
  NavigationDirection nextDirection = NavigationDirection.forward;
  double confidence = 0.90;
  double? distanceM;
  int frameCalls = 0;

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
  }) async =>
      NavigationResponse(
        direction: nextDirection,
        instruction: nextDirection.spokenFallback,
        confidence: confidence,
        obstacles: const [],
        distanceM: distanceM,
        engine: 'dummy',
        modelVersion: 'dummy-v1',
        frameReceived: false,
        timestamp: DateTime.utc(2026, 12, 23),
      );

  @override
  Future<NavigationResponse> requestDirectionFromFrame({
    required Uint8List imageBytes,
    required String filename,
    LocationData? location,
    String? voiceCommand,
    String? sessionId,
  }) async {
    frameCalls += 1;
    return NavigationResponse(
      direction: nextDirection,
      instruction: nextDirection.spokenFallback,
      confidence: confidence,
      obstacles: nextDirection == NavigationDirection.stop
          ? [
              DetectedObstacle(
                label: 'obstacle',
                confidence: 0.9,
                distanceM: distanceM ?? 1.2,
                position: 'center',
              ),
            ]
          : const [],
      distanceM: distanceM,
      engine: 'dummy',
      modelVersion: 'dummy-v1',
      frameReceived: true,
      timestamp: DateTime.utc(2026, 12, 23),
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('DestinationParser (EN + TE)', () {
    test('extracts natural-language destinations and aliases', () {
      expect(
        DestinationParser.extractDestination(
          'I want to go to Kommadi Bus Stand.',
        )?.query,
        'Kommadi Bus Stand',
      );
      final nearest = DestinationParser.extractDestination(
        'Take me to the nearest hospital',
      );
      expect(nearest?.query, 'Hospital');
      expect(nearest?.isNearest, isTrue);

      expect(
        DestinationParser.extractDestination('I want to go home')?.savedAlias,
        'home',
      );
      expect(
        DestinationParser.extractDestination('Navigate me to my college')
            ?.savedAlias,
        'college',
      );
      expect(
        DestinationParser.extractDestination(
          'నన్ను కొమ్మాడి బస్ స్టాండ్‌కు తీసుకెళ్ళు',
        )?.query,
        contains('కొమ్మాడి బస్ స్టాండ్'),
      );
      expect(DestinationParser.extractDestination('um please'), isNull);
      expect(DestinationParser.extractDestination('stop'), isNull);
    });

    test('parses confirmations and numeric disambiguation choices', () {
      expect(DestinationParser.parseConfirmation('yes please'), isTrue);
      expect(DestinationParser.parseConfirmation('అవును'), isTrue);
      expect(DestinationParser.parseConfirmation('no cancel'), isFalse);
      expect(DestinationParser.parseConfirmation('కాదు'), isFalse);
      expect(DestinationParser.parseConfirmation('maybe later'), isNull);

      expect(DestinationParser.parseSelectionIndex('one', 3), 0);
      expect(DestinationParser.parseSelectionIndex('second option', 3), 1);
      expect(DestinationParser.parseSelectionIndex('మూడు', 3), 2);
      expect(DestinationParser.parseSelectionIndex('five', 3), isNull);
    });
  });

  group('VoiceCommand new navigation commands', () {
    test('parses pause, resume, distance, and change destination', () {
      expect(VoiceCommand.parse('pause navigation'), VoiceCommand.pauseNavigation);
      expect(VoiceCommand.parse('resume guidance'), VoiceCommand.resumeNavigation);
      expect(
        VoiceCommand.parse('how far is my destination'),
        VoiceCommand.distanceToDestination,
      );
      expect(
        VoiceCommand.parse('change destination'),
        VoiceCommand.changeDestination,
      );
      expect(VoiceCommand.parse('విరామం'), VoiceCommand.pauseNavigation);
      expect(VoiceCommand.parse('కొనసాగించు'), VoiceCommand.resumeNavigation);
    });
  });

  group('NavigationSafetyLayer & GuidanceComposer', () {
    test('forces STOP on offline, stale perception, critical obstacle, and low confidence',
        () {
      const layer = NavigationSafetyLayer();
      final now = DateTime.utc(2026, 12, 23, 12, 0, 10);
      final forwardResp = NavigationResponse(
        direction: NavigationDirection.forward,
        instruction: 'Go forward.',
        confidence: 0.9,
        obstacles: const [],
        engine: 'real',
        modelVersion: 'v1',
        frameReceived: true,
        perceptionVerified: true,
        timestamp: now,
      );

      final offline = layer.evaluate(
        proposedResponse: forwardResp,
        backendConnected: false,
        now: now,
        lastPerceptionAt: now,
      );
      expect(offline.effectiveDirection, NavigationDirection.stop);
      expect(offline.isOverridden, isTrue);
      expect(offline.warningCode, SafetyWarningCode.backendOffline);

      final stale = layer.evaluate(
        proposedResponse: forwardResp,
        backendConnected: true,
        now: now,
        lastPerceptionAt: now.subtract(const Duration(seconds: 9)),
      );
      expect(stale.effectiveDirection, NavigationDirection.stop);
      expect(stale.warningCode, SafetyWarningCode.perceptionStale);

      final obstacleResp = NavigationResponse(
        direction: NavigationDirection.forward,
        instruction: 'Go forward.',
        confidence: 0.95,
        obstacles: const [
          DetectedObstacle(label: 'pole', confidence: 0.9, distanceM: 1.1),
        ],
        distanceM: 1.1,
        engine: 'real',
        modelVersion: 'v1',
        frameReceived: true,
        perceptionVerified: true,
        timestamp: now,
      );
      final blocked = layer.evaluate(
        proposedResponse: obstacleResp,
        backendConnected: true,
        now: now,
        lastPerceptionAt: now,
      );
      expect(blocked.effectiveDirection, NavigationDirection.stop);
      expect(blocked.isOverridden, isTrue);
      expect(blocked.reason, contains('1.1 metres'));

      final uncertainResp = NavigationResponse(
        direction: NavigationDirection.left,
        instruction: 'Turn left.',
        confidence: 0.35,
        obstacles: const [],
        engine: 'real',
        modelVersion: 'v1',
        frameReceived: true,
        perceptionVerified: true,
        timestamp: now,
      );
      final lowConf = layer.evaluate(
        proposedResponse: uncertainResp,
        backendConnected: true,
        now: now,
        lastPerceptionAt: now,
      );
      expect(lowConf.effectiveDirection, NavigationDirection.stop);
      expect(lowConf.warningCode, SafetyWarningCode.lowConfidence);
    });

    test('WalkingRoute detects deviation and arrival from GeoJSON polyline', () {
      final route = WalkingRoute(
        destination: const DestinationPlace(
          displayName: 'Kommadi Bus Stand',
          shortName: 'Kommadi Bus Stand',
          latitude: 17.8200,
          longitude: 83.3400,
        ),
        distanceM: 500,
        durationS: 360,
        steps: const [],
        fetchedAt: DateTime.utc(2026, 12, 23),
        waypoints: const [
          RoutePoint(latitude: 17.8160, longitude: 83.3400),
          RoutePoint(latitude: 17.8200, longitude: 83.3400),
        ],
      );

      expect(route.hasDeviated(17.8180, 83.3400), isFalse);
      expect(route.hasDeviated(17.8180, 83.3410), isTrue); // ~106m east
      expect(route.hasArrived(17.81995, 83.3400), isTrue); // ~5.5m away

      final msg = GuidanceComposer.composeSpokenGuidance(
        safety: const SafetyDecision(
          effectiveDirection: NavigationDirection.stop,
          isSafeToProceed: false,
          isOverridden: false,
          warningCode: SafetyWarningCode.none,
        ),
        language: AppLanguage.english,
        route: route,
        arrived: true,
      );
      expect(msg, 'You have reached Kommadi Bus Stand.');
    });
  });

  group('End-to-end voice-first autonomous flow', () {
    test('greets -> listens -> confirms Kommadi Bus Stand -> starts sensors -> arrives',
        () async {
      final ttsAdapter = FakeTtsAdapter();
      final sttAdapter = FakeSttAdapter();
      final camAdapter = FakeCameraAdapter();
      final locAdapter = FakeLocationAdapter(
        initialLocation: LocationData(
          latitude: 17.8160,
          longitude: 83.3400,
          accuracyM: 8.0,
        ),
      );
      addTearDown(locAdapter.dispose);
      final repo = _StubRepo();
      final haptics = _QuietHaptics();

      final osmClient = MockClient((request) async {
        if (request.url.path == '/search') {
          return http.Response(
            jsonEncode([
              {
                'name': 'Kommadi Bus Stand',
                'display_name': 'Kommadi Bus Stand, Visakhapatnam',
                'lat': '17.8200',
                'lon': '83.3400',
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
                'distance': 445.0,
                'duration': 360.0,
                'geometry': {
                  'type': 'LineString',
                  'coordinates': [
                    [83.3400, 17.8160],
                    [83.3400, 17.8200],
                  ],
                },
                'legs': [
                  {
                    'steps': [
                      {
                        'distance': 445.0,
                        'duration': 360.0,
                        'name': 'NH16 Service Road',
                        'maneuver': {
                          'type': 'depart',
                          'modifier': 'north',
                          'location': [83.3400, 17.8160],
                        },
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
        hapticService: haptics,
        ttsService: TtsService(adapter: ttsAdapter),
        sttService: SttService(adapter: sttAdapter),
        cameraService: CameraService(adapter: camAdapter),
        locationService: LocationService(adapter: locAdapter),
        osmService: OsmNavigationService(
          httpClient: osmClient,
          delay: (_) async {},
        ),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
        delay: (_) async {},
        echoTailDelay: Duration.zero,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      // 1-2. App greets & opens mic automatically.
      await controller.startVoiceAssistantFlow();
      expect(
        ttsAdapter.spokenTexts.first,
        'Welcome to NavAstra. Where would you like to go?',
      );
      expect(
        controller.voiceSessionState,
        VoiceSessionState.listeningForDestination,
      );
      expect(controller.isListening, isTrue);

      // 3-5. User speaks destination -> single match confirmed verbally.
      await controller.handleRecognizedCommand(
        'I want to go to Kommadi Bus Stand.',
      );
      expect(
        controller.voiceSessionState,
        VoiceSessionState.confirmingDestination,
      );
      expect(
        controller.pendingDestination?.shortName,
        'Kommadi Bus Stand',
      );
      expect(
        ttsAdapter.spokenTexts.last,
        contains('Did you say Kommadi Bus Stand'),
      );

      // 6-13. User confirms "yes" -> GPS, route, camera, backend frame upload start!
      await controller.handleRecognizedCommand('yes');
      expect(controller.isNavigating, isTrue);
      expect(controller.cameraReady, isTrue);
      expect(controller.locationReady, isTrue);
      expect(repo.frameCalls, greaterThanOrEqualTo(1));
      expect(controller.activeRoute?.destination.shortName, 'Kommadi Bus Stand');
      expect(controller.activeRoute?.waypoints, hasLength(2));

      // Pause & resume commands work during navigation.
      await controller.handleRecognizedCommand('pause navigation');
      expect(controller.voiceSessionState, VoiceSessionState.paused);
      expect(controller.isNavigating, isFalse);

      await controller.handleRecognizedCommand('resume navigation');
      expect(controller.voiceSessionState, VoiceSessionState.navigating);
      expect(controller.isNavigating, isTrue);

      // Distance query speaks remaining approximate metres.
      await controller.handleRecognizedCommand('how far is my destination');
      expect(ttsAdapter.spokenTexts.last, contains('Kommadi Bus Stand'));

      // 15. User reaches destination -> arrival announced & guidance stops cleanly!
      locAdapter.emitLocation(
        LocationData(latitude: 17.81996, longitude: 83.3400, accuracyM: 5.0),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.voiceSessionState, VoiceSessionState.arrived);
      expect(controller.isNavigating, isFalse);
      expect(
        ttsAdapter.spokenTexts.last,
        'You have reached Kommadi Bus Stand.',
      );
    });

    test('asks user to pick verbally when multiple destinations match', () async {
      final ttsAdapter = FakeTtsAdapter();
      final osmClient = MockClient((request) async {
        return http.Response(
          jsonEncode([
            {
              'name': 'City Hospital North',
              'display_name': 'City Hospital North, MVP',
              'lat': '17.73',
              'lon': '83.32',
            },
            {
              'name': 'City Hospital South',
              'display_name': 'City Hospital South, RK Beach',
              'lat': '17.71',
              'lon': '83.31',
            },
          ]),
          200,
        );
      });
      final controller = NavigationController(
        repository: _StubRepo(),
        settingsService: SettingsService(),
        hapticService: _QuietHaptics(),
        ttsService: TtsService(adapter: ttsAdapter),
        sttService: SttService(adapter: FakeSttAdapter()),
        osmService: OsmNavigationService(
          httpClient: osmClient,
          delay: (_) async {},
        ),
        permissionService: PermissionService(adapter: FakePermissionAdapter()),
        delay: (_) async {},
        echoTailDelay: Duration.zero,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await controller.startVoiceAssistantFlow();
      await controller.handleRecognizedCommand('Take me to City Hospital');
      expect(
        controller.voiceSessionState,
        VoiceSessionState.disambiguatingDestination,
      );
      expect(controller.disambiguationChoices, hasLength(2));
      expect(ttsAdapter.spokenTexts.last, contains('1 for City Hospital North'));
      expect(ttsAdapter.spokenTexts.last, contains('2 for City Hospital South'));

      await controller.handleRecognizedCommand('two');
      expect(
        controller.voiceSessionState,
        VoiceSessionState.confirmingDestination,
      );
      expect(controller.pendingDestination?.shortName, 'City Hospital South');
    });
  });
}
