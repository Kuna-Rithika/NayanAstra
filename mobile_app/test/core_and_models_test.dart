import 'package:flutter_test/flutter_test.dart';
import 'package:navastra_app/core/config/app_config.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/navigation_response.dart';

void main() {
  group('AppConfig URL helpers', () {
    test('normalizeBaseUrl trims spaces and trailing slashes', () {
      expect(
        AppConfig.normalizeBaseUrl('  http://10.0.2.2:8000///  '),
        'http://10.0.2.2:8000',
      );
    });

    test('validateBaseUrl accepts valid http and https URLs', () {
      expect(AppConfig.validateBaseUrl('http://10.0.2.2:8000'), isNull);
      expect(AppConfig.validateBaseUrl('https://api.navastra.example'), isNull);
      expect(AppConfig.validateBaseUrl('http://192.168.1.20:8000/'), isNull);
    });

    test('validateBaseUrl rejects invalid URLs with clear messages', () {
      expect(AppConfig.validateBaseUrl(''), isNotNull);
      expect(AppConfig.validateBaseUrl('10.0.2.2:8000'), isNotNull);
      expect(AppConfig.validateBaseUrl('ftp://10.0.2.2:8000'), isNotNull);
      expect(AppConfig.validateBaseUrl('http://10.0.2.2:8000?foo=bar'), isNotNull);
      expect(AppConfig.validateBaseUrl('http://10.0.2.2:8000#hash'), isNotNull);
      expect(AppConfig.validateBaseUrl('http://bad url:8000'), isNotNull);
      expect(AppConfig.validateBaseUrl('http://10.0.2.2:99999'), isNotNull);
      expect(
        AppConfig.validateBaseUrl('http://10.0.2.2:8000/api/v1'),
        isNotNull,
      );
    });
  });

  group('NavigationDirection', () {
    test('parses all four valid directions case-insensitively', () {
      expect(
        NavigationDirection.fromApiValue('FORWARD'),
        NavigationDirection.forward,
      );
      expect(
        NavigationDirection.fromApiValue('left'),
        NavigationDirection.left,
      );
      expect(
        NavigationDirection.fromApiValue(' Right '),
        NavigationDirection.right,
      );
      expect(
        NavigationDirection.fromApiValue('STOP'),
        NavigationDirection.stop,
      );
    });

    test('throws FormatException for unknown direction instead of guessing', () {
      expect(
        () => NavigationDirection.fromApiValue('UP'),
        throwsFormatException,
      );
    });
  });

  group('LocationData', () {
    test('serializes valid fields and omits nulls', () {
      final location = LocationData(latitude: 17.385, longitude: 78.4867);
      expect(location.toJson(), {
        'latitude': 17.385,
        'longitude': 78.4867,
      });
    });

    test('enforces latitude and longitude pairing and bounds', () {
      expect(() => LocationData(latitude: 17.38), throwsArgumentError);
      expect(() => LocationData(longitude: 78.48), throwsArgumentError);
      expect(
        () => LocationData(latitude: 95, longitude: 78.48),
        throwsArgumentError,
      );
      expect(
        () => LocationData(latitude: 17.38, longitude: -181),
        throwsArgumentError,
      );
      expect(() => LocationData(heading: 361), throwsArgumentError);
      expect(() => LocationData(speedMps: -0.5), throwsArgumentError);
      expect(
        () => LocationData(latitude: double.nan, longitude: 78.48),
        throwsArgumentError,
      );
      expect(
        () => LocationData(latitude: 17.38, longitude: double.infinity),
        throwsArgumentError,
      );
      expect(() => LocationData(heading: double.nan), throwsArgumentError);
      expect(() => LocationData(speedMps: double.infinity), throwsArgumentError);
    });
  });

  group('API Response Models', () {
    test('NavigationResponse parses STOP with obstacles and frame info', () {
      final response = NavigationResponse.fromJson({
        'direction': 'STOP',
        'instruction': 'Stop. Obstacle detected ahead.',
        'confidence': 0.85,
        'obstacles': [
          {
            'label': 'simulated_obstacle',
            'confidence': 0.9,
            'distance_m': 1.2,
            'position': 'center',
          },
        ],
        'distance_m': 1.2,
        'engine': 'dummy',
        'model_version': 'dummy-v1',
        'frame_received': true,
        'perception_verified': false,
        'frame_info': {
          'filename': 'frame.jpg',
          'content_type': 'image/jpeg',
          'size_bytes': 1024,
        },
        'timestamp': '2026-12-21T09:30:00Z',
      });

      expect(response.direction, NavigationDirection.stop);
      expect(response.obstacles, hasLength(1));
      expect(response.obstacles.first.label, 'simulated_obstacle');
      expect(response.distanceM, 1.2);
      expect(response.frameReceived, isTrue);
      expect(response.frameInfo?.filename, 'frame.jpg');
    });

    test('NavigationResponse rejects missing required fields and bad timestamps', () {
      expect(
        () => NavigationResponse.fromJson({'direction': 'FORWARD'}),
        throwsFormatException,
      );
      expect(
        () => NavigationResponse.fromJson({
          'direction': 'FORWARD',
          'instruction': 'Go',
          'confidence': 0.9,
          'obstacles': [],
          'engine': 'dummy',
          'model_version': 'v1',
          'frame_received': false,
          'timestamp': 'not-a-date',
        }),
        throwsFormatException,
      );
    });

    test('HealthStatus and EngineStatus parse valid payloads', () {
      final health = HealthStatus.fromJson({
        'status': 'ok',
        'app': 'NavAstra Backend',
        'version': '0.1.0',
        'engine': 'dummy',
      });
      expect(health.isHealthy, isTrue);

      final status = EngineStatus.fromJson({
        'status': 'ready',
        'engine': 'dummy',
        'dummy_strategy': 'cycle',
        'available_directions': ['FORWARD', 'LEFT', 'RIGHT', 'STOP'],
        'frame_endpoint': '/api/v1/navigate/frame',
        'json_endpoint': '/api/v1/navigate',
      });
      expect(status.availableDirections, hasLength(4));
      expect(status.dummyStrategy, 'cycle');
    });
  });
}
