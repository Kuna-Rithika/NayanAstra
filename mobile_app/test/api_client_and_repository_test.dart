import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navastra_app/core/constants/navigation_direction.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/repositories/navigation_repository_impl.dart';
import 'package:navastra_app/data/services/api_client.dart';
import 'package:navastra_app/domain/models/location_data.dart';

void main() {
  test('checkHealth and getEngineStatus call exact Day 1 endpoints', () async {
    final requestedPaths = <String>[];
    final mockClient = MockClient((request) async {
      requestedPaths.add('${request.method} ${request.url.path}');
      if (request.url.path == '/health') {
        return http.Response(
          jsonEncode({
            'status': 'ok',
            'app': 'NavAstra Backend',
            'version': '0.1.0',
            'engine': 'dummy',
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'status': 'ready',
          'engine': 'dummy',
          'dummy_strategy': 'cycle',
          'available_directions': ['FORWARD', 'LEFT', 'RIGHT', 'STOP'],
          'frame_endpoint': '/api/v1/navigate/frame',
          'json_endpoint': '/api/v1/navigate',
        }),
        200,
      );
    });

    final repo = NavigationRepositoryImpl(
      apiClient: ApiClient(httpClient: mockClient),
      baseUrlProvider: () => 'http://10.0.2.2:8000/',
    );

    final health = await repo.checkHealth();
    final status = await repo.getEngineStatus();

    expect(health.isHealthy, isTrue);
    expect(status.engine, 'dummy');
    expect(requestedPaths, ['GET /health', 'GET /api/v1/status']);
  });

  test('requestDirection posts JSON payload and parses response', () async {
    Map<String, dynamic>? capturedBody;
    final mockClient = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.toString(), 'http://10.0.2.2:8000/api/v1/navigate');
      capturedBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({
          'direction': 'LEFT',
          'instruction': 'Please turn left.',
          'confidence': 0.85,
          'obstacles': [],
          'engine': 'dummy',
          'model_version': 'dummy-v1',
          'frame_received': false,
          'perception_verified': false,
          'timestamp': '2026-12-21T09:30:00Z',
        }),
        200,
      );
    });

    final repo = NavigationRepositoryImpl(
      apiClient: ApiClient(httpClient: mockClient),
      baseUrlProvider: () => 'http://10.0.2.2:8000',
    );

    final result = await repo.requestDirection(
      location: LocationData(latitude: 17.385, longitude: 78.4867),
      voiceCommand: 'start navigation',
      sessionId: 'sess-1',
    );

    expect(result.direction, NavigationDirection.left);
    expect(capturedBody?['session_id'], 'sess-1');
    expect(capturedBody?['voice_command'], 'start navigation');
    expect(capturedBody?['location'], {
      'latitude': 17.385,
      'longitude': 78.4867,
    });
  });

  test('requestDirectionFromFrame sends multipart request cleanly', () async {
    final mockClient = MockClient((request) async {
      expect(request.method, 'POST');
      expect(request.url.path, '/api/v1/navigate/frame');
      expect(request.headers['content-type'], contains('multipart/form-data'));
      return http.Response(
        jsonEncode({
          'direction': 'FORWARD',
          'instruction': 'Path appears clear.',
          'confidence': 0.85,
          'obstacles': [],
          'engine': 'dummy',
          'model_version': 'dummy-v1',
          'frame_received': true,
          'perception_verified': false,
          'frame_info': {
            'filename': 'frame.jpg',
            'content_type': 'application/octet-stream',
            'size_bytes': 4,
          },
          'timestamp': '2026-12-21T09:30:00Z',
        }),
        200,
      );
    });

    final repo = NavigationRepositoryImpl(
      apiClient: ApiClient(httpClient: mockClient),
      baseUrlProvider: () => 'http://10.0.2.2:8000',
    );

    final result = await repo.requestDirectionFromFrame(
      imageBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      filename: 'frame.jpg',
      sessionId: 'cam-1',
    );

    expect(result.frameReceived, isTrue);
    expect(result.direction, NavigationDirection.forward);
  });

  test('repository throws AppException when base URL is invalid', () async {
    final repo = NavigationRepositoryImpl(
      apiClient: ApiClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      ),
      baseUrlProvider: () => 'not-a-valid-url',
    );
    await expectLater(
      repo.checkHealth,
      throwsA(isA<AppException>()),
    );
  });

  test('ApiClient extracts FastAPI string and list error details', () async {
    final client400 = ApiClient(
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({'detail': 'Unsupported image type'}),
            400,
          )),
    );
    await expectLater(
      () => client400.postJson(Uri.parse('http://x/api'), {}),
      throwsA(
        isA<AppException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e.message, 'message', 'Unsupported image type'),
      ),
    );

    final client422 = ApiClient(
      httpClient: MockClient((_) async => http.Response(
            jsonEncode({
              'detail': [
                {'msg': 'Field required'},
              ],
            }),
            422,
          )),
    );
    await expectLater(
      () => client422.postJson(Uri.parse('http://x/api'), {}),
      throwsA(
        isA<AppException>()
            .having((e) => e.statusCode, 'statusCode', 422)
            .having((e) => e.message, 'message', 'Field required'),
      ),
    );
  });

  test('ApiClient maps network failures and timeouts to AppException', () async {
    final offlineClient = ApiClient(
      httpClient: MockClient((_) async => throw http.ClientException('offline')),
    );
    await expectLater(
      () => offlineClient.getJson(Uri.parse('http://10.0.2.2:8000/health')),
      throwsA(
        isA<AppException>().having((e) => e.isNetworkError, 'isNetworkError', true),
      ),
    );

    final slowClient = ApiClient(
      timeout: const Duration(milliseconds: 20),
      httpClient: MockClient((_) async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
        return http.Response('{}', 200);
      }),
    );
    await expectLater(
      () => slowClient.getJson(Uri.parse('http://10.0.2.2:8000/health')),
      throwsA(
        isA<AppException>().having((e) => e.isNetworkError, 'isNetworkError', true),
      ),
    );
  });

  test('ApiClient times out stalled multipart response body stream', () async {
    final stalledStreamClient = _StalledStreamHttpClient();
    final client = ApiClient(
      httpClient: stalledStreamClient,
      timeout: const Duration(milliseconds: 25),
    );

    await expectLater(
      () => client.postMultipartFrame(
        Uri.parse('http://10.0.2.2:8000/api/v1/navigate/frame'),
        imageBytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
        filename: 'frame.jpg',
      ),
      throwsA(
        isA<AppException>().having((e) => e.isNetworkError, 'isNetworkError', true),
      ),
    );
  });
}

class _StalledStreamHttpClient extends http.BaseClient {
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final controller = StreamController<List<int>>();
    return http.StreamedResponse(controller.stream, 200);
  }
}
