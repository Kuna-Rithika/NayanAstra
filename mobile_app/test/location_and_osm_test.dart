import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:navastra_app/core/constants/app_language.dart';
import 'package:navastra_app/core/errors/app_exception.dart';
import 'package:navastra_app/data/services/location_service.dart';
import 'package:navastra_app/data/services/osm_navigation_service.dart';
import 'package:navastra_app/domain/models/location_data.dart';
import 'package:navastra_app/domain/models/walking_route.dart';

class FakeLocationAdapter implements LocationAdapter {
  FakeLocationAdapter({
    this.serviceEnabled = true,
    this.throwMissingPlugin = false,
    LocationData? initialLocation,
  }) : current = initialLocation ??
            LocationData(
              latitude: 17.3850,
              longitude: 78.4867,
              heading: 90.0,
              speedMps: 1.1,
            );

  bool serviceEnabled;
  bool throwMissingPlugin;
  int getCurrentPositionCalls = 0;
  LocationData current;
  final StreamController<LocationData> _streamController =
      StreamController<LocationData>.broadcast();

  void emitLocation(LocationData location) {
    current = location;
    _streamController.add(location);
  }

  @override
  Future<LocationData> getCurrentPosition() async {
    getCurrentPositionCalls += 1;
    if (throwMissingPlugin) {
      throw MissingPluginException('No GPS plugin');
    }
    return current;
  }

  @override
  Stream<LocationData> getPositionStream() => _streamController.stream;

  @override
  Future<bool> isServiceEnabled() async {
    if (throwMissingPlugin) {
      throw MissingPluginException('No GPS plugin');
    }
    return serviceEnabled;
  }

  Future<void> dispose() async {
    await _streamController.close();
  }
}

void main() {
  group('LocationService', () {
    test('reads current fix and streams updates cleanly', () async {
      final adapter = FakeLocationAdapter();
      addTearDown(adapter.dispose);
      final service = LocationService(adapter: adapter);

      final received = <LocationData>[];
      final started = await service.startTracking(onLocation: received.add);
      expect(started, isTrue);
      expect(service.isTracking, isTrue);
      expect(received, hasLength(1));
      expect(received.first.latitude, 17.3850);

      adapter.emitLocation(
        LocationData(latitude: 17.3860, longitude: 78.4870),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, hasLength(2));
      expect(service.lastLocation?.latitude, 17.3860);

      await service.stopTracking();
      expect(service.isTracking, isFalse);
    });

    test('handles disabled GPS service and MissingPluginException safely',
        () async {
      final offAdapter = FakeLocationAdapter(serviceEnabled: false);
      addTearDown(offAdapter.dispose);
      final offService = LocationService(adapter: offAdapter);
      expect(await offService.getCurrentLocation(), isNull);
      expect(offService.lastError, contains('turned off'));

      final missingAdapter = FakeLocationAdapter(throwMissingPlugin: true);
      addTearDown(missingAdapter.dispose);
      final missingService = LocationService(adapter: missingAdapter);
      expect(await missingService.getCurrentLocation(), isNull);
      expect(missingService.lastError, contains('unavailable'));
    });
  });

  group('OsmNavigationService (Nominatim + OSRM Foot)', () {
    test('searches destinations with User-Agent, rate limit, and caching',
        () async {
      var requests = 0;
      var delays = 0;
      var now = DateTime.utc(2026, 12, 22, 6, 0, 0);
      final mockClient = MockClient((request) async {
        requests += 1;
        expect(request.headers['user-agent'], contains('NavAstra'));
        expect(request.url.host, 'nominatim.openstreetmap.org');
        expect(request.url.path, '/search');
        return http.Response(
          jsonEncode([
            {
              'name': 'City Hospital',
              'display_name': 'City Hospital, Main Road, Visakhapatnam',
              'lat': '17.7200',
              'lon': '83.3000',
            },
          ]),
          200,
        );
      });

      final osm = OsmNavigationService(
        httpClient: mockClient,
        clock: () => now,
        delay: (_) async {
          delays += 1;
          now = now.add(const Duration(seconds: 1));
        },
      );

      final first = await osm.searchDestinations('City Hospital');
      expect(first, hasLength(1));
      expect(first.first.shortName, 'City Hospital');
      expect(first.first.latitude, 17.72);
      expect(requests, 1);

      // Cached repeat makes no second HTTP request.
      final second = await osm.searchDestinations('city hospital');
      expect(second, hasLength(1));
      expect(requests, 1);

      // Different query immediately after triggers polite rate-limit delay.
      await osm.searchDestinations('Bus Stand');
      expect(requests, 2);
      expect(delays, 1);
    });

    test('reverseGeocode shortens street address and caches rounded coords',
        () async {
      var calls = 0;
      final mockClient = MockClient((request) async {
        calls += 1;
        expect(request.url.path, '/reverse');
        return http.Response(
          jsonEncode({
            'display_name': 'MG Road, MVP Colony, Visakhapatnam, India',
            'address': {
              'road': 'MG Road',
              'suburb': 'MVP Colony',
              'city': 'Visakhapatnam',
            },
          }),
          200,
        );
      });

      final osm = OsmNavigationService(
        httpClient: mockClient,
        delay: (_) async {},
      );
      final addr1 = await osm.reverseGeocode(17.73411, 83.32111);
      final addr2 = await osm.reverseGeocode(17.73412, 83.32112);

      expect(addr1, 'MG Road, MVP Colony, Visakhapatnam');
      expect(addr2, addr1);
      expect(calls, 1);
    });

    test('fetchWalkingRoute parses turn-by-turn steps in English and Telugu',
        () async {
      final mockClient = MockClient((request) async {
        expect(request.url.host, 'routing.openstreetmap.de');
        expect(request.url.path, contains('/routed-foot/route/v1/foot/'));
        return http.Response(
          jsonEncode({
            'code': 'Ok',
            'routes': [
              {
                'distance': 450.0,
                'duration': 360.0,
                'legs': [
                  {
                    'steps': [
                      {
                        'distance': 200.0,
                        'duration': 160.0,
                        'name': 'Beach Road',
                        'maneuver': {
                          'type': 'turn',
                          'modifier': 'left',
                        },
                      },
                      {
                        'distance': 0.0,
                        'duration': 0.0,
                        'name': '',
                        'maneuver': {'type': 'arrive'},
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

      final osm = OsmNavigationService(httpClient: mockClient);
      final route = await osm.fetchWalkingRoute(
        fromLatitude: 17.72,
        fromLongitude: 83.30,
        destination: const DestinationPlace(
          displayName: 'City Library, Beach Road',
          shortName: 'City Library',
          latitude: 17.73,
          longitude: 83.31,
        ),
      );

      expect(route.formattedDistance, '450 m');
      expect(route.formattedDuration, '6 min');
      expect(route.steps, hasLength(2));
      expect(
        route.nextStep!.localizedInstruction(AppLanguage.english),
        'Turn left onto Beach Road for 200 m.',
      );
      expect(
        route.nextStep!.localizedInstruction(AppLanguage.telugu),
        contains('ఎడమవైపు'),
      );
      expect(
        route.steps.last.localizedInstruction(AppLanguage.telugu),
        contains('చేరుకున్నారు'),
      );
    });

    test('maps offline client error to AppException(isNetworkError: true)',
        () async {
      final osm = OsmNavigationService(
        httpClient: MockClient(
          (_) async => throw http.ClientException('offline'),
        ),
        delay: (_) async {},
      );
      await expectLater(
        () => osm.reverseGeocode(17.72, 83.30),
        throwsA(
          isA<AppException>()
              .having((e) => e.isNetworkError, 'isNetworkError', true),
        ),
      );
    });

    test('validates lat/lon bounds, negative OSRM values, and queues concurrent rate limits',
        () async {
      expect(
        () => DestinationPlace.fromNominatimJson({
          'display_name': 'Bad Place',
          'lat': '999',
          'lon': '83.3',
        }),
        throwsFormatException,
      );

      final recordedDelays = <Duration>[];
      var now = DateTime.utc(2026, 12, 22, 10, 0, 0);
      final osm = OsmNavigationService(
        httpClient: MockClient((request) async {
          if (request.url.path == '/search') {
            return http.Response(jsonEncode([]), 200);
          }
          return http.Response(
            jsonEncode({
              'code': 'Ok',
              'routes': [
                {
                  'distance': -50.0,
                  'duration': -10.0,
                  'legs': [
                    {
                      'steps': [
                        {
                          'distance': -5.0,
                          'duration': -1.0,
                          'maneuver': {'type': 'arrive'},
                        },
                      ],
                    },
                  ],
                },
              ],
            }),
            200,
          );
        }),
        clock: () => now,
        delay: (d) async {
          recordedDelays.add(d);
        },
      );

      await Future.wait([
        osm.searchDestinations('Place One'),
        osm.searchDestinations('Place Two'),
        osm.searchDestinations('Place Three'),
      ]);
      expect(recordedDelays, [
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);

      final route = await osm.fetchWalkingRoute(
        fromLatitude: 17.72,
        fromLongitude: 83.30,
        destination: const DestinationPlace(
          displayName: 'Test Dest',
          shortName: 'Test Dest',
          latitude: 17.73,
          longitude: 83.31,
        ),
      );
      expect(route.distanceM, 0.0);
      expect(route.durationS, 0.0);
      expect(route.steps.first.distanceM, 0.0);
    });
  });
}
